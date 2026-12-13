/// 论坛 RSS 适配器（P4-06 论坛动态）。
///
/// 来源：`/feed/forum/posts.xml`（Phase 0 实测 60 条，含作者、时间与正文 HTML）。
/// 只做只读摘要：标题、链接、作者、时间、纯文本摘要；不执行脚本、不缓存全文。
library;

import 'package:html/parser.dart' as html_parser;
import 'package:xml/xml.dart';

import '../models/errors.dart';

/// 一条论坛动态。
final class ForumFeedItem {
  const ForumFeedItem({
    required this.title,
    required this.url,
    this.author,
    this.publishedAt,
    this.summary = '',
    this.threadId,
    this.postId,
    this.replyCount = 1,
    this.participants = const <String>[],
  });

  final String title;
  final String url;
  final String? author;
  final DateTime? publishedAt;
  final String summary;

  /// `t-` 后的主题编号；无法识别时为 null。
  final int? threadId;

  /// `#post-` 后的帖子编号；用于精确定位。
  final int? postId;

  /// 本主题在该 RSS 窗口内出现的动态条数（不是站点总回复数）。
  final int replyCount;

  /// 该主题在窗口内出现的参与者（按首次出现顺序，去重）。
  final List<String> participants;
}

final class ForumFeedSnapshot {
  const ForumFeedSnapshot({
    required this.items,
    required this.fetchedAt,
    required this.sourceUrl,
  });

  final List<ForumFeedItem> items;
  final DateTime fetchedAt;
  final String sourceUrl;
}

class ForumFeedAdapter {
  const ForumFeedAdapter();

  ForumFeedSnapshot parse(
    String xml, {
    required Uri baseUrl,
    required DateTime fetchedAt,
  }) {
    final trimmed = xml.trimLeft();
    if (!trimmed.startsWith('<?xml') && !trimmed.startsWith('<rss')) {
      throw const UpstreamStructureChangedError('论坛 RSS 不是 XML');
    }
    late final XmlDocument document;
    try {
      document = XmlDocument.parse(xml);
    } on XmlParserException {
      throw const UpstreamStructureChangedError('论坛 RSS 解析失败');
    }
    if (document.findAllElements('channel').isEmpty) {
      throw const UpstreamStructureChangedError('论坛 RSS 缺少 channel');
    }
    final raw = <ForumFeedItem>[];
    final seenPosts = <String>{};
    for (final item in document.findAllElements('item')) {
      final title = _text(item, 'title');
      final link = _text(item, 'link');
      if (title.isEmpty || link.isEmpty) continue;
      final uri = Uri.tryParse(link);
      final threadId = _threadIdOf(uri);
      final postId = _postIdOf(uri);
      // 同一帖子在 RSS 中重复出现时只保留一条。
      final key = postId != null ? 'post:$postId' : 'url:$link';
      if (!seenPosts.add(key)) continue;
      raw.add(
        ForumFeedItem(
          title: title,
          url: link,
          author: _nonEmpty(_text(item, 'author')),
          publishedAt: _parseRfc822(_text(item, 'pubDate')),
          summary: _summaryOf(_text(item, 'description')),
          threadId: threadId,
          postId: postId,
        ),
      );
    }
    if (raw.isEmpty) {
      throw const UpstreamStructureChangedError('论坛 RSS 没有条目');
    }

    // 同一主题的多条活动聚合为一条，保留最新一条的标题/摘要/时间，
    // 并给出 RSS 窗口内的动态条数与参与者；不声称是站点总回复数。
    final grouped = <String, ForumFeedItem>{};
    for (final item in raw) {
      final key = item.threadId == null ? 'post:${item.url}' : 't:${item.threadId}';
      final existing = grouped[key];
      if (existing == null) {
        grouped[key] = item;
        continue;
      }
      final authors = <String>[
        if (existing.author != null) existing.author!,
        ...existing.participants,
        if (item.author != null) item.author!,
      ];
      final unique = <String>[];
      for (final name in authors) {
        if (!unique.contains(name)) unique.add(name);
      }
      grouped[key] = ForumFeedItem(
        title: existing.title,
        url: existing.url,
        author: existing.author,
        publishedAt: existing.publishedAt,
        summary: existing.summary,
        threadId: existing.threadId,
        postId: existing.postId,
        replyCount: existing.replyCount + 1,
        participants: List<String>.unmodifiable(unique),
      );
    }

    return ForumFeedSnapshot(
      items: List<ForumFeedItem>.unmodifiable(grouped.values),
      fetchedAt: fetchedAt,
      sourceUrl: baseUrl.toString(),
    );
  }

  static int? _threadIdOf(Uri? uri) {
    if (uri == null) return null;
    final match = RegExp(r'^/forum/t-(\d+)').firstMatch(uri.path);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  static int? _postIdOf(Uri? uri) {
    if (uri == null) return null;
    final match = RegExp(r'^post-(\d+)$').firstMatch(uri.fragment);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  /// 取第一个同名子元素的纯文本；`link` 在 HTML 里是空元素，必须按 XML 解析。
  static String _text(XmlElement node, String tag) {
    for (final element in node.findElements(tag)) {
      final text = element.innerText.trim();
      if (text.isNotEmpty) return text;
    }
    return '';
  }

  static String? _nonEmpty(String value) => value.isEmpty ? null : value;

  static String _summaryOf(String html) {
    if (html.isEmpty) return '';
    final text = html_parser
            .parse(html)
            .documentElement
            ?.text
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim() ??
        '';
    return text.length <= 160 ? text : '${text.substring(0, 160)}…';
  }

  /// RSS 使用 RFC 822（`Wed, 02 Oct 2024 13:00:00 +0000`）。
  static DateTime? _parseRfc822(String raw) {
    if (raw.isEmpty) return null;
    const months = <String, int>{
      'Jan': 1,
      'Feb': 2,
      'Mar': 3,
      'Apr': 4,
      'May': 5,
      'Jun': 6,
      'Jul': 7,
      'Aug': 8,
      'Sep': 9,
      'Oct': 10,
      'Nov': 11,
      'Dec': 12,
    };
    final match = RegExp(
      r'(\d{1,2})\s+([A-Za-z]{3})\s+(\d{4})\s+(\d{2}):(\d{2}):(\d{2})\s*([+-]\d{4})?',
    ).firstMatch(raw);
    if (match == null) return null;
    final month = months[match.group(2)!];
    if (month == null) return null;
    final zone = match.group(7);
    var offset = Duration.zero;
    if (zone != null) {
      final sign = zone.startsWith('-') ? -1 : 1;
      offset = Duration(
        hours: sign * int.parse(zone.substring(1, 3)),
        minutes: sign * int.parse(zone.substring(3, 5)),
      );
    }
    final parsed = DateTime.utc(
      int.parse(match.group(3)!),
      month,
      int.parse(match.group(1)!),
      int.parse(match.group(4)!),
      int.parse(match.group(5)!),
      int.parse(match.group(6)!),
    );
    return parsed.subtract(offset);
  }
}
