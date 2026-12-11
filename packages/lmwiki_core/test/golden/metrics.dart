/// 解析质量指标（Dart 版，零网络）。
///
/// 算法与 `research/probes/09_quality_metrics.py` 一致：
/// 3-gram 召回 / 精确、8-gram 重复率、结构保真度、脚注双向匹配、链接可解析率、未支持块。
/// 基准文本来自夹具 DOM（去掉脚本与重复 UI 文案），不依赖 Python 运行时。
library;

import 'dart:io';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:lmwiki_core/src/parser/html_dom.dart';

/// 单篇指标。
class ArticleMetrics {
  ArticleMetrics({
    required this.slug,
    required this.recall,
    required this.precision,
    required this.duplication8,
    required this.structure,
    required this.structureFidelity,
    required this.footnoteRefs,
    required this.footnoteItems,
    required this.linksTotal,
    required this.linksInternal,
    required this.linksResolvable,
    required this.unsupported,
  });

  final String slug;
  final double recall;
  final double precision;
  final double duplication8;
  final Map<String, ({int expected, int parsed})> structure;
  final double structureFidelity;
  final Set<int> footnoteRefs;
  final Set<int> footnoteItems;
  final int linksTotal;
  final int linksInternal;
  final int linksResolvable;
  final int unsupported;

  bool get footnoteOk =>
      footnoteRefs.length == footnoteItems.length &&
      footnoteRefs.containsAll(footnoteItems);

  Map<String, Object?> toJson() => <String, Object?>{
        'slug': slug,
        'recall_3gram': recall,
        'precision_3gram': precision,
        'duplication_8gram': duplication8,
        'structure_fidelity': structureFidelity,
        'structure': <String, Object?>{
          for (final entry in structure.entries)
            entry.key: <String, Object?>{
              'expected': entry.value.expected,
              'parsed': entry.value.parsed,
              'ok': entry.value.expected == entry.value.parsed,
            },
        },
        'footnote_refs': footnoteRefs.length,
        'footnote_items': footnoteItems.length,
        'footnote_ok': footnoteOk,
        'links_total': linksTotal,
        'links_internal': linksInternal,
        'links_resolvable': linksResolvable,
        'unsupported': unsupported,
      };
}

const List<String> _baselineDropClasses = <String>[
  'collapsible-block-folded',
  'foldable-list-container',
  'colmod-link-top',
  'short',
];

/// 基准文本：夹具 DOM 去掉脚本与重复 UI 文案后的纯文本（去空白）。
String baselineText(String html) {
  final fragment = html_parser.parseFragment(html);
  for (final className in _baselineDropClasses) {
    for (final element in allByClass(fragment, className)) {
      element.remove();
    }
  }
  for (final element in descendants(fragment).toList(growable: false)) {
    final name = element.localName ?? '';
    if (name == 'script' || name == 'style' || name == 'noscript') {
      element.remove();
    }
  }
  return textOf(fragment).replaceAll(RegExp(r'\s+'), '');
}

