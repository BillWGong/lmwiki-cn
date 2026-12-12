/// 搜索服务。
///
/// 三索引（`docs/SEARCH_SPEC.md`）：
/// - `search_title`：标题 / 标签 / 别名，单字切分；
/// - `search_title_trigram`：标题中缀（英文）与连续子串；
/// - `search_body`：仅已缓存正文。
///
/// 全站标题搜索不依赖正文下载；受限词条永远不进入结果。
library;

import 'package:sqlite3/sqlite3.dart';

import '../database/lmwiki_database.dart';
import '../models/entities.dart';
import '../models/errors.dart';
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
  });

  final int articleId;
  final String slug;
  final String title;
  final List<String> tags;
  final double score;
  final SearchLayer layer;

  /// 仅正文已缓存且非受限时提供。
  final String? snippet;
}

/// 搜索结果。
final class SearchResults {
  const SearchResults({
    required this.query,
    required this.hits,
    required this.bodyScopeOnly,
    required this.truncated,
    this.broadQuery = false,
  });

  final SearchQuery query;
  final List<SearchHit> hits;

  /// true 表示命中包含「已缓存正文」，UI 需标注范围。
  final bool bodyScopeOnly;
  final bool truncated;

  /// true 表示单字查询，UI 应提示「结果较多，请输入更多字词」。
  final bool broadQuery;
}

class SearchService {
  SearchService(this._db);

  final LmWikiDatabase _db;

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

  static final RegExp _separatorPattern = RegExp(r'[·\-\u2010-\u2015_.\s]+');

