/// 本地数据库：索引、正文缓存、用户数据、预算与身份合并。
///
/// 设计约束（`docs/DATA_MODEL.md`、`docs/adr/0008`）：
/// - 主键是本地自增 `id`；`page_id` 唯一可空；`slug` 唯一可变；
/// - 所有多表写入在事务内完成；
/// - 受限正文不允许写入，写入前由数据层校验；
/// - 不向上层暴露 `Row`/SQL（`select`/`execute` 仅供同包 search 模块使用）。
library;

import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import '../models/article_document.dart';
import '../models/content_block.dart';
import '../models/entities.dart';
import '../models/enums.dart';
import '../models/errors.dart';
import '../models/json_support.dart';
import '../policy/content_policy.dart';
import '../search/search_index.dart';
import 'schema.dart';

/// 打开数据库的方式。
enum DatabaseMode { file, memory }

/// 索引快照更新结果。
final class IndexSnapshotResult {
  const IndexSnapshotResult({
    required this.inserted,
    required this.updated,
    required this.markedStale,
    required this.total,
  });

  final int inserted;
  final int updated;
  final int markedStale;
  final int total;

  @override
  String toString() =>
      'IndexSnapshotResult(inserted: $inserted, updated: $updated, markedStale: $markedStale, total: $total)';
}

/// 本地数据库门面。
class LmWikiDatabase {
  LmWikiDatabase._(this._db) : _search = SearchIndex(_db);

  /// 打开文件数据库（自动迁移）。
  static LmWikiDatabase open(String path) {
    final raw = sqlite3.open(path);
    try {
      raw.execute('PRAGMA journal_mode = WAL');
      raw.execute('PRAGMA foreign_keys = ON');
      final previousVersion = raw.userVersion;
      migrate(raw);
      final database = LmWikiDatabase._(raw);
      if (previousVersion > 0 && needsSearchRebuild(previousVersion)) {
        // 搜索索引是可再生的派生数据：迁移后重建，避免旧表结构残留。
        database.rebuildSearchIndex();
      }
      return database;
    } catch (_) {
      raw.close();
      rethrow;
    }
  }

  /// 打开内存数据库（测试用）。
  static LmWikiDatabase openInMemory() {
    final raw = sqlite3.openInMemory();
    raw.execute('PRAGMA foreign_keys = ON');
    migrate(raw);
    return LmWikiDatabase._(raw);
  }

  final Database _db;
  final SearchIndex _search;
  bool _closed = false;

  /// 当前 schema 版本。
  int get version => _db.userVersion;

  /// 供同包 search/sync 模块使用的底层连接。UI 层禁止使用。
  Database get raw => _db;

  SearchIndex get search => _search;

  /// 数据库文件大小（字节）。
  int get fileSizeBytes {
    final pageCount =
        _db.select('PRAGMA page_count').first.values.first! as int;
    final pageSize = _db.select('PRAGMA page_size').first.values.first! as int;
    return pageCount * pageSize;
  }

  /// 回收已删除页并返回回收后的文件大小。
  ///
  /// 只在用户主动清理缓存后调用；日常写入不 VACUUM，避免额外 I/O。
  int vacuum() {
    _db.execute('VACUUM');
    return fileSizeBytes;
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _db.close();
  }

