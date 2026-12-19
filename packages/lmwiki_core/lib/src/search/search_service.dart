/// 搜索服务。
///
/// 三索引（`docs/SEARCH_SPEC.md`）：
/// - `search_title`：标题 / 标签 / 别名，单字切分；
/// - `search_title_trigram`：标题中缀（英文）与连续子串；
/// - `search_body`：仅已缓存正文。
///
/// 全站标题搜索不依赖正文下载。受限词条按 `docs/CONTENT_POLICY.md` 3.2
/// 只允许通过标题 / 标签命中，不提供摘要，也不参与正文层。
library;

import 'package:sqlite3/sqlite3.dart';

import '../database/lmwiki_database.dart';
import '../models/entities.dart';
import '../models/enums.dart';
import '../models/errors.dart';
import '../network/clock.dart';
import '../policy/content_policy.dart';
import 'search_index.dart';

/// 搜索请求。
final class SearchQuery {
  const SearchQuery({
    required this.text,
    this.tags = const <String>[],
    this.limit = 20,
    this.includeBody = true,
  });

  final String text;
  final List<String> tags;
  final int limit;
  final bool includeBody;
}

/// 命中层级。
enum SearchLayer {
  exactTitle(1),
  titlePrefix(2),
  titleSubstring(3),
  alias(4),
  titleFts(5),
  bodyFts(6);

  const SearchLayer(this.rank);
  final int rank;
}

/// 搜索结果项。
final class SearchHit {
  const SearchHit({
    required this.articleId,
    required this.slug,
    required this.title,
    required this.tags,
    required this.score,
    required this.layer,
    this.snippet,
    this.restricted = false,
  });

  final int articleId;
  final String slug;
  final String title;
  final List<String> tags;
  final double score;
  final SearchLayer layer;

  /// 仅正文已缓存且非受限时提供。
  final String? snippet;

  /// true 表示词条处于受限分级：只展示标题与标签，无摘要、无正文命中。
  final bool restricted;
}

/// 搜索结果。
final class SearchResults {
  const SearchResults({
    required this.query,
    required this.hits,
    required this.bodyScopeOnly,
    required this.truncated,
    this.broadQuery = false,
    this.indexIndexedAt,
    this.indexStale = false,
  });

  final SearchQuery query;
  final List<SearchHit> hits;

  /// true 表示命中包含「已缓存正文」，UI 需标注范围。
  final bool bodyScopeOnly;
  final bool truncated;

  /// true 表示单字查询，UI 应提示「结果较多，请输入更多字词」。
  final bool broadQuery;

  /// 本地索引快照时间；未知时为 null。
  final DateTime? indexIndexedAt;

  /// true 表示本地索引已超过 24 小时未更新，零结果不能当作全站不存在。
  final bool indexStale;
}

class SearchService {
  SearchService(this._db, {Clock clock = const SystemClock()})
      : _clock = clock;

  final LmWikiDatabase _db;
  final Clock _clock;

  /// 与 `SyncCoordinator` 的索引 TTL 保持一致：24 小时。
  static const Duration indexTtl = Duration(hours: 24);

  SearchResults search(SearchQuery query) {
    final raw = query.text.trim();
    if (raw.isEmpty) {
      // 只选标签、不输入关键词时按标签浏览。
      if (query.tags.isEmpty) throw const InvalidInputError('搜索词不能为空');
      return _tagOnly(query);
    }
    final primary = _execute(query, raw);
    if (primary.hits.isNotEmpty) return primary;

    // `9·11` 与 `911` 应当命中同一词条：先精确，再去符号重试（SEARCH_SPEC 3.2）。
    final stripped = raw.replaceAll(_separatorPattern, '');
    if (stripped.isEmpty || stripped == raw) return primary;
    final retry = _execute(query, stripped);
    return retry.hits.isEmpty ? primary : retry;
  }

  static final RegExp _separatorPattern = RegExp(
    r'''[\s·\-\u2010-\u2015.,;:!?/\\、，。！？；：／＼（）()\[\]【】《》〈〉「」『』“”‘’"'`]+''',
  );

