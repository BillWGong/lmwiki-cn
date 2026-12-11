/// `/all:all` 索引页适配器。
///
/// 结构（Phase 0 验证）：`#page-content` 内多张 `table.wiki-content-table`，
/// 每行 `td[0] > a[href]` + `td[1] > span.article-link[style="/* tags */"]`。
/// 解析失败必须显式报错，不能把「没有解析到行」当成「站点为空」。
library;

import 'package:html/parser.dart' as html_parser;

import '../models/errors.dart';
import '../policy/content_policy.dart';

/// 索引解析统计，用于诊断结构变化。
final class IndexParseStats {
  const IndexParseStats({
    required this.rows,
    required this.accepted,
    required this.skippedNamespace,
    required this.skippedNoLink,
    required this.missingTags,
  });

  final int rows;
  final int accepted;
  final int skippedNamespace;
  final int skippedNoLink;
  final int missingTags;
}

/// 索引条目（未入库）。
final class IndexedArticle {
  const IndexedArticle({
    required this.slug,
    required this.title,
    required this.tags,
    required this.url,
  });

  final String slug;
  final String title;
  final List<String> tags;
  final String url;
}

/// 索引快照。
final class ArticleIndexSnapshot {
  const ArticleIndexSnapshot({
    required this.articles,
    required this.stats,
    required this.fetchedFrom,
  });

  final List<IndexedArticle> articles;
  final IndexParseStats stats;
  final String fetchedFrom;
}

class ArticleIndexAdapter {
  const ArticleIndexAdapter();

  /// 允许作为词条的路径。带命名空间的页面、讨论区与特殊页一律排除。
  static bool isArticleSlug(String slug) {
    if (!slug.startsWith('/') || slug == '/') return false;
    final path = slug.substring(1);
    if (path.contains(':')) return false;
    if (path.isEmpty) return false;
    const prefixes = <String>[
      'forum/',
      'tag/',
      'feed/',
      'search/',
      'all',
      'system',
      'nav',
      'component',
      'guide',
      'deleted'
    ];
    for (final prefix in prefixes) {
      if (path == prefix || path.startsWith('$prefix/')) return false;
    }
    return true;
  }

  /// 解析索引页。
  ArticleIndexSnapshot parse(String html,
      {required Uri baseUrl, required DateTime fetchedAt}) {
    final document = html_parser.parse(html);
    final content = document.querySelector('#page-content');
    if (content == null) {
      throw const UpstreamStructureChangedError('索引页缺少 #page-content');
    }
    final tables = content.querySelectorAll('table.wiki-content-table');
    if (tables.isEmpty) {
      throw const UpstreamStructureChangedError(
          '索引页缺少 table.wiki-content-table');
    }

    final seen = <String>{};
    final articles = <IndexedArticle>[];
    var rows = 0;
    var skippedNamespace = 0;
    var skippedNoLink = 0;
    var missingTags = 0;

    for (final table in tables) {
      for (final row in table.querySelectorAll('tr')) {
        final cells = row.children;
        if (cells.length < 2) {
          skippedNoLink += 1;
          continue;
        }
        rows += 1;
        final anchor = cells[0].querySelector('a[href]');
        final href = anchor?.attributes['href'];
        if (anchor == null || href == null || !href.startsWith('/')) {
          skippedNoLink += 1;
          continue;
        }
        if (!isArticleSlug(href)) {
          skippedNamespace += 1;
          continue;
        }
        if (!seen.add(href)) continue;

        final title = anchor.text.trim();
        final styleElement = cells[1].querySelector('span.article-link');
        final tags = parseTagComment(styleElement?.attributes['style']);
        if (tags.isEmpty) missingTags += 1;
        articles.add(IndexedArticle(
          slug: href,
          title: title.isEmpty ? href.substring(1) : title,
          tags: tags,
          url: baseUrl.resolve(href).toString(),
        ));
      }
    }

    if (articles.isEmpty) {
      throw UpstreamStructureChangedError(
        '索引页解析结果为空',
        details: <String, Object?>{
          'rows': rows,
          'skippedNamespace': skippedNamespace
        },
      );
    }
    if (missingTags > articles.length * 0.3) {
      throw UpstreamStructureChangedError(
        '超过 30% 的索引条目缺少标签，疑似结构变化',
        details: <String, Object?>{
          'missing': missingTags,
          'accepted': articles.length
        },
      );
    }

    return ArticleIndexSnapshot(
      articles: articles,
      stats: IndexParseStats(
        rows: rows,
        accepted: articles.length,
        skippedNamespace: skippedNamespace,
        skippedNoLink: skippedNoLink,
        missingTags: missingTags,
      ),
      fetchedFrom: baseUrl.toString(),
    );
  }

  /// 解析 `style="/* 标签1 标签2 */"`。
  static List<String> parseTagComment(String? style) {
    if (style == null || style.trim().isEmpty) return const <String>[];
    final match = RegExp(r'/\*\s*(.*?)\s*\*/').firstMatch(style);
    if (match == null) return const <String>[];
    final raw = match.group(1)?.trim() ?? '';
    if (raw.isEmpty) return const <String>[];
    return raw
        .split(RegExp(r'\s+'))
        .where((String tag) => tag.isNotEmpty)
        .toList(growable: false);
  }

  /// 依据标签判定分级（写入索引前）。
  static bool isRestricted(List<String> tags) =>
      const ContentPolicy().evaluate(tags).restricted;
}