  T _transaction<T>(T Function() body) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      final result = body();
      _db.execute('COMMIT');
      return result;
    } catch (_) {
      try {
        _db.execute('ROLLBACK');
      } on SqliteException {
        // 事务可能已被 SQLite 自动回滚。
      }
      rethrow;
    }
  }

  // ------------------------------------------------------------ 索引

  /// 写入 / 更新单条索引，返回本地 id。
  ///
  /// 若 `pageId` 已存在于另一行，按 `docs/DATA_MODEL.md` 5.1.1 执行事务级合并。
  int upsertIndexEntry(ArticleIndexEntry entry) {
    return _transaction(() => _upsertIndexEntryNoTx(entry));
  }

  int _upsertIndexEntryNoTx(ArticleIndexEntry entry) {
    final bySlug = _findIndexRowBySlug(entry.slug);
    final byPage =
        entry.pageId == null ? null : _findIndexRowByPageId(entry.pageId!);

    if (bySlug != null && byPage != null && bySlug['id'] != byPage['id']) {
      _mergeNoTx(
        fromArticleId: bySlug['id']! as int,
        intoArticleId: byPage['id']! as int,
        reason: 'page_id_conflict_on_index',
      );
      final merged = _findIndexRowBySlug(entry.slug);
      final id = merged?['id'] as int? ?? byPage['id']! as int;
      _updateIndexRow(id, entry);
      _indexIndexRow(id, entry);
      return id;
    }
    if (byPage != null && bySlug == null) {
      // slug 变化：同一 pageId 更新到新路径。
      _updateIndexRow(byPage['id']! as int, entry);
      _indexIndexRow(byPage['id']! as int, entry);
      return byPage['id']! as int;
    }
    if (bySlug != null) {
      _updateIndexRow(bySlug['id']! as int, entry);
      _indexIndexRow(bySlug['id']! as int, entry);
      return bySlug['id']! as int;
    }
    _db.execute(
      '''
INSERT INTO article_index(
  page_id, identity_source, slug, title, title_norm, primary_status, source_status,
  existence_status, media_type, tier, state, last_modified_hint, miss_count,
  indexed_at, last_seen_in_index
) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
''',
      <Object?>[
        entry.pageId,
        entry.identitySource.wire,
        entry.slug,
        entry.title,
        entry.titleNorm,
        entry.primaryStatus.wire,
        entry.sourceStatus.wire,
        entry.existenceStatus.wire,
        entry.mediaType.wire,
        entry.tier.wire,
        entry.state.wire,
        entry.lastModifiedHint?.toUtc().toIso8601String(),
        entry.missCount,
        entry.indexedAt.toUtc().toIso8601String(),
        entry.lastSeenInIndex.toUtc().toIso8601String(),
      ],
    );
    final id = _db.lastInsertRowId;
    _indexIndexRow(id, entry);
    return id;
  }

  /// 索引条目同时写入标签关系与标题索引。
  ///
  /// 全站标题搜索不得依赖正文下载（`docs/SEARCH_SPEC.md`），因此仅凭索引
  /// 就要能命中标题与标签。受限条目保留在标题/标签索引中，但查询层只允许
  /// 返回标题与标签，不含摘要或正文命中（`docs/CONTENT_POLICY.md` 3.2）。
  void _indexIndexRow(int articleId, ArticleIndexEntry entry) {
    _saveTags(articleId, entry.tags);
    final aliases = _db
        .select('SELECT old_slug FROM slug_alias WHERE new_slug = ?',
            <Object?>[entry.slug])
        .map((Row alias) => alias['old_slug']! as String)
        .toList(growable: false);
    _search.upsertTitle(
      id: articleId,
      title: entry.title,
      tags: entry.tags,
      aliases: aliases,
    );
  }

  void _updateIndexRow(int id, ArticleIndexEntry entry) {
    _db.execute(
      '''
UPDATE article_index SET
  page_id = COALESCE(?, page_id),
  identity_source = ?,
  slug = ?,
  title = ?,
  title_norm = ?,
  primary_status = ?,
  source_status = ?,
  existence_status = ?,
  media_type = ?,
  tier = ?,
  state = ?,
  last_modified_hint = COALESCE(?, last_modified_hint),
  miss_count = 0,
  last_seen_in_index = ?
WHERE id = ?
''',
      <Object?>[
        entry.pageId,
        entry.identitySource.wire,
        entry.slug,
        entry.title,
        entry.titleNorm,
        entry.primaryStatus.wire,
        entry.sourceStatus.wire,
        entry.existenceStatus.wire,
        entry.mediaType.wire,
        entry.tier.wire,
        entry.state.wire,
        entry.lastModifiedHint?.toUtc().toIso8601String(),
        entry.lastSeenInIndex.toUtc().toIso8601String(),
        id,
      ],
    );
  }

  /// 原子替换索引快照。
  ///
  /// - 空快照或明显截断（少于已有条目 50%）视为上游异常，抛错且不改动旧数据；
  /// - 未出现在快照中的条目 `miss_count + 1`，连续两次后标记 `stale`，不删除。
  IndexSnapshotResult replaceIndexSnapshot(
    List<ArticleIndexEntry> entries, {
    required DateTime snapshotAt,
    String phase = 'bootstrap',
  }) {
    if (entries.isEmpty) {
      throw const UpstreamStructureChangedError('索引快照为空，拒绝覆盖旧索引');
    }
    final existing = countIndex();
    if (existing > 0 && entries.length < existing * 0.5) {
      throw UpstreamStructureChangedError(
        '索引快照明显不完整：${entries.length} 条，已有 $existing 条',
        details: <String, Object?>{
          'incoming': entries.length,
          'existing': existing
        },
      );
    }

    return _transaction(() {
      var inserted = 0;
      var updated = 0;
      for (final entry in entries) {
        final existed = _findIndexRowBySlug(entry.slug) != null ||
            (entry.pageId != null &&
                _findIndexRowByPageId(entry.pageId!) != null);
        _upsertIndexEntryNoTx(entry);
        if (existed) {
          updated += 1;
        } else {
          inserted += 1;
        }
      }
      final cutoff = snapshotAt.toUtc().toIso8601String();
      _db.execute(
        '''
UPDATE article_index SET
  miss_count = miss_count + 1,
  state = CASE WHEN miss_count + 1 >= 2 AND state = 'active' THEN 'stale' ELSE state END
WHERE last_seen_in_index < ?
''',
        <Object?>[cutoff],
      );
      final stale = _db.select(
        "SELECT COUNT(*) AS c FROM article_index WHERE state = 'stale' AND last_seen_in_index < ?",
        <Object?>[cutoff],
      ).first['c']! as int;
      _db.execute(
        'INSERT INTO sync_run(started_at, finished_at, phase, candidates, succeeded, failed) VALUES (?, ?, ?, ?, ?, 0)',
        <Object?>[
          cutoff,
          DateTime.now().toUtc().toIso8601String(),
          phase,
          entries.length,
          inserted + updated
        ],
      );
      return IndexSnapshotResult(
        inserted: inserted,
        updated: updated,
        markedStale: stale,
        total: entries.length,
      );
    });
  }

  /// 增量应用变更：upsert + 标记消失的条目。
  void applyIndexChanges({
    required List<ArticleIndexEntry> upserts,
    List<String> removedSlugs = const <String>[],
    DateTime? snapshotAt,
  }) {
    _transaction(() {
      for (final entry in upserts) {
        _upsertIndexEntryNoTx(entry);
      }
      for (final slug in removedSlugs) {
        _db.execute(
          "UPDATE article_index SET state = 'missing', miss_count = miss_count + 1 WHERE slug = ?",
          <Object?>[slug],
        );
      }
      final at =
          (snapshotAt ?? DateTime.now().toUtc()).toUtc().toIso8601String();
      _db.execute(
        'INSERT INTO sync_run(started_at, finished_at, phase, candidates, succeeded, failed) VALUES (?, ?, ?, ?, ?, 0)',
        <Object?>[
          at,
          DateTime.now().toUtc().toIso8601String(),
          'incremental',
          upserts.length + removedSlugs.length,
          upserts.length,
        ],
      );
    });
  }

  /// 批量写入 sitemap 的 lastmod 水位。
  void updateLastModifiedHints(Map<String, DateTime?> hints) {
    _transaction(() {
      final statement = _db.prepare(
          'UPDATE article_index SET last_modified_hint = ? WHERE slug = ?');
      try {
        for (final entry in hints.entries) {
          if (entry.value == null) continue;
          statement.execute(
              <Object?>[entry.value!.toUtc().toIso8601String(), entry.key]);
        }
      } finally {
        statement.close();
      }
    });
  }

  /// 更新单条 lastmod 水位。
  void setLastModifiedHint(String slug, DateTime? value) {
    if (value == null) return;
    _db.execute(
      'UPDATE article_index SET last_modified_hint = ? WHERE slug = ?',
      <Object?>[value.toUtc().toIso8601String(), slug],
    );
  }

  void markState(int articleId, ArticleState state) {
    _db.execute('UPDATE article_index SET state = ? WHERE id = ?',
        <Object?>[state.wire, articleId]);
  }

  int countIndex({bool includeStale = true}) {
    final sql = includeStale
        ? 'SELECT COUNT(*) AS c FROM article_index'
        : "SELECT COUNT(*) AS c FROM article_index WHERE state = 'active'";
    return _db.select(sql).first['c']! as int;
  }

  Map<String, int> countByState() {
    final rows = _db.select(
        'SELECT state, COUNT(*) AS c FROM article_index GROUP BY state');
    return <String, int>{
      for (final row in rows) row['state']! as String: row['c']! as int,
    };
  }

  Map<String, int> countByTier() {
    final rows = _db
        .select('SELECT tier, COUNT(*) AS c FROM article_index GROUP BY tier');
    return <String, int>{
      for (final row in rows) row['tier']! as String: row['c']! as int,
    };
  }

  ArticleIndexEntry? findIndexBySlug(String slug) {
    final row = _findIndexRowBySlug(slug);
    return row == null ? null : _entryFromRow(row);
  }

  ArticleIndexEntry? findIndexByPageId(int pageId) {
    final row = _findIndexRowByPageId(pageId);
    return row == null ? null : _entryFromRow(row);
  }

  /// 随机取一个 `normal` 词条：只读本地索引，不产生网络请求。
  ///
  /// `restricted` / `unknown` 在 SQL 层直接排除，避免依赖 UI 过滤（内容政策 3.2）。
  ArticleIndexEntry? randomNormalIndexEntry() {
    final rows = _db.select(
      "SELECT * FROM article_index WHERE tier = 'normal' "
      'ORDER BY RANDOM() LIMIT 1',
    );
    return rows.isEmpty ? null : _entryFromRow(rows.first);
  }

  /// 已缓存正文的词条，按抓取时间倒序（P4-05「已缓存」列表）。
  List<ArticleIndexEntry> listCachedIndex({int limit = 100}) {
    final rows = _db.select(
      'SELECT i.* FROM article_index i '
      'JOIN article_document d ON d.article_id = i.id '
      'ORDER BY d.fetched_at DESC LIMIT ?',
      <Object?>[limit],
    );
    return rows.map(_entryFromRow).toList(growable: false);
  }

  /// 本地探索：按媒体类型、发现状态或标签浏览，只读取索引。
  ///
  /// 只返回 `tier = normal` 的词条；受限内容在 SQL 层排除。
  List<ArticleIndexEntry> browseIndex({
    MediaType? mediaType,
    MediaStatus? status,
    String? tag,
    int limit = 30,
    int offset = 0,
  }) {
    final where = <String>["i.tier = 'normal'"];
    final args = <Object?>[];
    if (mediaType != null) {
      where.add('i.media_type = ?');
      args.add(mediaType.wire);
    }
    if (status != null) {
      where.add('i.primary_status = ?');
      args.add(status.wire);
    }
    if (tag != null && tag.trim().isNotEmpty) {
      where.add(
        'EXISTS (SELECT 1 FROM article_tag t WHERE t.article_id = i.id AND t.tag = ?)',
      );
      args.add(tag.trim());
    }
    args.add(limit);
    args.add(offset);
    final rows = _db.select(
      'SELECT i.* FROM article_index i WHERE ${where.join(' AND ')} '
      'ORDER BY COALESCE(i.last_modified_hint, i.last_seen_in_index) DESC, '
      'i.title_norm LIMIT ? OFFSET ?',
      args,
    );
    return rows.map(_entryFromRow).toList(growable: false);
  }

  /// 本地索引中的媒体类型分布（wire → 条数）。
  Map<String, int> mediaTypeCounts() =>
      _facetCounts('media_type');

  /// 本地索引中的发现状态分布（wire → 条数）。
  Map<String, int> statusCounts() => _facetCounts('primary_status');

  Map<String, int> _facetCounts(String column) {
    final rows = _db.select(
      'SELECT $column AS k, COUNT(*) AS c FROM article_index '
      "WHERE tier = 'normal' GROUP BY $column ORDER BY c DESC",
    );
    return <String, int>{
      for (final row in rows)
        if (row['k'] is String) row['k']! as String: row['c']! as int,
    };
  }

  /// 本地索引中出现过的标签及条数；用于探索页的真实入口。
  Map<String, int> tagCounts({int limit = 60}) {
    final rows = _db.select(
      'SELECT t.tag AS tag, COUNT(*) AS c FROM article_tag t '
      'JOIN article_index i ON i.id = t.article_id '
      "WHERE i.tier = 'normal' GROUP BY t.tag "
      'ORDER BY c DESC, t.tag LIMIT ?',
      <Object?>[limit],
    );
    return <String, int>{
      for (final row in rows) row['tag']! as String: row['c']! as int,
    };
  }

  List<ArticleIndexEntry> listIndex(
      {int limit = 100, int offset = 0, String? state}) {
    final rows = state == null
        ? _db.select(
            'SELECT * FROM article_index ORDER BY title_norm LIMIT ? OFFSET ?',
            <Object?>[limit, offset])
        : _db.select(
            'SELECT * FROM article_index WHERE state = ? ORDER BY title_norm LIMIT ? OFFSET ?',
            <Object?>[state, limit, offset],
          );
    return rows.map(_entryFromRow).toList(growable: false);
  }

  Row? _findIndexRowBySlug(String slug) {
    final rows = _db
        .select('SELECT * FROM article_index WHERE slug = ?', <Object?>[slug]);
    return rows.isEmpty ? null : rows.first;
  }

  Row? _findIndexRowByPageId(int pageId) {
    final rows = _db.select(
        'SELECT * FROM article_index WHERE page_id = ?', <Object?>[pageId]);
    return rows.isEmpty ? null : rows.first;
  }

  ArticleIndexEntry _entryFromRow(Row row) => ArticleIndexEntry(
        id: row['id']! as int,
        pageId: row['page_id'] as int?,
        identitySource: decodeEnumOrDefault(row['identity_source'] as String?,
            IdentitySource.byWire, IdentitySource.slug),
        slug: row['slug']! as String,
        title: row['title']! as String,
        titleNorm: row['title_norm']! as String,
        tags: _loadTags(row['id']! as int),
        primaryStatus: decodeEnumOrDefault(row['primary_status'] as String?,
            MediaStatus.byWire, MediaStatus.unknown),
        sourceStatus: decodeEnumOrDefault(row['source_status'] as String?,
            SourceStatus.byWire, SourceStatus.unknown),
        existenceStatus: decodeEnumOrDefault(row['existence_status'] as String?,
            ExistenceStatus.byWire, ExistenceStatus.unknown),
        mediaType: decodeEnumOrDefault(
            row['media_type'] as String?, MediaType.byWire, MediaType.unknown),
        tier: decodeEnumOrDefault(
            row['tier'] as String?, ContentTier.byWire, ContentTier.unknown),
        state: decodeEnumOrDefault(
            row['state'] as String?, ArticleState.byWire, ArticleState.active),
        lastModifiedHint: _parseTime(row['last_modified_hint']),
        missCount: row['miss_count']! as int,
        indexedAt: _parseTime(row['indexed_at'])!,
        lastSeenInIndex: _parseTime(row['last_seen_in_index'])!,
      );

  List<String> _loadTags(int articleId) {
    final rows = _db.select(
      'SELECT tag FROM article_tag WHERE article_id = ? ORDER BY rowid',
      <Object?>[articleId],
    );
    return rows.map((Row row) => row['tag']! as String).toList(growable: false);
  }

  /// 回填 pageId。返回是否发生合并。
  bool backfillPageId(String slug, int pageId) {
    final bySlug = _findIndexRowBySlug(slug);
    if (bySlug == null) return false;
    final byPage = _findIndexRowByPageId(pageId);
    if (byPage == null) {
      _db.execute(
          'UPDATE article_index SET page_id = ?, identity_source = ? WHERE id = ?',
          <Object?>[pageId, IdentitySource.page.wire, bySlug['id']]);
      return false;
    }
    if (byPage['id'] == bySlug['id']) return false;
    mergeArticles(
      fromArticleId: bySlug['id']! as int,
      intoArticleId: byPage['id']! as int,
      reason: 'page_id_backfill_conflict',
    );
    // 回填使用的是当前路径；合并后保留行必须采用这个 slug。
    _db.execute(
      'UPDATE article_index SET slug = ?, identity_source = ? WHERE page_id = ?',
      <Object?>[slug, IdentitySource.page.wire, pageId],
    );
    return true;
  }

  // ------------------------------------------------------------ 正文

  /// 保存正文。受限内容在数据层拒绝写入。
  int saveDocument(
    ArticleDocument document, {
    required ContentTier tier,
    List<String> aliases = const <String>[],
  }) {
    if (tier != ContentTier.normal) {
      throw RestrictedContentError(
        slug: document.slug,
        reasons: const <String>['restricted_content_not_persisted'],
      );
    }
    final index = findIndexBySlug(document.slug);
    final articleId =
        index?.id ?? upsertIndexEntry(_entryFromDocument(document, tier));

    return _transaction(() {
      _db.execute(
        '''
INSERT INTO article_document(
  article_id, page_id, slug, url, title, tags_json, revision, schema_version,
  parser_version, content_hash, fetched_at, metadata_json, blocks_json,
  attachments_json, diagnostics_json, source_json, plain_text
) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
ON CONFLICT(article_id) DO UPDATE SET
  page_id = excluded.page_id, slug = excluded.slug, url = excluded.url, title = excluded.title,
  tags_json = excluded.tags_json, revision = excluded.revision, schema_version = excluded.schema_version,
  parser_version = excluded.parser_version, content_hash = excluded.content_hash,
  fetched_at = excluded.fetched_at, metadata_json = excluded.metadata_json,
  blocks_json = excluded.blocks_json, attachments_json = excluded.attachments_json,
  diagnostics_json = excluded.diagnostics_json, source_json = excluded.source_json,
  plain_text = excluded.plain_text, needs_revalidate = 0
''',
        <Object?>[
          articleId,
          document.pageId,
          document.slug,
          document.url,
          document.title,
          jsonEncode(document.tags),
          document.revision,
          document.schemaVersion,
          document.parserVersion,
          document.contentHash,
          document.fetchedAt.toUtc().toIso8601String(),
          jsonEncode(document.metadata.toJson()),
          jsonEncode(document.blocks
              .map((ContentBlock block) => block.toJson())
              .toList(growable: false)),
          jsonEncode(document.attachments
              .map((AttachmentReference item) => item.toJson())
              .toList(growable: false)),
          jsonEncode(document.diagnostics.toJson()),
          document.source == null
              ? null
              : jsonEncode(document.source!.toJson()),
          document.plainText,
        ],
      );
      _saveMetadata(articleId, document);
      _saveTags(articleId, document.tags);
      _updateIndexFromDocument(articleId, document, tier);
      _db.execute('UPDATE article_index SET tier = ? WHERE id = ?',
          <Object?>[tier.wire, articleId]);
      _db.execute('DELETE FROM content_restriction WHERE article_id = ?',
          <Object?>[articleId]);
      _search.upsertTitle(
        id: articleId,
        title: document.title ?? document.slug,
        tags: document.tags,
        aliases: aliases,
      );
      _search.upsertBody(articleId, document.plainText ?? '');
      return articleId;
    });
  }

  void _saveMetadata(int articleId, ArticleDocument document) {
    _db.execute(
      '''
INSERT INTO article_metadata(article_id, created_at, created_by, last_edited_at, last_edited_by, rewritten, provenance_json)
VALUES (?, ?, ?, ?, ?, ?, ?)
ON CONFLICT(article_id) DO UPDATE SET
  created_at = excluded.created_at, created_by = excluded.created_by,
  last_edited_at = excluded.last_edited_at, last_edited_by = excluded.last_edited_by,
  rewritten = excluded.rewritten, provenance_json = excluded.provenance_json
''',
      <Object?>[
        articleId,
        document.createdAt?.toUtc().toIso8601String(),
        document.createdBy,
        document.lastEditedAt?.toUtc().toIso8601String(),
        document.lastEditedBy,
        document.rewritten ? 1 : 0,
        jsonEncode(document.metadata.provenance),
      ],
    );
  }

  void _saveTags(int articleId, List<String> tags) {
    _db.execute(
        'DELETE FROM article_tag WHERE article_id = ?', <Object?>[articleId]);
    const mapper = TagMapper();
    for (final tag in tags) {
      final mapping = mapper.map(<String>[tag]);
      final kind = mapping.warnings.isNotEmpty
          ? TagKind.warning
          : mapping.marks.isNotEmpty
              ? TagKind.mark
              : _kindOf(tag);
      _db.execute(
        'INSERT OR IGNORE INTO tag_dictionary(tag, kind, first_seen_at, page_count) VALUES (?, ?, ?, 0)',
        <Object?>[tag, kind.wire, DateTime.now().toUtc().toIso8601String()],
      );
      _db.execute(
        'INSERT OR IGNORE INTO article_tag(article_id, tag, kind) VALUES (?, ?, ?)',
        <Object?>[articleId, tag, kind.wire],
      );
      final count = _db.select(
          'SELECT COUNT(*) AS c FROM article_tag WHERE tag = ?',
          <Object?>[tag]).first['c']! as int;
      _db.execute(
        'UPDATE tag_dictionary SET page_count = ? WHERE tag = ?',
        <Object?>[count, tag],
      );
    }
  }

  TagKind _kindOf(String tag) {
    if (<String>['丢失', '部分发现', '发现', '存在性待定', '不存在'].contains(tag)) {
      return TagKind.status;
    }
    if (<String>[
      '音频',
      '动画',
      '电影',
      '剧集',
      '视频',
      '漫画',
      '图像',
      '游戏',
      '应用',
      '文本',
      '其他'
    ].contains(tag)) {
      return TagKind.type;
    }
    if (<String>['来源不明', '部分确定', '来源确定'].contains(tag)) return TagKind.nature;
    return TagKind.unknown;
  }

  void _updateIndexFromDocument(
      int articleId, ArticleDocument document, ContentTier tier) {
    const mapper = TagMapper();
    final mapping = mapper.map(document.tags);
    _db.execute(
      '''
UPDATE article_index SET
  title = COALESCE(?, title),
  title_norm = COALESCE(?, title_norm),
  primary_status = ?, source_status = ?, existence_status = ?, media_type = ?,
  state = 'active', tier = ?
WHERE id = ?
''',
      <Object?>[
        document.title,
        document.title == null ? null : normalizeTitle(document.title!),
        mapping.primaryStatus.wire,
        mapping.sourceStatus.wire,
        mapping.existenceStatus.wire,
        mapping.mediaType.wire,
        tier.wire,
        articleId,
      ],
    );
  }

  ArticleDocument? loadDocument({int? articleId, String? slug}) {
    final id = articleId ?? (slug == null ? null : findIndexBySlug(slug)?.id);
    if (id == null) return null;
    final restriction = getRestriction(id);
    if (restriction != null && restriction.isBlocked) return null;
    final rows = _db.select(
        'SELECT * FROM article_document WHERE article_id = ?', <Object?>[id]);
    if (rows.isEmpty) return null;
    final row = rows.first;
    final metadataRows = _db.select(
        'SELECT * FROM article_metadata WHERE article_id = ?', <Object?>[id]);
    // `metadata_json` 是写入时的完整快照（含署名引用与讨论入口）；
    // 旧库没有该字段时回退到规范化列，保证升级后可读。
    final metadataJson = _decodeJsonMap(row['metadata_json'] as String?);
    final metadata = metadataJson != null
        ? ArticleMetadata.fromJson(metadataJson)
        : metadataRows.isEmpty
            ? ArticleMetadata.empty()
            : ArticleMetadata(
                createdAt: _parseTime(metadataRows.first['created_at']),
                createdBy: metadataRows.first['created_by'] as String?,
                lastEditedAt: _parseTime(metadataRows.first['last_edited_at']),
                lastEditedBy: metadataRows.first['last_edited_by'] as String?,
                rewritten: (metadataRows.first['rewritten']! as int) == 1,
                provenance: _decodeMap(
                  metadataRows.first['provenance_json'] as String?,
                ),
              );
    return ArticleDocument(
      pageId: row['page_id'] as int?,
      slug: row['slug']! as String,
      url: row['url']! as String,
      title: row['title'] as String?,
      tags: _decodeStringList(row['tags_json'] as String?),
      revision: row['revision'] as int?,
      blocks: _decodeBlocks(row['blocks_json'] as String?),
      attachments: _decodeAttachments(row['attachments_json'] as String?),
      metadata: metadata,
      fetchedAt: _parseTime(row['fetched_at'])!,
      contentHash: row['content_hash']! as String,
      plainText: row['plain_text'] as String?,
      parserVersion: row['parser_version']! as String,
      schemaVersion: row['schema_version']! as int,
      diagnostics: ParseDiagnostics.fromJson(
          _decodeJsonMap(row['diagnostics_json'] as String?)),
      source: _decodeSource(row['source_json'] as String?),
    );
  }

  bool hasDocument(int articleId) => _db.select(
      'SELECT 1 FROM article_document WHERE article_id = ?',
      <Object?>[articleId]).isNotEmpty;

  /// 已知上游有变化（如首页最近编辑）时，把缓存标记为可能过期。
  ///
  /// 只作用于已有正文的行；没有缓存时不制造记录。
  bool markDocumentNeedsRevalidate(String slug) {
    final id = findIndexBySlug(slug)?.id;
    if (id == null) return false;
    final changed = _db.select(
        'SELECT 1 FROM article_document WHERE article_id = ?', <Object?>[id]);
    if (changed.isEmpty) return false;
    _db.execute(
        'UPDATE article_document SET needs_revalidate = 1 WHERE article_id = ?',
        <Object?>[id]);
    return true;
  }

  void clearDocumentNeedsRevalidate(int articleId) {
    _db.execute(
        'UPDATE article_document SET needs_revalidate = 0 WHERE article_id = ?',
        <Object?>[articleId]);
  }

  bool documentNeedsRevalidate(int articleId) {
    final rows = _db.select(
        'SELECT needs_revalidate FROM article_document WHERE article_id = ?',
        <Object?>[articleId]);
    return rows.isNotEmpty && (rows.first['needs_revalidate'] as int) == 1;
  }

  int countDocuments() =>
      _db.select('SELECT COUNT(*) AS c FROM article_document').first['c']!
          as int;

  /// 删除正文缓存，保留索引、收藏与历史。
  void deleteDocument(int articleId) {
    _transaction(() {
      _db.execute('DELETE FROM article_document WHERE article_id = ?',
          <Object?>[articleId]);
      _search.deleteBody(articleId);
    });
  }

  /// 按容量上限淘汰最久未抓取的正文缓存，返回被删除的条数。
  ///
  /// 收藏词的正文豁免（`docs/DATA_MODEL.md` 5.4）；索引、历史与收藏不受影响。
  int evictDocuments({required int maxDocuments}) {
    if (maxDocuments < 0) {
      throw const InvalidInputError('maxDocuments 不能为负');
    }
    final current = countDocuments();
    final excess = current - maxDocuments;
    if (excess <= 0) return 0;
    final victims = _db.select(
      '''
SELECT d.article_id AS id FROM article_document d
WHERE NOT EXISTS (SELECT 1 FROM bookmark b WHERE b.article_id = d.article_id)
ORDER BY d.fetched_at ASC
LIMIT ?
''',
      <Object?>[excess],
    );
    if (victims.isEmpty) return 0;
    _transaction(() {
      for (final row in victims) {
        final id = row['id']! as int;
        _db.execute(
            'DELETE FROM article_document WHERE article_id = ?', <Object?>[id]);
        _search.deleteBody(id);
      }
    });
    return victims.length;
  }

  // ------------------------------------------------------------ 分级

  ContentRestriction? getRestriction(int articleId) {
    final rows = _db.select(
        'SELECT * FROM content_restriction WHERE article_id = ?',
        <Object?>[articleId]);
    if (rows.isEmpty) return null;
    final row = rows.first;
    return ContentRestriction(
      articleId: articleId,
      tier: decodeEnumOrDefault(
          row['tier'] as String?, ContentTier.byWire, ContentTier.unknown),
      reasons: _decodeStringList(row['reasons_json'] as String?),
      decidedAt: _parseTime(row['decided_at'])!,
      decidedBy: row['decided_by']! as String,
    );
  }

  /// 应用分级结果。变为受限时立即删除正文与正文索引。
  void applyRestriction(int articleId, TierDecision decision, {DateTime? at}) {
    _transaction(() {
      final decidedAt =
          (at ?? DateTime.now().toUtc()).toUtc().toIso8601String();
      _db.execute(
        '''
INSERT INTO content_restriction(article_id, tier, reasons_json, decided_at, decided_by)
VALUES (?, ?, ?, ?, 'tag_rule')
ON CONFLICT(article_id) DO UPDATE SET
  tier = excluded.tier, reasons_json = excluded.reasons_json,
  decided_at = excluded.decided_at, decided_by = excluded.decided_by
''',
        <Object?>[
          articleId,
          decision.tier.wire,
          jsonEncode(decision.reasons),
          decidedAt
        ],
      );
      _db.execute('UPDATE article_index SET tier = ? WHERE id = ?',
          <Object?>[decision.tier.wire, articleId]);
      if (decision.restricted) {
        _db.execute('DELETE FROM article_document WHERE article_id = ?',
            <Object?>[articleId]);
        _search.deleteBody(articleId);
      }
    });
  }

  // ------------------------------------------------------------ 身份合并

  /// 事务级身份合并（`docs/DATA_MODEL.md` 5.1.1）。
  ///
  /// 幂等：被合并行不存在时直接返回。
  void mergeArticles({
    required int fromArticleId,
    required int intoArticleId,
    required String reason,
  }) {
    if (fromArticleId == intoArticleId) return;
    _transaction(() => _mergeNoTx(
        fromArticleId: fromArticleId,
        intoArticleId: intoArticleId,
        reason: reason));
  }

  void _mergeNoTx({
    required int fromArticleId,
    required int intoArticleId,
    required String reason,
  }) {
    if (fromArticleId == intoArticleId) return;
    {
      final fromRows = _db.select(
          'SELECT * FROM article_index WHERE id = ?', <Object?>[fromArticleId]);
      if (fromRows.isEmpty) return;
      final intoRows = _db.select(
          'SELECT * FROM article_index WHERE id = ?', <Object?>[intoArticleId]);
      if (intoRows.isEmpty) {
        throw IdentityMergeConflictError('目标词条 $intoArticleId 不存在');
      }
      final from = fromRows.first;
      final into = intoRows.first;
      final pageId = (from['page_id'] as int?) ?? (into['page_id'] as int?);
      final fromPageId = from['page_id'] as int?;
      final intoPageId = into['page_id'] as int?;
      // 允许「回填前 pageId 为空」的一行并入已有 pageId 的行；其余情况必须一致。
      if (pageId == null || (fromPageId != null && fromPageId != intoPageId)) {
        throw IdentityMergeConflictError(
          'pageId 不一致，拒绝合并',
          details: <String, Object?>{'from': fromPageId, 'into': intoPageId},
        );
      }

      var keepId = intoArticleId;
      var dropId = fromArticleId;
      if (_isNewer(from, into)) {
        keepId = fromArticleId;
        dropId = intoArticleId;
      }
      // 有 pageId 的行必须作为保留行，否则唯一身份会丢失。
      final keepPageId = (keepId == fromArticleId ? fromPageId : intoPageId);
      if (keepPageId == null) {
        final swap = keepId;
        keepId = dropId;
        dropId = swap;
      }

      _mergeBookmarks(dropId, keepId);
      _mergeHistory(dropId, keepId);
      _mergeTags(dropId, keepId);
      _mergeRestrictions(dropId, keepId);
      _mergeDocuments(dropId, keepId);
      _search.deleteTitle(dropId);
      _search.deleteBody(dropId);
      _db.execute('DELETE FROM article_index WHERE id = ?', <Object?>[dropId]);

      final keepRow = _db.select(
          'SELECT * FROM article_index WHERE id = ?', <Object?>[keepId]).first;
      _rebuildSearchForRow(keepRow);

      _db.execute(
        'INSERT INTO merge_log(from_article_id, into_article_id, page_id, reason, merged_at) VALUES (?, ?, ?, ?, ?)',
        <Object?>[
          dropId,
          keepId,
          pageId,
          reason,
          DateTime.now().toUtc().toIso8601String()
        ],
      );
    }
  }

  bool _isNewer(Row a, Row b) {
    final revA = _documentRevision(a['id']! as int);
    final revB = _documentRevision(b['id']! as int);
    if (revA != revB) return revA > revB;
    final seenA = _parseTime(a['last_seen_in_index']) ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final seenB = _parseTime(b['last_seen_in_index']) ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    if (seenA != seenB) return seenA.isAfter(seenB);
    return (a['id']! as int) < (b['id']! as int);
  }

  int _documentRevision(int articleId) {
    final rows = _db.select(
        'SELECT revision FROM article_document WHERE article_id = ?',
        <Object?>[articleId]);
    return rows.isEmpty ? 0 : (rows.first['revision'] as int? ?? 0);
  }

  void _mergeBookmarks(int dropId, int keepId) {
    final drop = _db.select(
        'SELECT * FROM bookmark WHERE article_id = ?', <Object?>[dropId]);
    if (drop.isEmpty) return;
    final keep = _db.select(
        'SELECT * FROM bookmark WHERE article_id = ?', <Object?>[keepId]);
    if (keep.isEmpty) {
      _db.execute('UPDATE bookmark SET article_id = ? WHERE article_id = ?',
          <Object?>[keepId, dropId]);
      return;
    }
    final dropRow = drop.first;
    final keepRow = keep.first;
    final dropCreated = _parseTime(dropRow['created_at'])!;
    final keepCreated = _parseTime(keepRow['created_at'])!;
    final createdAt =
        dropCreated.isBefore(keepCreated) ? dropCreated : keepCreated;
    final note = (keepRow['note'] as String?) ?? (dropRow['note'] as String?);
    _db.execute(
        'UPDATE bookmark SET created_at = ?, note = ? WHERE article_id = ?',
        <Object?>[createdAt.toUtc().toIso8601String(), note, keepId]);
    _db.execute('DELETE FROM bookmark WHERE article_id = ?', <Object?>[dropId]);
  }

  void _mergeHistory(int dropId, int keepId) {
    final drop = _db.select(
        'SELECT * FROM reading_history WHERE article_id = ?',
        <Object?>[dropId]);
    if (drop.isEmpty) return;
    final keep = _db.select(
        'SELECT * FROM reading_history WHERE article_id = ?',
        <Object?>[keepId]);
    if (keep.isEmpty) {
      _db.execute(
          'UPDATE reading_history SET article_id = ? WHERE article_id = ?',
          <Object?>[keepId, dropId]);
      return;
    }
    final dropRow = drop.first;
    final keepRow = keep.first;
    final dropAt = _parseTime(dropRow['last_read_at'])!;
    final keepAt = _parseTime(keepRow['last_read_at'])!;
    final newest = dropAt.isAfter(keepAt) ? dropRow : keepRow;
    final count =
        (dropRow['read_count']! as int) + (keepRow['read_count']! as int);
    _db.execute(
      'UPDATE reading_history SET last_read_at = ?, read_count = ?, scroll_progress = ?, excluded = ? WHERE article_id = ?',
      <Object?>[
        newest['last_read_at'],
        count > 0x7FFFFFFF ? 0x7FFFFFFF : count,
        newest['scroll_progress'],
        (dropRow['excluded']! as int) | (keepRow['excluded']! as int),
        keepId,
      ],
    );
    _db.execute(
        'DELETE FROM reading_history WHERE article_id = ?', <Object?>[dropId]);
  }

  void _mergeTags(int dropId, int keepId) {
    final drop = _db.select(
        'SELECT tag, kind FROM article_tag WHERE article_id = ?',
        <Object?>[dropId]);
    for (final row in drop) {
      _db.execute(
        'INSERT OR IGNORE INTO article_tag(article_id, tag, kind) VALUES (?, ?, ?)',
        <Object?>[keepId, row['tag'], row['kind']],
      );
    }
  }

  void _mergeRestrictions(int dropId, int keepId) {
    final drop = _db.select(
        'SELECT tier, reasons_json FROM content_restriction WHERE article_id = ?',
        <Object?>[dropId]);
    if (drop.isEmpty) return;
    final keep = _db.select(
        'SELECT tier FROM content_restriction WHERE article_id = ?',
        <Object?>[keepId]);
    final dropTier = decodeEnumOrDefault(
        drop.first['tier'] as String?, ContentTier.byWire, ContentTier.unknown);
    final keepTier = keep.isEmpty
        ? ContentTier.normal
        : decodeEnumOrDefault(keep.first['tier'] as String?, ContentTier.byWire,
            ContentTier.unknown);
    if (dropTier.isBlocked && !keepTier.isBlocked) {
      _db.execute(
        'INSERT OR REPLACE INTO content_restriction(article_id, tier, reasons_json, decided_at, decided_by) VALUES (?, ?, ?, ?, ?)',
        <Object?>[
          keepId,
          dropTier.wire,
          drop.first['reasons_json'],
          DateTime.now().toUtc().toIso8601String(),
          'merge',
        ],
      );
      _db.execute('UPDATE article_index SET tier = ? WHERE id = ?',
          <Object?>[dropTier.wire, keepId]);
    }
  }

  void _mergeDocuments(int dropId, int keepId) {
    final drop = _db.select(
        'SELECT fetched_at FROM article_document WHERE article_id = ?',
        <Object?>[dropId]);
    if (drop.isEmpty) return;
    final keep = _db.select(
        'SELECT fetched_at FROM article_document WHERE article_id = ?',
        <Object?>[keepId]);
    if (keep.isEmpty) {
      _db.execute(
          'UPDATE article_document SET article_id = ? WHERE article_id = ?',
          <Object?>[keepId, dropId]);
      _db.execute(
          'UPDATE article_metadata SET article_id = ? WHERE article_id = ?',
          <Object?>[keepId, dropId]);
      return;
    }
    final dropAt = _parseTime(drop.first['fetched_at'])!;
    final keepAt = _parseTime(keep.first['fetched_at'])!;
    if (dropAt.isAfter(keepAt)) {
      _db.execute('DELETE FROM article_document WHERE article_id = ?',
          <Object?>[keepId]);
      _db.execute('DELETE FROM article_metadata WHERE article_id = ?',
          <Object?>[keepId]);
      _db.execute(
          'UPDATE article_document SET article_id = ? WHERE article_id = ?',
          <Object?>[keepId, dropId]);
      _db.execute(
          'UPDATE article_metadata SET article_id = ? WHERE article_id = ?',
          <Object?>[keepId, dropId]);
    } else {
      _db.execute('DELETE FROM article_document WHERE article_id = ?',
          <Object?>[dropId]);
      _db.execute('DELETE FROM article_metadata WHERE article_id = ?',
          <Object?>[dropId]);
    }
  }

  /// 重建全部搜索索引（schema 迁移或索引损坏时调用）。
  ///
  /// 索引是派生数据，重建不会影响收藏、历史与正文缓存。
  /// 先清空并重建搜索表，避免旧分词残留或孤儿行。
  void rebuildSearchIndex() {
    _transaction(() {
      recreateSearchTables(_db);
      for (final row
          in _db.select('SELECT id, slug, title FROM article_index')) {
        _rebuildSearchForRow(row);
      }
    });
  }

  void _rebuildSearchForRow(Row row) {
    final id = row['id']! as int;
    final tags = _loadTags(id);
    final aliases = _db
        .select('SELECT old_slug FROM slug_alias WHERE new_slug = ?',
            <Object?>[row['slug']])
        .map((Row alias) => alias['old_slug']! as String)
        .toList(growable: false);
    _search.upsertTitle(
        id: id, title: row['title']! as String, tags: tags, aliases: aliases);
    final doc = _db.select(
        'SELECT plain_text FROM article_document WHERE article_id = ?',
        <Object?>[id]);
    if (doc.isEmpty) {
      _search.deleteBody(id);
    } else {
      _search.upsertBody(id, (doc.first['plain_text'] as String?) ?? '');
    }
  }

  List<MergeLogEntry> listMergeLog({int limit = 20}) {
    final rows = _db.select(
        'SELECT * FROM merge_log ORDER BY id DESC LIMIT ?', <Object?>[limit]);
    return rows
        .map((Row row) => MergeLogEntry(
              id: row['id']! as int,
              fromArticleId: row['from_article_id']! as int,
              intoArticleId: row['into_article_id']! as int,
              pageId: row['page_id'] as int?,
              reason: row['reason']! as String,
              mergedAt: _parseTime(row['merged_at'])!,
            ))
        .toList(growable: false);
  }

  // ------------------------------------------------------------ 用户数据

  void addBookmark(int articleId, {String? note}) {
    final index = _db.select(
        'SELECT * FROM article_index WHERE id = ?', <Object?>[articleId]);
    if (index.isEmpty) throw InvalidInputError('词条 $articleId 不在索引中');
    final row = index.first;
    final now = DateTime.now().toUtc().toIso8601String();
    _db.execute(
      '''
INSERT INTO bookmark(article_id, slug_at_save, title_at_save, note, created_at)
VALUES (?, ?, ?, ?, ?)
ON CONFLICT(article_id) DO UPDATE SET note = COALESCE(excluded.note, bookmark.note)
''',
      <Object?>[articleId, row['slug'], row['title'], note, now],
    );
  }

  void removeBookmark(int articleId) {
    _db.execute(
        'DELETE FROM bookmark WHERE article_id = ?', <Object?>[articleId]);
  }

  List<Bookmark> listBookmarks() {
    final rows = _db.select('SELECT * FROM bookmark ORDER BY created_at DESC');
    return rows
        .map((Row row) => Bookmark(
              articleId: row['article_id']! as int,
              slugAtSave: row['slug_at_save']! as String,
              titleAtSave: row['title_at_save']! as String,
              note: row['note'] as String?,
              createdAt: _parseTime(row['created_at'])!,
              archivedAt: _parseTime(row['archived_at']),
            ))
        .toList(growable: false);
  }

  bool isBookmarked(int articleId) => _db.select(
      'SELECT 1 FROM bookmark WHERE article_id = ?',
      <Object?>[articleId]).isNotEmpty;

  /// 记录阅读。受限内容不进入历史。
  void recordRead(int articleId, {double? scrollProgress}) {
    final restriction = getRestriction(articleId);
    if (restriction != null && restriction.isBlocked) return;
    final now = DateTime.now().toUtc().toIso8601String();
    _db.execute(
      '''
INSERT INTO reading_history(article_id, last_read_at, read_count, scroll_progress, excluded)
VALUES (?, ?, 1, ?, 0)
ON CONFLICT(article_id) DO UPDATE SET
  last_read_at = excluded.last_read_at,
  read_count = reading_history.read_count + 1,
  scroll_progress = COALESCE(excluded.scroll_progress, reading_history.scroll_progress)
''',
      <Object?>[articleId, now, scrollProgress],
    );
  }

  List<ReadingHistoryEntry> listHistory({int limit = 100}) {
    final rows = _db.select(
        'SELECT * FROM reading_history ORDER BY last_read_at DESC LIMIT ?',
        <Object?>[limit]);
    return rows
        .map((Row row) => ReadingHistoryEntry(
              articleId: row['article_id']! as int,
              lastReadAt: _parseTime(row['last_read_at'])!,
              readCount: row['read_count']! as int,
              scrollProgress: (row['scroll_progress'] as num?)?.toDouble(),
              excluded: (row['excluded']! as int) == 1,
            ))
        .toList(growable: false);
  }

  void clearHistory() => _db.execute('DELETE FROM reading_history');

  // ------------------------------------------------------------ 同步状态

  String? getSyncState(String key) {
    final rows = _db
        .select('SELECT value FROM sync_state WHERE key = ?', <Object?>[key]);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  void setSyncState(String key, String value) {
    _db.execute(
      'INSERT INTO sync_state(key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value',
      <Object?>[key, value],
    );
  }

  DateTime? get syncIndexedAt => _parseTime(getSyncState('index_indexed_at'));
  DateTime? get syncSitemapAt => _parseTime(getSyncState('sitemap_fetched_at'));

  void setSlugAlias(SlugAlias alias) {
    _db.execute(
      '''INSERT INTO slug_alias(old_slug, new_slug, observed_at, expires_at) VALUES (?, ?, ?, ?)
ON CONFLICT(old_slug) DO UPDATE SET new_slug = excluded.new_slug, observed_at = excluded.observed_at,
  expires_at = excluded.expires_at''',
      <Object?>[
        alias.oldSlug,
        alias.newSlug,
        alias.observedAt.toUtc().toIso8601String(),
        alias.expiresAt?.toUtc().toIso8601String(),
      ],
    );
  }

  String? resolveAlias(String slug) {
    final rows = _db.select(
        'SELECT new_slug FROM slug_alias WHERE old_slug = ?', <Object?>[slug]);
    if (rows.isEmpty) return null;
    return rows.first['new_slug'] as String?;
  }

  // ------------------------------------------------------------ 预算

  int budgetUsed(String day) {
    final rows = _db.select(
        'SELECT used FROM request_budget WHERE day = ?', <Object?>[day]);
    return rows.isEmpty ? 0 : rows.first['used']! as int;
  }

  /// 原子扣减一次预算；已达上限时不增加计数并返回 false。
  bool consumeBudget(String day, int limit) {
    return _transaction(() {
      final used = budgetUsed(day);
      if (used >= limit) return false;
      _db.execute(
        'INSERT INTO request_budget(day, used) VALUES (?, 1) ON CONFLICT(day) DO UPDATE SET used = used + 1',
        <Object?>[day],
      );
      return true;
    });
  }

  /// 只记录真实请求次数，不施加上限（用户关闭每日总量限制时使用）。
  void recordBudgetUse(String day) {
    _db.execute(
      'INSERT INTO request_budget(day, used) VALUES (?, 1) ON CONFLICT(day) DO UPDATE SET used = used + 1',
      <Object?>[day],
    );
  }

  // ------------------------------------------------------------ 诊断

  Map<String, Object?> diagnostics() {
    final integrity = _db.select('PRAGMA integrity_check').first.values.first;
    final fts = <String, bool>{
      for (final table in <String>[
        'search_title',
        'search_title_trigram',
        'search_body'
      ])
        table: _tableExists(table),
    };
    return <String, Object?>{
      'schemaVersion': version,
      'integrity': '$integrity',
      'ftsTables': fts,
      'articles': countIndex(),
      'documents': countDocuments(),
      'byState': countByState(),
      'byTier': countByTier(),
      'bookmarks': _db.select('SELECT COUNT(*) AS c FROM bookmark').first['c'],
      'history':
          _db.select('SELECT COUNT(*) AS c FROM reading_history').first['c'],
      'sizeBytes': fileSizeBytes,
    };
  }

  bool _tableExists(String name) {
    // FTS5 虚拟表在 sqlite_master 中 type='table'。
    final rows = _db.select(
      "SELECT name FROM sqlite_master WHERE name = ? AND type = 'table'",
      <Object?>[name],
    );
    return rows.isNotEmpty;
  }

  // ------------------------------------------------------------ 解码工具

  ArticleIndexEntry _entryFromDocument(
      ArticleDocument document, ContentTier tier) {
    const mapper = TagMapper();
    final mapping = mapper.map(document.tags);
    final now = DateTime.now().toUtc();
    return ArticleIndexEntry(
      pageId: document.pageId,
      identitySource:
          document.pageId == null ? IdentitySource.slug : IdentitySource.page,
      slug: document.slug,
      title: document.title ?? document.slug,
      tags: document.tags,
      primaryStatus: mapping.primaryStatus,
      sourceStatus: mapping.sourceStatus,
      existenceStatus: mapping.existenceStatus,
      mediaType: mapping.mediaType,
      tier: tier,
      indexedAt: now,
      lastSeenInIndex: now,
    );
  }

  static DateTime? _parseTime(Object? value) {
    if (value is String) return DateTime.tryParse(value)?.toUtc();
    return null;
  }

  static Map<String, String> _decodeMap(String? raw) {
    if (raw == null || raw.isEmpty) return const <String, String>{};
    final decoded = jsonDecode(raw);
    if (decoded is Map) {
      return decoded
          .map((Object? key, Object? value) => MapEntry('$key', '$value'));
    }
    return const <String, String>{};
  }

  static JsonMap? _decodeJsonMap(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    return decoded is Map ? decoded.cast<String, Object?>() : null;
  }

  static List<String> _decodeStringList(String? raw) {
    if (raw == null || raw.isEmpty) return const <String>[];
    final decoded = jsonDecode(raw);
    if (decoded is List) {
      return decoded.map((Object? item) => '$item').toList(growable: false);
    }
    return const <String>[];
  }

  static List<ContentBlock> _decodeBlocks(String? raw) {
    if (raw == null || raw.isEmpty) return const <ContentBlock>[];
    final decoded = jsonDecode(raw);
    if (decoded is List) {
      return decoded
          .whereType<Map<String, dynamic>>()
          .map((Map<String, dynamic> item) =>
              ContentBlock.fromJson(item.cast<String, Object?>()))
          .toList(growable: false);
    }
    return const <ContentBlock>[];
  }

  static List<AttachmentReference> _decodeAttachments(String? raw) {
    if (raw == null || raw.isEmpty) return const <AttachmentReference>[];
    final decoded = jsonDecode(raw);
    if (decoded is List) {
      return decoded
          .whereType<Map<String, dynamic>>()
          .map((Map<String, dynamic> item) =>
              AttachmentReference.fromJson(item.cast<String, Object?>()))
          .toList(growable: false);
    }
    return const <AttachmentReference>[];
  }

  static ArticleSource? _decodeSource(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    return decoded is Map
        ? ArticleSource.fromJson(decoded.cast<String, Object?>())
        : null;
  }
}