  static final RegExp _slugQueryPattern = RegExp(r'^[a-z0-9]+( [a-z0-9]+)*$');

  SearchResults _execute(SearchQuery query, String raw) {
    final limit = query.limit <= 0 ? 20 : query.limit;
    final normalized = normalizeTitle(raw);
    if (normalized.isEmpty) return _empty(query);
    final singleCjk = _isSingleCjk(normalized);
    final tagFilter = _TagFilter(query.tags);
    final tagClause = tagFilter.clause;
    // FTS 层先取候选再在 Dart 侧校验状态/标签：
    // 若把 article_index 作为 IN 子查询交给 SQLite，非命中的查询会退化为逐行探测。
    final candidateCap = tagFilter.isEmpty ? limit * 4 : 200;

    final hits = <int, SearchHit>{};
    final bodyOnly = <int>{};

    void add(int id, SearchLayer layer, double score,
        {String? snippet, bool body = false}) {
      final existing = hits[id];
      if (existing == null || score > existing.score) {
        hits[id] = SearchHit(
          articleId: id,
          slug: existing?.slug ?? '',
          title: existing?.title ?? '',
          tags: existing?.tags ?? const <String>[],
          score: score,
          layer: existing != null && existing.layer.rank < layer.rank
              ? existing.layer
              : layer,
          snippet: existing?.snippet ?? snippet,
        );
      }
      if (body) bodyOnly.add(id);
    }

    // L1 完全匹配：标题精确优先于正文。
    for (final row in _selectByCondition(
        'a.title_norm = ?', <Object?>[normalized], tagFilter, candidateCap)) {
      add(row['id']! as int, SearchLayer.exactTitle, 1000);
    }
    // L2 前缀匹配。
    for (final row in _selectByCondition(
      "a.title_norm LIKE ? ESCAPE '\\'",
      <Object?>['${_escapeLike(normalized)}%'],
      tagFilter,
      candidateCap,
    )) {
      add(row['id']! as int, SearchLayer.titlePrefix,
          800 - (row['title_norm']! as String).length.toDouble());
    }
    // L3 标题连续子串回退：不依赖 FTS / trigram，覆盖单字、双字、中文子串、
    // 中英混排与短关键词；LIKE 通配符全部转义并使用参数绑定。
    for (final row in _selectByCondition(
      "a.title_norm LIKE ? ESCAPE '\\'",
      <Object?>['%${_escapeLike(normalized)}%'],
      tagFilter,
      candidateCap,
    )) {
      add(row['id']! as int, SearchLayer.titleSubstring,
          600 - (row['title_norm']! as String).length.toDouble());
    }
    // L3b 去符号连续子串：让 `911` / `9 11` 命中 `9·11`（SEARCH_SPEC 3.2）。
    final compactQuery = normalized.replaceAll(_separatorPattern, '');
    if (compactQuery.isNotEmpty) {
      final compactRows = _db.raw.select(
        '''
SELECT a.id, a.title_norm FROM article_index a
WHERE replace(replace(replace(replace(a.title_norm, '·', ''), '-', ''), '.', ''), ' ', '') LIKE ? ESCAPE '\\'
  AND a.state IN ('active', 'stale')$tagClause
ORDER BY length(a.title_norm) ASC, a.id ASC
LIMIT ?
''',
        <Object?>[
          '%${_escapeLike(compactQuery)}%',
          ...tagFilter.params,
          candidateCap,
        ],
      );
      for (final row in compactRows) {
        add(row['id']! as int, SearchLayer.titleSubstring,
            590 - (row['title_norm']! as String).length.toDouble());
      }
    }
    // L4 别名（slug 别名）
    final aliasRows = _db.raw.select(
      '''
SELECT a.id FROM article_index a
JOIN slug_alias s ON s.new_slug = a.slug
WHERE replace(replace(s.old_slug, '/', ''), '_', ' ') = ?
  AND a.state IN ('active', 'stale')
$tagClause
ORDER BY length(a.slug) ASC, a.id ASC
LIMIT ?
''',
      <Object?>[normalized, ...tagFilter.params, candidateCap],
    );
    for (final row in aliasRows) {
      add(row['id']! as int, SearchLayer.alias, 500);
    }
    // L4b 当前 slug 路径匹配：`liyuace` 这类路径词可命中（标题层优先于正文）。
    final slugQuery = _slugQueryOf(normalized);
    if (slugQuery != null) {
      final slugRows = _db.raw.select(
        '''
SELECT a.id FROM article_index a
WHERE (' ' || replace(replace(substr(lower(a.slug), 2), '-', ' '), '_', ' ') || ' ') LIKE ? ESCAPE '\\'
  AND a.state IN ('active', 'stale')$tagClause
ORDER BY length(a.slug) ASC, a.id ASC
LIMIT ?
''',
        <Object?>[
          '% ${_escapeLike(slugQuery)}%',
          ...tagFilter.params,
          candidateCap,
        ],
      );
      for (final row in slugRows) {
        add(row['id']! as int, SearchLayer.alias, 520);
      }
    }

    // L5 标题 / 标签 FTS（空格分段之间取 AND，提升多词/空格查询召回）
    final phrase = _ftsQuery(normalized);
    for (final row in _ftsRows('search_title', phrase, candidateCap)) {
      add(row, SearchLayer.titleFts, 400);
    }
    // L5b trigram 中缀：只对含拉丁字母的查询使用（中文由 L3 连续子串覆盖），
    // 避免中文长串触发昂贵的 trigram 全索引扫描。
    if (normalized.length >= 3 && RegExp('[A-Za-z]').hasMatch(normalized)) {
      final trigram = _db.raw.select(
        'SELECT rowid FROM search_title_trigram WHERE search_title_trigram MATCH ? LIMIT ?',
        <Object?>[_quote(normalized), candidateCap],
      );
      for (final row in trigram) {
        add(row['rowid']! as int, SearchLayer.titleSubstring, 550);
      }
    }

    // L6 正文（仅 normal 且已缓存；单字查询不参与正文打分，见 SEARCH_SPEC 3.3）
    if (query.includeBody && !singleCjk) {
      final bodyRows = _db.raw.select(
        '''
SELECT search_body.rowid AS id, bm25(search_body) AS rank
FROM search_body
JOIN article_index a ON a.id = search_body.rowid
WHERE search_body MATCH ? AND a.tier = 'normal' AND a.state IN ('active', 'stale')$tagClause
ORDER BY rank LIMIT ?
''',
        <Object?>[phrase, ...tagFilter.params, candidateCap],
      );
      for (final row in bodyRows) {
        final rank = (row['rank'] as num?)?.toDouble() ?? 0;
        final score = (299 - rank).clamp(100, 299).toDouble();
        add(row['id']! as int, SearchLayer.bodyFts, score, body: true);
      }
    }

    // 补齐展示字段：过滤状态与标签；受限词条保留标题与标签，但绝不生成摘要。
    final result = <SearchHit>[];
    for (final hit in hits.values) {
      final row = _db.raw.select(
        "SELECT id, slug, title, tier FROM article_index WHERE id = ? AND state IN ('active', 'stale')",
        <Object?>[hit.articleId],
      );
      if (row.isEmpty) continue;
      final tags = _db.raw
          .select(
              'SELECT tag FROM article_tag WHERE article_id = ? ORDER BY rowid',
              <Object?>[hit.articleId])
          .map((Row item) => item['tag']! as String)
          .toList(growable: false);
      if (!tagFilter.matches(tags)) continue;
      final restricted = _tierOf(row.first['tier']).isBlocked;
      result.add(SearchHit(
        articleId: hit.articleId,
        slug: row.first['slug']! as String,
        title: row.first['title']! as String,
        tags: tags,
        score: hit.score,
        layer: hit.layer,
        restricted: restricted,
        snippet: restricted
            ? null
            : hit.snippet ??
                (bodyOnly.contains(hit.articleId)
                    ? _snippet(hit.articleId, raw)
                    : null),
      ));
    }

    result.sort((SearchHit a, SearchHit b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      final byLayer = a.layer.rank.compareTo(b.layer.rank);
      if (byLayer != 0) return byLayer;
      final byLength = a.title.length.compareTo(b.title.length);
      if (byLength != 0) return byLength;
      return a.title.compareTo(b.title);
    });

    final limited = result.take(limit).toList(growable: false);
    return _results(
      query: query,
      hits: limited,
      bodyScopeOnly:
          limited.any((SearchHit hit) => bodyOnly.contains(hit.articleId)),
      truncated: result.length > limited.length,
      broadQuery: singleCjk,
    );
  }