  SearchResults _execute(SearchQuery query, String raw) {
    final limit = query.limit <= 0 ? 20 : query.limit;
    final normalized = normalizeTitle(raw);
    if (normalized.isEmpty) return _empty(query);
    final singleCjk = _isSingleCjk(normalized);
    final tagFilter = _TagFilter(query.tags);
    final tagClause = tagFilter.clause;
    // FTS 层先取候选再在 Dart 侧校验分级/状态/标签：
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

    // L1 完全匹配
    for (final row in _selectByCondition(
        'a.title_norm = ?', <Object?>[normalized], tagFilter, limit)) {
      add(row['id']! as int, SearchLayer.exactTitle, 1000);
    }
    // L2 前缀
    for (final row in _selectByCondition(
      "a.title_norm LIKE ? ESCAPE '\\'",
      <Object?>['${_escapeLike(normalized)}%'],
      tagFilter,
      limit,
    )) {
      add(row['id']! as int, SearchLayer.titlePrefix,
          800 - (row['title_norm']! as String).length.toDouble());
    }
    // L3 连续子串
    for (final row in _selectByCondition('instr(a.title_norm, ?) > 0',
        <Object?>[normalized], tagFilter, limit)) {
      add(row['id']! as int, SearchLayer.titleSubstring,
          600 - (row['title_norm']! as String).length.toDouble());
    }
    // L3b 去符号连续子串：让 `911` 命中 `9·11`（SEARCH_SPEC 3.2）。
    for (final row in _db.raw.select(
      '''
SELECT a.id, a.title_norm FROM article_index a
WHERE instr(replace(replace(replace(replace(a.title_norm, '·', ''), '-', ''), '.', ''), ' ', ''), ?) > 0
  AND a.tier = 'normal' AND a.state IN ('active', 'stale')$tagClause
LIMIT ?
''',
      <Object?>[normalized, ...tagFilter.params, limit],
    )) {
      add(row['id']! as int, SearchLayer.titleSubstring,
          590 - (row['title_norm']! as String).length.toDouble());
    }
    // L4 别名（slug 别名）
    final aliasRows = _db.raw.select(
      '''
SELECT a.id FROM article_index a
JOIN slug_alias s ON s.new_slug = a.slug
WHERE replace(replace(s.old_slug, '/', ''), '_', ' ') = ?
  AND a.tier = 'normal' AND a.state IN ('active', 'stale')
$tagClause
LIMIT ?
''',
      <Object?>[normalized, ...tagFilter.params, limit],
    );
    for (final row in aliasRows) {
      add(row['id']! as int, SearchLayer.alias, 500);
    }

    // L5 标题 / 标签 FTS
    final phrase = buildFtsPhrase(raw);
    for (final row in _ftsRows('search_title', phrase, candidateCap)) {
      add(row, SearchLayer.titleFts, 400);
    }
    // L5b trigram 中缀：只对含拉丁字母的查询使用（中文由 L3 连续子串覆盖），
    // 避免中文长串触发昂贵的 trigram 全索引扫描。
    if (normalized.length >= 3 && RegExp('[A-Za-z]').hasMatch(normalized)) {
      final trigram = _db.raw.select(
        'SELECT rowid FROM search_title_trigram WHERE search_title_trigram MATCH ? LIMIT ?',
        <Object?>[_quote(raw), candidateCap],
      );
      for (final row in trigram) {
        add(row['rowid']! as int, SearchLayer.titleSubstring, 550);
      }
    }

    // L6 正文（单字查询不参与正文打分，只作为过滤条件，见 SEARCH_SPEC 3.3）
    if (query.includeBody && !singleCjk) {
      final bodyRows = _db.raw.select(
        'SELECT rowid, bm25(search_body) AS rank FROM search_body '
        'WHERE search_body MATCH ? ORDER BY rank LIMIT ?',
        <Object?>[phrase, candidateCap],
      );
      for (final row in bodyRows) {
        final rank = (row['rank'] as num?)?.toDouble() ?? 0;
        final score = (299 - rank).clamp(100, 299).toDouble();
        add(row['rowid']! as int, SearchLayer.bodyFts, score, body: true);
      }
    }

    // 过滤受限 / 已消失 / 标签不符，并补齐展示字段
    final result = <SearchHit>[];
    for (final hit in hits.values) {
      final row = _db.raw.select(
        "SELECT id, slug, title FROM article_index WHERE id = ? AND tier = 'normal' AND state IN ('active', 'stale')",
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
      result.add(SearchHit(
        articleId: hit.articleId,
        slug: row.first['slug']! as String,
        title: row.first['title']! as String,
        tags: tags,
        score: hit.score,
        layer: hit.layer,
        snippet: hit.snippet ??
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
    return SearchResults(
      query: query,
      hits: limited,
      bodyScopeOnly:
          limited.any((SearchHit hit) => bodyOnly.contains(hit.articleId)),
      truncated: result.length > limited.length,
      broadQuery: singleCjk,
    );
  }

  /// 只按标签浏览：不输入关键词时也能从标签进入同类词条。
  SearchResults _tagOnly(SearchQuery query) {
    final limit = query.limit <= 0 ? 20 : query.limit;
    final filter = _TagFilter(query.tags);
    final rows = _db.raw.select(
      '''
SELECT a.id, a.slug, a.title FROM article_index a
WHERE a.tier = 'normal' AND a.state IN ('active', 'stale')${filter.clause}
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
        ),
      );
    }
    return SearchResults(
      query: query,
      hits: hits,
      bodyScopeOnly: false,
      truncated: rows.length > hits.length,
    );
  }

  SearchResults _empty(SearchQuery query) => SearchResults(
        query: query,
        hits: const <SearchHit>[],
        bodyScopeOnly: false,
        truncated: false,
      );

  /// 单个 CJK 字符查询：命中量过大且区分度低。
  static bool _isSingleCjk(String normalized) {
    final runes = normalized.runes.toList(growable: false);
    if (runes.length != 1) return false;
    final rune = runes.first;
    return (rune >= 0x4E00 && rune <= 0x9FFF) ||
        (rune >= 0x3400 && rune <= 0x4DBF);
  }

  List<Row> _selectByCondition(
    String condition,
    List<Object?> params,
    _TagFilter tagFilter,
    int limit,
  ) {
    return _db.raw.select(
      "SELECT a.id, a.title_norm FROM article_index a WHERE $condition AND a.tier = 'normal' AND a.state IN ('active', 'stale')${tagFilter.clause} LIMIT ?",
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