/// 解析结果扁平化（与 Python `flatten` 一致）。
({
  String text,
  Set<int> footnoteRefs,
  Set<int> footnoteItems,
  List<LinkInline> links,
  int unsupported
}) flatten(
  List<ContentBlock> blocks,
) {
  final buffer = StringBuffer();
  final footnoteRefs = <int>{};
  final footnoteItems = <int>{};
  final links = <LinkInline>[];
  var unsupported = 0;

  void inlines(List<InlineContent> nodes) {
    for (final node in nodes) {
      switch (node) {
        case TextInline(:final text):
          buffer.write(text);
        case LinkInline(:final text):
          buffer.write(text);
          links.add(node);
        case UserInline(:final name):
          buffer.write(name);
        case FootnoteRefInline(:final index):
          // 指标口径：脚注引用按页面上可见的上标数字计入。
          // Python 参考实现写入 `[n]`（Markdown 语法），会在基准中制造不存在的方括号，
          // 系统性拉低约 2% 的 3-gram 召回；这里按可见文本比较，不改变正文内容。
          buffer.write('$index');
          footnoteRefs.add(index);
        case ImageInline(:final alt):
          buffer.write(alt);
      }
    }
  }

  void walk(List<ContentBlock> items) {
    for (final block in items) {
      if (block is ParagraphBlock) {
        inlines(block.inlines);
      } else if (block is HeadingBlock) {
        inlines(block.inlines);
      } else if (block is ListBlock) {
        for (final item in block.items) {
          inlines(item.inlines);
          walk(item.children);
        }
      } else if (block is TableBlock) {
        for (final row in block.rows) {
          for (final cell in row) {
            inlines(cell);
          }
        }
      } else if (block is QuoteBlock) {
        walk(block.blocks);
      } else if (block is CollapsibleBlock) {
        buffer.write(block.label);
        walk(block.blocks);
      } else if (block is TabViewBlock) {
        for (final tab in block.tabs) {
          buffer.write(tab.label);
          walk(tab.blocks);
        }
      } else if (block is ImageBlock) {
        final gate = block.gate;
        if (gate != null) {
          buffer.write(gate.title);
          buffer.write(gate.message);
          buffer.write(gate.revealLabel ?? '');
        }
        inlines(block.caption);
      } else if (block is GalleryBlock) {
        for (final image in block.images) {
          buffer.write(image.alt);
        }
      } else if (block is FoundRecordBlock) {
        for (final header in block.headers) {
          buffer.write(header);
        }
        for (final row in block.rows) {
          for (final value in row.values) {
            buffer.write(value);
          }
        }
      } else if (block is FootnotesBlock) {
        buffer.write(block.title);
        for (final item in block.items) {
          footnoteItems.add(item.index);
          inlines(item.inlines);
        }
      } else if (block is CodeBlock) {
        buffer.write(block.text);
      } else if (block is EmbedBlock) {
        buffer.write(block.title);
      } else if (block is UnsupportedBlock) {
        buffer.write(block.text);
        unsupported += 1;
      }
    }
  }

  walk(blocks);
  return (
    text: buffer.toString().replaceAll(RegExp(r'\s+'), ''),
    footnoteRefs: footnoteRefs,
    footnoteItems: footnoteItems,
    links: links,
    unsupported: unsupported,
  );
}

Map<String, int> ngrams(String text, int n) {
  final result = <String, int>{};
  for (var i = 0; i + n <= text.length; i++) {
    final gram = text.substring(i, i + n);
    result[gram] = (result[gram] ?? 0) + 1;
  }
  return result;
}

/// 结构期望值：来自夹具 DOM。
Map<String, int> expectedStructure(String html) {
  final fragment = html_parser.parseFragment(html);
  final galleries = <Element>[];
  for (final element in descendants(fragment)) {
    if (element.classes.contains('gallery-grid-box') ||
        element.classes.contains('gallery-box')) {
      var hasGalleryAncestor = false;
      Element? current = element.parent;
      while (current != null) {
        if (current.classes.contains('gallery-grid-box') ||
            current.classes.contains('gallery-box')) {
          hasGalleryAncestor = true;
          break;
        }
        current = current.parent;
      }
      if (!hasGalleryAncestor) galleries.add(element);
    }
  }
  final collapsibles = allByClass(fragment, 'collapsible-block');
  final gated = collapsibles.where((Element element) {
    Element? current = element.parent;
    while (current != null) {
      if (current.classes.contains('image-block-warn') ||
          current.classes.contains('image-block-long')) {
        return true;
      }
      current = current.parent;
    }
    return false;
  }).length;
  final embeds = descendants(fragment).where((Element element) {
    if (element.localName != 'iframe') return false;
    final src = element.attributes['src'] ?? '';
    return src.contains('player.bilibili.com') ||
        src.contains('component/audio');
  }).length;

  return <String, int>{
    'table': allByClass(fragment, 'wiki-content-table').length,
    'image': allByClass(fragment, 'scp-image-block').length,
    'gallery': galleries.length,
    'collapsible': collapsibles.length - gated,
    'tabview': allByClass(fragment, 'yui-navset').length,
    'embed': embeds,
    'foundRecord': allByClass(fragment, 'forum-group').length,
  };
}

