/// sitemap 适配器。
///
/// 只作为增量变更水位（`lastmod`），不用于正文抓取；
/// 解析失败必须报错，不能返回空快照覆盖已有水位。
library;

import 'package:xml/xml.dart';

import '../models/errors.dart';

/// 单条 sitemap 记录。
final class SitemapEntry {
  const SitemapEntry({required this.slug, required this.lastModified});

  final String slug;
  final DateTime? lastModified;
}

/// sitemap 快照。
final class SitemapSnapshot {
  const SitemapSnapshot({
    required this.entries,
    required this.withLastModified,
    required this.withoutLastModified,
  });

  final Map<String, SitemapEntry> entries;
  final int withLastModified;
  final int withoutLastModified;
}

class SitemapAdapter {
  const SitemapAdapter();

  /// 解析 `<urlset><url><loc/><lastmod/></url></urlset>`。
  SitemapSnapshot parse(String xmlText) {
    final XmlDocument document;
    try {
      document = XmlDocument.parse(xmlText);
    } on XmlException catch (error) {
      throw UpstreamStructureChangedError('sitemap 不是合法 XML',
          details: <String, Object?>{'error': error.message});
    }
    final urlElements = document.descendants
        .whereType<XmlElement>()
        .where((XmlElement element) => element.name.local == 'url')
        .toList(growable: false);
    if (urlElements.isEmpty) {
      throw const UpstreamStructureChangedError('sitemap 中没有 <url> 记录');
    }

    final entries = <String, SitemapEntry>{};
    var withLastModified = 0;
    var withoutLastModified = 0;
    for (final element in urlElements) {
      String? loc;
      String? lastmod;
      for (final child in element.children.whereType<XmlElement>()) {
        if (child.name.local == 'loc') loc = child.innerText.trim();
        if (child.name.local == 'lastmod') lastmod = child.innerText.trim();
      }
      if (loc == null || loc.isEmpty) continue;
      final uri = Uri.tryParse(loc);
      if (uri == null) continue;
      final slug = uri.path.isEmpty ? '/' : uri.path;
      final parsed = lastmod == null || lastmod.isEmpty
          ? null
          : DateTime.tryParse(lastmod)?.toUtc();
      if (parsed == null) {
        withoutLastModified += 1;
      } else {
        withLastModified += 1;
      }
      entries[slug] = SitemapEntry(slug: slug, lastModified: parsed);
    }

    if (entries.isEmpty) {
      throw const UpstreamStructureChangedError('sitemap 没有有效 URL');
    }
    return SitemapSnapshot(
      entries: entries,
      withLastModified: withLastModified,
      withoutLastModified: withoutLastModified,
    );
  }
}