  SearchResults _results({
    required SearchQuery query,
    required List<SearchHit> hits,
    required bool bodyScopeOnly,
    required bool truncated,
    bool broadQuery = false,
  }) {
    final indexedAt = _db.syncIndexedAt;
    final stale = indexedAt != null &&
        _clock.now().toUtc().difference(indexedAt.toUtc()) > indexTtl;
    return SearchResults(
      query: query,
      hits: hits,
      bodyScopeOnly: bodyScopeOnly,
      truncated: truncated,
      broadQuery: broadQuery,
      indexIndexedAt: indexedAt,
      indexStale: stale,
    );
  }

  /// 只按标签浏览：不输入关键词时也能从标签进入同类词条。
  ///
  /// 受限词条同样只返回标题、标签与受限标记，不含摘要或正文。
  SearchResults _tagOnly(SearchQuery query) {
    final limit = query.limit <= 0 ? 20 : query.limit;
    final filter = _TagFilter(query.tags);
    final rows = _db.raw.select(
      '''
SELECT a.id, a.slug, a.title, a.tier FROM article_index a
WHERE a.state IN ('active', 'stale')${filter.clause}
ORDER BY a.title_norm
LIMIT ?
''',
      <Object?>[...filter.params, limit + 1],
    );
    final hits = <SearchHit>[];
    for (final row in rows) {
      if (hits.length >= limit) break;
      final id = row['id']! as int;
      final tags = _db.raw
          .select(
            'SELECT tag FROM article_tag WHERE article_id = ? ORDER BY rowid',
            <Object?>[id],
          )
          .map((Row item) => item['tag']! as String)
          .toList(growable: false);
      if (!filter.matches(tags)) continue;
      hits.add(
        SearchHit(
          articleId: id,
          slug: row['slug']! as String,
          title: row['title']! as String,
          tags: tags,
          score: 0,
          layer: SearchLayer.titleFts,
          restricted: _tierOf(row['tier']).isBlocked,
        ),
      );
    }
    return _results(
      query: query,
      hits: hits,
      bodyScopeOnly: false,
      truncated: rows.length > hits.length,
    );
  }

