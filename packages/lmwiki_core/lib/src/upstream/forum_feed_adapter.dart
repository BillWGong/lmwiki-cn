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
  });

  final String title;
  final String url;
  final String? author;
  final DateTime? publishedAt;
  final String summary;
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
    final items = <ForumFeedItem>[];
    for (final item in document.findAllElements('item')) {
      final title = _text(item, 'title');
      final link = _text(item, 'link');
      if (title.isEmpty || link.isEmpty) continue;
      items.add(
        ForumFeedItem(
          title: title,
          url: link,
          author: _nonEmpty(_text(item, 'author')),
          publishedAt: _parseRfc822(_text(item, 'pubDate')),
          summary: _summaryOf(_text(item, 'description')),
        ),
      );
    }
    if (items.isEmpty) {
      throw const UpstreamStructureChangedError('论坛 RSS 没有条目');
    }
    return ForumFeedSnapshot(
      items: List<ForumFeedItem>.unmodifiable(items),
      fetchedAt: fetchedAt,
      sourceUrl: baseUrl.toString(),
    );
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