/// 计算单篇指标。
ArticleMetrics computeMetrics({
  required String slug,
  required String fixtureHtml,
  required ArticleDocument document,
  required Set<String> knownPaths,
}) {
  final baseline = baselineText(fixtureHtml);
  final flat = flatten(document.blocks);
  final baseGrams = ngrams(baseline, 3);
  final parsedGrams = ngrams(flat.text, 3);

  var overlap = 0;
  for (final entry in baseGrams.entries) {
    final other = parsedGrams[entry.key];
    if (other != null) overlap += entry.value < other ? entry.value : other;
  }
  final baseTotal =
      baseGrams.values.fold<int>(0, (int sum, int value) => sum + value);
  final parsedTotal =
      parsedGrams.values.fold<int>(0, (int sum, int value) => sum + value);
  final recall = baseTotal == 0 ? 1.0 : overlap / baseTotal;
  final precision = parsedTotal == 0 ? 1.0 : overlap / parsedTotal;

  final grams8 = ngrams(flat.text, 8);
  final total8 =
      grams8.values.fold<int>(0, (int sum, int value) => sum + value);
  final duplication = total8 == 0 ? 0.0 : 1 - grams8.length / total8;

  final expected = expectedStructure(fixtureHtml);
  final parsedCounts = <String, int>{};
  for (final block in document.allBlocks) {
    parsedCounts[block.type] = (parsedCounts[block.type] ?? 0) + 1;
  }
  final structure = <String, ({int expected, int parsed})>{
    for (final entry in expected.entries)
      entry.key: (expected: entry.value, parsed: parsedCounts[entry.key] ?? 0),
  };
  final okCount = structure.values
      .where((({int expected, int parsed}) value) =>
          value.expected == value.parsed)
      .length;
  final fidelity = structure.isEmpty ? 1.0 : okCount / structure.length;

  var resolvable = 0;
  for (final link in flat.links.where((LinkInline link) => link.internal)) {
    if (isResolvable(link.href, knownPaths)) resolvable += 1;
  }

  return ArticleMetrics(
    slug: slug,
    recall: recall,
    precision: precision,
    duplication8: duplication,
    structure: structure,
    structureFidelity: fidelity,
    footnoteRefs: flat.footnoteRefs,
    footnoteItems: flat.footnoteItems,
    linksTotal: flat.links.length,
    linksInternal: flat.links.where((LinkInline link) => link.internal).length,
    linksResolvable: resolvable,
    unsupported: flat.unsupported,
  );
}

/// 站内链接是否可解析（以 sitemap 路径集合为基准）。
bool isResolvable(String href, Set<String> knownPaths) {
  var path = href;
  if (path.contains('lostmedia.wikidot.com')) {
    path =
        '/${path.split('lostmedia.wikidot.com').last.replaceFirst(RegExp(r'^/+'), '')}';
  }
  path = path.split('#').first.split('?').first;
  if (!path.startsWith('/')) path = '/$path';
  if (knownPaths.contains(path)) return true;
  return path.startsWith('/system:') ||
      path.startsWith('/guide:') ||
      path.startsWith('/forum/') ||
      path.startsWith('/nav:') ||
      path.startsWith('/component:') ||
      path.startsWith('/search:') ||
      path.startsWith('/tag/');
}

/// 读取 sitemap 路径清单。
Set<String> loadKnownPaths(String path) => File(path)
    .readAsLinesSync()
    .where((String line) => line.isNotEmpty && !line.startsWith('#'))
    .toSet();