  SearchResults _empty(SearchQuery query) => _results(
        query: query,
        hits: const <SearchHit>[],
        bodyScopeOnly: false,
        truncated: false,
      );

  /// slug 查询归一化：`/liyuace-zao-qi-shi-pin` → `liyuace zao qi shi pin`。
  ///
  /// 下划线按字面保留，避免 `_` 被当作通配符或随意拆词。
  static String? _slugQueryOf(String normalized) {
    final value = normalized
        .replaceAll(RegExp(r'^/+'), '')
        .replaceAll(RegExp(r'-+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (value.length < 4 || !_slugQueryPattern.hasMatch(value)) return null;
    return value;
  }

  static ContentTier _tierOf(Object? value) =>
      ContentTier.byWire[value] ?? ContentTier.unknown;

  /// 把空白分隔的查询拆成若干安全短语并用 AND 连接。
  ///
  /// `爱眼 配乐` → `"爱 眼" AND "配 乐"`；段内仍要求连续匹配，
  /// 段与段之间允许不相邻（符合 SEARCH_SPEC 3.2 的分段 AND 语义）。
  static String _ftsQuery(String normalized) {
    final phrases = <String>[];
    for (final part in normalized.split(RegExp(r'\s+'))) {
      if (part.isEmpty) continue;
      final phrase = buildFtsPhrase(part);
      if (phrase != '""') phrases.add(phrase);
    }
    if (phrases.isEmpty) return '""';
    return phrases.join(' AND ');
  }

  /// 单个 CJK 字符查询：命中量过大且区分度低。
  static bool _isSingleCjk(String normalized) {
    final runes = normalized.runes.toList(growable: false);
    if (runes.length != 1) return false;
    final rune = runes.first;
    return (rune >= 0x4E00 && rune <= 0x9FFF) ||
        (rune >= 0x3400 && rune <= 0x4DBF);
  }

  /// 标题层查询：不按 tier 过滤（受限词条按 CONTENT_POLICY 3.2 允许标题/标签命中），
  /// 但只取 `active`/`stale`；更短标题优先作为同分排序依据。
  List<Row> _selectByCondition(
    String condition,
    List<Object?> params,
    _TagFilter tagFilter,
    int limit,
  ) {
    return _db.raw.select(
      "SELECT a.id, a.title_norm FROM article_index a WHERE $condition AND a.state IN ('active', 'stale')${tagFilter.clause} ORDER BY length(a.title_norm) ASC, a.id ASC LIMIT ?",
      <Object?>[...params, ...tagFilter.params, limit],
    );
  }

  List<int> _ftsRows(String table, String phrase, int limit) {
    final rows = _db.raw.select(
      'SELECT rowid FROM $table WHERE $table MATCH ? LIMIT ?',
      <Object?>[phrase, limit],
    );
    return rows.map((Row row) => row['rowid']! as int).toList(growable: false);
  }

  static String _escapeLike(String value) => value
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');

  /// 正文摘要：只对已缓存正文生成，受限内容不会走到这里。
  String? _snippet(int articleId, String raw) {
    final rows = _db.raw.select(
        'SELECT plain_text FROM article_document WHERE article_id = ?',
        <Object?>[articleId]);
    if (rows.isEmpty) return null;
    final text = rows.first['plain_text'] as String?;
    if (text == null || text.isEmpty) return null;
    final index = text.indexOf(raw);
    if (index < 0) return null;
    final start = index - 40 < 0 ? 0 : index - 40;
    final end = index + raw.length + 60 > text.length
        ? text.length
        : index + raw.length + 60;
    final body = text.substring(start, end).replaceAll(RegExp(r'\s+'), ' ');
    return '${start > 0 ? '…' : ''}$body${end < text.length ? '…' : ''}';
  }

  static String _quote(String value) => '"${value.replaceAll('"', '""')}"';
}

/// 标签筛选：同一维度内 OR，不同维度之间 AND（`SEARCH_SPEC` 第 7 节）。
final class _TagFilter {
  _TagFilter(List<String> tags) : groups = _group(tags);

  final List<List<String>> groups;

  bool get isEmpty => groups.isEmpty;

  String get clause {
    if (groups.isEmpty) return '';
    final conditions = groups.map((List<String> group) {
      final exists = group
          .map((String _) =>
              'EXISTS (SELECT 1 FROM article_tag t WHERE t.article_id = a.id AND t.tag = ?)')
          .join(' OR ');
      return '($exists)';
    }).join(' AND ');
    return ' AND $conditions';
  }

  List<String> get params => <String>[for (final group in groups) ...group];

  bool matches(List<String> articleTags) =>
      groups.every((List<String> group) => group.any(articleTags.contains));

  static List<List<String>> _group(List<String> tags) {
    final byDimension = <String, List<String>>{};
    for (final tag in tags) {
      byDimension
          .putIfAbsent(TagMapper.dimensionOf(tag), () => <String>[])
          .add(tag);
    }
    return byDimension.values.toList(growable: false);
  }
}
