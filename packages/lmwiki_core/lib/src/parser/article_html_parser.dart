/// 词条 HTML 解析器（Dart 移植版）。
///
/// 与 `research/probes/04_parse_poc.py` 保持同一套规则；Python 版是参考实现与回归基线。
/// 安全边界：不执行脚本、不绑定内联事件、只识别白名单嵌入提供方，
/// 未知元素一律降级为 [UnsupportedBlock]（`docs/CONTENT_POLICY.md` 第 7 节）。
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import '../community/community_urls.dart';
import '../media/embed_policy.dart';
import '../media/media_policy.dart';
import '../models/article_document.dart';
import '../models/community.dart';
import '../models/content_block.dart';
import '../models/entities.dart';
import '../models/errors.dart';
import '../models/inline_content.dart';
import 'html_dom.dart';
import 'user_reference_dom.dart';

/// 页面级元信息。正文夹具不含站点外壳，因此由调用方从 manifest 提供。
final class PageMeta {
  const PageMeta({
    this.pageId,
    this.title,
    this.tags = const <String>[],
    this.revision,
    this.createdAt,
    this.createdBy,
    this.createdByRef,
    this.lastEditedAt,
    this.lastEditedBy,
    this.lastEditedByRef,
    this.rewritten = false,
    this.discussionUrl,
    this.discussionCount,
  });

  /// Wikidot 数字页面 ID；夹具无站点外壳时可显式提供。
  final int? pageId;

  final String? title;
  final List<String> tags;
  final int? revision;
  final DateTime? createdAt;
  final String? createdBy;
  final UserReference? createdByRef;
  final DateTime? lastEditedAt;
  final String? lastEditedBy;
  final UserReference? lastEditedByRef;
  final bool rewritten;
  final String? discussionUrl;
  final int? discussionCount;
}

/// 解析结果。
final class ParsedPage {
  const ParsedPage(this.document);

  final ArticleDocument document;
}

/// 词条 HTML → [ArticleDocument]。
final class ArticleHtmlParser {
  const ArticleHtmlParser();

  /// 站点头部/编辑工具，解析前必须剥离。
  static const Set<String> chromeSelectors = chromeClasses;

  /// 解析完整页面（含站点外壳）。
  ArticleDocument parsePage(String html,
      {required Uri url, DateTime? fetchedAt}) {
    final document = html_parser.parse(html);
    final content = document.querySelector('#page-content');
    if (content == null) {
      throw const ParseFailureError(message: '页面缺少 #page-content');
    }
    final meta = _extractMeta(document, content);
    final discussion = _extractDiscussion(document, url);
    return _build(content,
        url: url,
        meta: meta,
        fetchedAt: fetchedAt,
        pageId: extractPageId(html),
        discussionUrl: discussion?.$1,
        discussionCount: discussion?.$2);
  }

  /// 解析任意 HTML 片段为块（论坛帖子正文复用同一套映射与安全规则）。
  List<ContentBlock> parseContentBlocks(String html, {Uri? baseUrl}) {
    final body = html_parser.parse(html).body;
    if (body == null) return const <ContentBlock>[];
    return _DocumentBuilder(baseUrl: baseUrl).parseBlocks(body);
  }

  /// `#discuss-button` 只存在于站点外壳，不在 `#page-content` 内。
  (String, int?)? _extractDiscussion(Document document, Uri baseUrl) {
    final button = document.querySelector('#discuss-button');
    final href = button?.attributes['href'];
    if (href == null || href.isEmpty) return null;
    final uri = Uri.tryParse(href);
    if (uri == null || CommunityUrls.parseThreadPath(uri.path) == null) {
      return null;
    }
    final resolved = uri.hasScheme ? uri : baseUrl.resolveUri(uri);
    if (resolved.scheme != 'https' ||
        (resolved.host != CommunityUrls.siteHost &&
            resolved.host != 'www.${CommunityUrls.siteHost}')) {
      return null;
    }
    final text = textOf(button!);
    final countMatch = RegExp(r'\((\d+)\)').firstMatch(text);
    return (resolved.toString(), int.tryParse(countMatch?.group(1) ?? ''));
  }

  /// 从页面 HTML 中**静态**读取 Wikidot 的 `pageId`（只做文本匹配，不执行脚本）。
  static int? extractPageId(String html) {
    final match =
        RegExp(r'''pageId["']?\s*[:=]\s*["']?(\d+)''').firstMatch(html);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  /// 解析正文片段（`research/fixtures/articles/*.content.html`）。
  ///
  /// 夹具已剥离站点外壳，标题/标签/版本需由 manifest 提供。
  ArticleDocument parseFragment(
    String html, {
    required Uri url,
    required PageMeta meta,
    DateTime? fetchedAt,
  }) {
    final fragment = html_parser.parseFragment(html);
    Element? content = fragment.querySelector('#page-content');
    content ??= fragment.nodes.whereType<Element>().where((Element element) {
      return element.id == 'page-content';
    }).firstOrNull;
    if (content == null) {
      // 夹具可能是 #page-content 的 innerHTML 或外层 div。
      final body = fragment.nodes.whereType<Element>().firstOrNull;
      if (body == null) {
        throw const ParseFailureError(message: '正文片段为空');
      }
      content = body;
    }
    return _build(content,
        url: url, meta: meta, fetchedAt: fetchedAt, pageId: meta.pageId);
  }

  PageMeta _extractMeta(Document document, Element content) {
    final titleElement = document.querySelector('#page-title');
    final infoElement = document.querySelector('#page-info');
    final tags = document
        .querySelectorAll('.page-tags a')
        .map((Element element) => textOf(element))
        .where((String tag) => tag.isNotEmpty)
        .toList(growable: false);

    int? revision;
    DateTime? lastEditedAt;
    if (infoElement != null) {
      final infoText = textOf(infoElement, separator: ' ');
      final revisionMatch = RegExp(r'页面版本[:：]\s*(\d+)').firstMatch(infoText);
      if (revisionMatch != null) {
        revision = int.tryParse(revisionMatch.group(1)!);
      }
      final editedMatch =
          RegExp(r'最后编辑于[:：]\s*([0-9]{1,2} \w{3} \d{4} \d{2}:\d{2})')
              .firstMatch(infoText);
      if (editedMatch != null) {
        lastEditedAt = parseWikidotTime(editedMatch.group(1)!);
      }
    }

    DateTime? createdAt;
    String? createdBy;
    UserReference? createdByRef;
    String? lastEditor;
    UserReference? lastEditedByRef;
    var rewritten = false;
    final topInfo = firstByClass(content, 'top-info');
    if (topInfo != null) {
      final topText = textOf(topInfo, separator: ' ');
      final createdMatch =
          RegExp(r'页面于\s*([0-9]{1,2} \w{3} \d{4} \d{2}:\d{2})\s*由\s*(\S+)\s*创建')
              .firstMatch(topText);
      if (createdMatch != null) {
        createdAt = parseWikidotTime(createdMatch.group(1)!);
        createdBy = createdMatch.group(2);
      }
      final editedMatch = RegExp(
              r'最近于\s*([0-9]{1,2} \w{3} \d{4} \d{2}:\d{2})\s*前?由\s*(\S+)\s*编辑')
          .firstMatch(topText);
      if (editedMatch != null) {
        lastEditor = editedMatch.group(2);
      }
      rewritten = topText.contains('重写');

      // `.printuser` 带头像与完整用户名；用它修正 `\S+` 在含空格用户名上的截断。
      for (final span in allByClass(topInfo, 'printuser')) {
        final ref = userReferenceFromElement(
          span,
          source: 'article_top_info',
        );
        if (ref == null) continue;
        final paragraph = _paragraphTextOf(span);
        if (lastEditedByRef == null && paragraph.contains('编辑')) {
          lastEditedByRef = ref;
        } else if (createdByRef == null && paragraph.contains('创建')) {
          createdByRef = ref;
        } else {
          createdByRef ??= ref;
          lastEditedByRef ??= ref;
        }
      }
      if (createdByRef != null) createdBy = createdByRef.name;
      if (lastEditedByRef != null) lastEditor = lastEditedByRef.name;
    }

    return PageMeta(
      title: titleElement == null ? null : textOf(titleElement, separator: ' '),
      tags: tags,
      revision: revision,
      createdAt: createdAt,
      createdBy: createdBy,
      createdByRef: createdByRef,
      lastEditedAt: lastEditedAt,
      lastEditedBy: lastEditor,
      lastEditedByRef: lastEditedByRef,
      rewritten: rewritten,
    );
  }

  /// 找到 `.printuser` 所在的 `<p>` 文本，用于区分「创建」与「编辑」两个署名。
  static String _paragraphTextOf(Element span) {
    Element? current = span;
    while (current != null && current.localName != 'p') {
      current = current.parent;
    }
    return current == null ? '' : textOf(current, separator: ' ');
  }

  ArticleDocument _build(
    Element root, {
    required Uri url,
    required PageMeta meta,
    DateTime? fetchedAt,
    int? pageId,
    String? discussionUrl,
    int? discussionCount,
  }) {
    final observer = _DocumentBuilder(baseUrl: url);
    // 剥离站点注入节点后再解析正文（顺序与 Python 一致）。
    for (final element in descendants(root).toList(growable: false)) {
      if (hasAnyClass(element, chromeClasses)) {
        element.remove();
      }
    }

    final blocks = observer.parseBlocks(root);
    final warnings = <String>[];
    final blockCounts = <String, int>{};
    void count(List<ContentBlock> items) {
      for (final block in items) {
        blockCounts[block.type] = (blockCounts[block.type] ?? 0) + 1;
        count(block.children);
      }
    }

    count(blocks);

    final plainText = _flattenPlain(blocks);
    final diagnostics = ParseDiagnostics(
      warnings: warnings,
      blockCounts: blockCounts,
    );
    final document = ArticleDocument(
      pageId: pageId,
      slug: url.path,
      url: url.toString(),
      title: meta.title,
      tags: meta.tags,
      revision: meta.revision,
      blocks: blocks,
      attachments: const <AttachmentReference>[],
      metadata: ArticleMetadata(
        createdAt: meta.createdAt,
        createdBy: meta.createdBy,
        createdByRef: meta.createdByRef,
        lastEditedAt: meta.lastEditedAt,
        lastEditedBy: meta.lastEditedBy,
        lastEditedByRef: meta.lastEditedByRef,
        rewritten: meta.rewritten,
        provenance: const <String, String>{
          'createdAt': 'top_info',
          'lastEditedAt': 'top_info',
          'revision': 'page_info',
          'createdByRef': 'top_info',
          'lastEditedByRef': 'top_info',
        },
        discussionUrl: discussionUrl,
        discussionCount: discussionCount,
      ),
      fetchedAt: fetchedAt ?? DateTime.now().toUtc(),
      contentHash: sha256.convert(utf8.encode(plainText)).toString(),
      plainText: plainText,
      diagnostics: diagnostics,
      source: ArticleSource(fetchedFrom: url.toString()),
    );
    return document;
  }

  static String _flattenPlain(List<ContentBlock> blocks) {
    final buffer = StringBuffer();
    void walk(List<ContentBlock> items) {
      for (final block in items) {
        if (block is ParagraphBlock) {
          _appendInlines(buffer, block.inlines);
        } else if (block is HeadingBlock) {
          _appendInlines(buffer, block.inlines);
        } else if (block is ListBlock) {
          for (final item in block.items) {
            _appendInlines(buffer, item.inlines);
            walk(item.children);
          }
        } else if (block is TableBlock) {
          for (final row in block.rows) {
            for (final cell in row) {
              _appendInlines(buffer, cell);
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
          _appendInlines(buffer, block.caption);
        } else if (block is GalleryBlock) {
          for (final image in block.images) {
            buffer.write(image.alt);
          }
        } else if (block is FoundRecordBlock) {
          for (final row in block.rows) {
            for (final value in row.values) {
              buffer.write(value);
            }
          }
        } else if (block is FootnotesBlock) {
          buffer.write(block.title);
          for (final item in block.items) {
            _appendInlines(buffer, item.inlines);
          }
        } else if (block is CodeBlock) {
          buffer.write(block.text);
        } else if (block is EmbedBlock) {
          buffer.write(block.title);
        } else if (block is UnsupportedBlock) {
          buffer.write(block.text);
        }
      }
    }

    walk(blocks);
    return buffer.toString().replaceAll(RegExp(r'\s+'), '');
  }

  static void _appendInlines(StringBuffer buffer, List<InlineContent> inlines) {
    for (final inline in inlines) {
      switch (inline) {
        case TextInline(:final text):
          buffer.write(text);
        case LinkInline(:final text):
          buffer.write(text);
        case UserInline(:final name):
          buffer.write(name);
        case FootnoteRefInline(:final index):
          buffer.write('[$index]');
        case ImageInline(:final alt):
          buffer.write(alt);
      }
    }
  }
}

/// 解析 Wikidot 时间字符串（`02 Dec 2026 23:11`），按 UTC 解释。
DateTime? parseWikidotTime(String raw) {
  final match = RegExp(r'^(\d{1,2}) (\w{3}) (\d{4}) (\d{2}):(\d{2})$')
      .firstMatch(raw.trim());
  if (match == null) return null;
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
  final month = months[match.group(2)];
  if (month == null) return null;
  return DateTime.utc(
    int.parse(match.group(3)!),
    month,
    int.parse(match.group(1)!),
    int.parse(match.group(4)!),
    int.parse(match.group(5)!),
  );
}

/// 单次解析的状态容器（与 Python 模块级函数一一对应）。
final class _DocumentBuilder {
  _DocumentBuilder({required this.baseUrl});

  /// 词条地址；用于把相对路径与协议相对地址补全为绝对 URL。
  final Uri? baseUrl;

  static const Set<String> _blockTags = <String>{
    'p',
    'ul',
    'ol',
    'table',
    'blockquote',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'hr',
    'div',
    'iframe',
    'pre',
  };

  static const Set<String> _inlineTags = <String>{
    'a',
    'img',
    'br',
    'span',
    'strong',
    'b',
    'em',
    'i',
    'code',
    'tt',
    'sup',
    'sub',
    'big',
    'small',
  };

  static const List<MapEntry<String, String>> _boxClasses =
      <MapEntry<String, String>>[
    MapEntry<String, String>('方框块', 'box'),
    MapEntry<String, String>('lightblock', 'box'),
    MapEntry<String, String>('darkblock', 'box-dark'),
    MapEntry<String, String>('样式块', 'quote'),
    MapEntry<String, String>('styled-quote', 'quote'),
    MapEntry<String, String>('dark-styled-quote', 'quote-dark'),
    MapEntry<String, String>('歌词', 'lyrics'),
    MapEntry<String, String>('wiki-note', 'note'),
    MapEntry<String, String>('error-inline', 'error'),
  ];

  bool isBlockTag(Element element) => _blockTags.contains(element.localName);

  // ---------------------------------------------------------------- inline

  List<InlineContent> parseInlines(Element element,
          {Set<Node> skip = const <Node>{}}) =>
      parseInlinesFromNodes(element.nodes, skip: skip);

  List<InlineContent> parseInlinesFromNodes(Iterable<Node> nodes,
      {Set<Node> skip = const <Node>{}}) {
    final out = <InlineContent>[];

    void push(InlineContent node) {
      if (node is TextInline && node.text.isEmpty) return;
      out.add(node);
    }

    void walk(Iterable<Node> nodes, List<String> marks) {
      for (final child in nodes) {
        if (skip.contains(child)) continue;
        if (child is Text) {
          final text = collapseWhitespace(child.data);
          final previousIsText = out.isNotEmpty && out.last is TextInline;
          if (text.trim().isNotEmpty || (text.isNotEmpty && previousIsText)) {
            push(TextInline(text: text, marks: marks));
          }
          continue;
        }
        if (child is! Element) continue;
        final name = child.localName ?? '';
        if (name == 'script' || name == 'style' || name == 'noscript') continue;

        if (name == 'strong' || name == 'b') {
          walk(child.nodes, <String>[...marks, 'bold']);
        } else if (name == 'em' || name == 'i') {
          walk(child.nodes, <String>[...marks, 'italic']);
        } else if (name == 'code' || name == 'tt') {
          walk(child.nodes, <String>[...marks, 'code']);
        } else if (name == 'sup') {
          final ref = firstDescendant(child, (Element element) {
            final id = element.attributes['id'] ?? '';
            return element.localName == 'a' && id.startsWith('footnoteref-');
          });
          if (ref != null) {
            final match =
                RegExp(r'(\d+)$').firstMatch(ref.attributes['id'] ?? '');
            push(FootnoteRefInline(
                index: int.tryParse(match?.group(1) ?? '') ?? 0));
          } else {
            walk(child.nodes, <String>[...marks, 'sup']);
          }
        } else if (name == 'sub') {
          walk(child.nodes, <String>[...marks, 'sub']);
        } else if (name == 'br') {
          push(TextInline(text: '\n', marks: marks));
        } else if (name == 'a') {
          final href = child.attributes['href'] ?? '';
          final text = textOf(child, separator: ' ');
          if (child.classes.contains('footnoteref')) {
            final match =
                RegExp(r'(\d+)$').firstMatch(child.attributes['id'] ?? '');
            final parsed = int.tryParse(match?.group(1) ?? '');
            if (parsed != null) {
              push(FootnoteRefInline(index: parsed));
            } else if (text.isNotEmpty) {
              push(TextInline(text: text, marks: marks));
            }
          } else if (href.startsWith('javascript')) {
            walk(child.nodes, marks);
          } else {
            push(LinkInline(
              href: href,
              text: text,
              internal: href.startsWith('/') ||
                  href.contains('lostmedia.wikidot.com'),
              marks: marks,
            ));
          }
        } else if (name == 'img') {
          push(ImageInline(
              src: MediaPolicy.resolve(
                    child.attributes['src'] ?? '',
                    base: baseUrl,
                  )?.toString() ??
                  '',
              alt: child.attributes['alt'] ?? ''));
        } else if (name == 'span' && child.classes.contains('printuser')) {
          final ref = userReferenceFromElement(
            child,
            source: 'article_printuser',
            baseUrl: baseUrl,
          );
          if (ref != null) {
            push(UserInline(
              name: ref.name,
              profileUrl: ref.profileUrl,
              avatarUrl: ref.avatarUrl,
              userId: ref.userId,
            ));
          } else {
            walk(child.nodes, marks);
          }
        } else if (name == 'span') {
          final style = child.attributes['style'] ?? '';
          final extra = <String>[];
          final color = RegExp(r'color:\s*([^;]+)').firstMatch(style);
          if (color != null) extra.add('color:${color.group(1)!.trim()}');
          final size = RegExp(r'font-size:\s*([^;]+)').firstMatch(style);
          if (size != null) extra.add('size:${size.group(1)!.trim()}');
          walk(child.nodes, <String>[...marks, ...extra]);
        } else if (name == 'div') {
          walk(child.nodes, marks);
        } else if (name == 'table') {
          push(TextInline(text: textOf(child, separator: ' '), marks: marks));
        } else {
          walk(child.nodes, marks);
        }
      }
    }

    walk(nodes, <String>[]);

    // 合并相邻同类文本节点
    final merged = <InlineContent>[];
    for (final node in out) {
      if (node is TextInline &&
          merged.isNotEmpty &&
          merged.last is TextInline &&
          _listEquals((merged.last as TextInline).marks, node.marks)) {
        final previous = merged.removeLast() as TextInline;
        merged.add(
            TextInline(text: previous.text + node.text, marks: previous.marks));
      } else {
        merged.add(node);
      }
    }
    return merged
        .where((InlineContent node) =>
            !(node is TextInline && node.text.trim().isEmpty))
        .toList(growable: false);
  }

  /// 行内内容的纯文本（与 Python `inline_text` 一致）。
  String inlineText(List<InlineContent> nodes) {
    final buffer = StringBuffer();
    for (final node in nodes) {
      switch (node) {
        case TextInline(:final text):
          buffer.write(text);
        case LinkInline(:final text):
          buffer.write(text);
        case UserInline(:final name):
          buffer.write(name);
        case FootnoteRefInline(:final index):
          buffer.write('[$index]');
        case ImageInline(:final alt):
          buffer.write(alt);
      }
    }
    return buffer.toString();
  }

  // ---------------------------------------------------------------- blocks

  TableBlock parseTable(Element element) {
    final rows = <List<List<InlineContent>>>[];
    var headerRows = 0;
    for (final row in element.querySelectorAll('tr')) {
      final cells = <List<InlineContent>>[];
      var isHeader = true;
      for (final cell in childElements(row)) {
        if (cell.localName != 'th' && cell.localName != 'td') continue;
        cells.add(parseInlines(cell));
        if (cell.localName != 'th') isHeader = false;
      }
      if (cells.isNotEmpty) {
        rows.add(cells);
        if (isHeader) headerRows += 1;
      }
    }
    return TableBlock(rows: rows, headerRows: headerRows);
  }

  ImageBlock parseImageBlock(Element element) {
    final classes = element.classes;
    final floatSide = classes.contains('block-right')
        ? 'right'
        : (classes.contains('block-center') ? 'center' : null);

    final inner = firstByClass(element, 'image-block-warn') ??
        firstByClass(element, 'image-block-long') ??
        element;
    ImageGate? gate;
    if (!identical(inner, element)) {
      final textElement = firstDescendant(inner, (Element candidate) {
        return candidate.classes.contains('image-block-warn-text') ||
            candidate.classes.contains('image-block-long-text');
      });
      final mainElement = firstDescendant(inner, (Element candidate) {
        return candidate.classes.contains('image-block-warn-text-main') ||
            candidate.classes.contains('image-block-long-text-main');
      });
      final folded = firstDescendant(inner, (Element candidate) {
        return candidate.classes.contains('collapsible-block-link') &&
            _hasAncestorWithin(candidate, inner, 'collapsible-block-folded');
      });
      final reveal = folded == null ? null : textOf(folded);
      final head =
          textElement == null ? '' : textOf(textElement, separator: ' ');
      final body =
          mainElement == null ? '' : textOf(mainElement, separator: ' ');
      // 长图由 DOM 结构判定：`scp-image-block-long` / `image-block-long`。
      // 内容警告的细分类型才参考站点自己写的提示文字。
      final isLong = element.classes.contains('scp-image-block-long') ||
          element.classes.contains('image-block-long') ||
          inner.classes.contains('image-block-long');
      final String kind;
      if (isLong) {
        kind = 'long';
      } else if (head.contains('成人')) {
        kind = 'adult';
      } else if (head.contains('血腥')) {
        kind = 'gore';
      } else if (head.contains('惊吓')) {
        kind = 'scary';
      } else {
        kind = 'warning';
      }
      gate = ImageGate(
          kind: kind, title: head, message: body, revealLabel: reveal);
    }

    final image = firstDescendant(
            inner, (Element candidate) => candidate.localName == 'img') ??
        firstDescendant(
            element, (Element candidate) => candidate.localName == 'img');
    final anchor = firstDescendant(inner, (Element candidate) {
          return candidate.localName == 'a' &&
              candidate.attributes.containsKey('href');
        }) ??
        firstDescendant(element, (Element candidate) {
          return candidate.localName == 'a' &&
              candidate.attributes.containsKey('href');
        });
    final caption = firstByClass(element, 'scp-image-caption');
    final rawFullSrc = anchor?.attributes['href'];
    // 安全边界：不保留 javascript: 等可执行链接，即使上游这样写。
    final fullSrc = rawFullSrc == null ||
            rawFullSrc.trim().toLowerCase().startsWith('javascript:')
        ? null
        : MediaPolicy.resolve(rawFullSrc, base: baseUrl)?.toString();
    return ImageBlock(
      src: MediaPolicy.resolve(
            image?.attributes['src'] ?? '',
            base: baseUrl,
          )?.toString() ??
          '',
      fullSrc: fullSrc,
      alt: image?.attributes['alt'] ?? '',
      caption:
          caption == null ? const <InlineContent>[] : parseInlines(caption),
      float: floatSide,
      gate: gate,
    );
  }

  GalleryBlock parseGallery(Element element) {
    final images = <GalleryImage>[];
    String? label;
    final link = firstDescendant(element, (Element candidate) {
      return candidate.localName == 'a' &&
          _hasAncestorWithin(candidate, element, 'foldable-list-container');
    });
    if (link != null) label = textOf(link);
    for (final item in allByClass(element, 'gallery-item')) {
      final anchor = firstDescendant(item, (Element candidate) {
        return candidate.localName == 'a' &&
            candidate.attributes.containsKey('href');
      });
      final image = firstDescendant(
          item, (Element candidate) => candidate.localName == 'img');
      final rawSrc =
          image?.attributes['src'] ?? (anchor?.attributes['href'] ?? '');
      images.add(GalleryImage(
        src: MediaPolicy.resolve(rawSrc, base: baseUrl)?.toString() ?? '',
        fullSrc: MediaPolicy.resolve(
          anchor?.attributes['href'] ?? '',
          base: baseUrl,
        )?.toString(),
        alt: image?.attributes['alt'] ?? '',
      ));
    }
    return GalleryBlock(images: images, collapseLabel: label);
  }

  CollapsibleBlock parseCollapsible(Element element) {
    final folded = firstDescendant(element, (Element candidate) {
      return candidate.classes.contains('collapsible-block-link') &&
          _hasAncestorWithin(candidate, element, 'collapsible-block-folded');
    });
    final content = firstByClass(element, 'collapsible-block-content');
    return CollapsibleBlock(
      label: folded == null ? '' : textOf(folded),
      blocks: content == null ? const <ContentBlock>[] : parseBlocks(content),
    );
  }

  TabViewBlock parseTabView(Element element) {
    final navItems = <Element>[];
    for (final nav in allByClass(element, 'yui-nav')) {
      for (final item in nav.children) {
        if (item.localName == 'li') navItems.add(item);
      }
    }
    final bodies = <Element>[];
    var contentIndex = 0;
    for (final content in allByClass(element, 'yui-content')) {
      for (final child in content.children) {
        if (child.localName == 'div') bodies.add(child);
      }
      contentIndex += 1;
    }
    if (contentIndex == 0) {
      // 没有.yui-content 时退化为空 TabView，避免静默丢弃。
      return TabViewBlock(tabs: const <TabItem>[]);
    }
    final tabs = <TabItem>[];
    for (var i = 0; i < bodies.length; i++) {
      final label =
          i < navItems.length ? textOf(navItems[i], separator: ' ') : '';
      tabs.add(TabItem(label: label, blocks: parseBlocks(bodies[i])));
    }
    return TabViewBlock(tabs: tabs);
  }

  EmbedBlock parseEmbed(Element element) {
    String src;
    String title;
    if (element.localName == 'iframe') {
      src = element.attributes['src'] ?? '';
      title = element.attributes['title'] ?? '';
    } else {
      final iframe = firstDescendant(
          element, (Element candidate) => candidate.localName == 'iframe');
      src = iframe?.attributes['src'] ?? '';
      final titleElement = firstDescendant(element, (Element candidate) {
        return (candidate.localName == 'p' || candidate.localName == 'div') &&
            (candidate.classes.contains('title') ||
                candidate.classes.contains('caption'));
      });
      title = titleElement == null ? '' : textOf(titleElement, separator: ' ');
      if (title.isEmpty) {
        final sibling = followingParagraph(element);
        title = sibling == null ? '' : textOf(sibling, separator: ' ');
      }
    }

    final resolved = EmbedPolicy.resolveEmbed(src, base: baseUrl);
    if (resolved.provider == 'bilibili') {
      final embedUri = resolved.embedUrl;
      final query = embedUri?.queryParameters ?? const <String, String>{};
      return EmbedBlock(
        provider: 'bilibili',
        src: src,
        title: title,
        bvid: resolved.videoId?.startsWith('BV') == true
            ? resolved.videoId
            : null,
        page: resolved.page?.toString(),
        start: int.tryParse(query['t'] ?? '0') ?? 0,
        mediaType: 'video',
        embedUrl: embedUri?.toString(),
        canonicalUrl: resolved.canonicalUrl?.toString(),
        videoId: resolved.videoId,
        aspectRatio: 16 / 9,
        availability: resolved.availability,
      );
    }
    if (src.contains('lostmedia.cn/component/audio')) {
      final component = Uri.tryParse(
        src.startsWith('//') ? 'https:$src' : src,
      );
      final query = component?.queryParameters ?? const <String, String>{};
      // 音频组件的 url 相对其自身域名，而不是词条所在站点。
      final origin = component == null
          ? null
          : Uri(scheme: component.scheme, host: component.host);
      final audioUrl = EmbedPolicy.resolve(query['url'] ?? '', base: origin);
      return EmbedBlock(
        provider: 'audio',
        url: audioUrl?.toString() ?? '',
        title: title,
        src: src,
        mediaType: 'audio',
        canonicalUrl: audioUrl?.toString(),
        availability: audioUrl == null ? 'unsupported' : 'linkOnly',
      );
    }
    return EmbedBlock(
      provider: 'unknown',
      src: src,
      title: title,
      canonicalUrl: resolved.canonicalUrl?.toString(),
      availability: 'unsupported',
    );
  }

  FoundRecordBlock parseFoundRecord(Element element) {
    final table = firstDescendant(
        element, (Element candidate) => candidate.localName == 'table');
    var headers = <String>[];
    final rows = <Map<String, String>>[];
    if (table != null) {
      for (final row in table.querySelectorAll('tr')) {
        final values = childElements(row)
            .where((Element cell) =>
                cell.localName == 'th' || cell.localName == 'td')
            .map((Element cell) => textOf(cell, separator: ' '))
            .toList(growable: false);
        if (values.isEmpty) continue;
        if (row.classes.contains('head')) {
          headers = values;
        } else {
          final keys = headers.isEmpty
              ? List<String>.generate(values.length, (int index) => 'col$index')
              : headers;
          final map = <String, String>{};
          for (var i = 0; i < values.length && i < keys.length; i++) {
            map[keys[i]] = values[i];
          }
          rows.add(map);
        }
      }
    }
    return FoundRecordBlock(headers: headers, rows: rows);
  }

  FootnotesBlock parseFootnotes(Element element) {
    final title = firstByClass(element, 'title');
    final items = <FootnoteItem>[];
    for (final footer in allByClass(element, 'footnote-footer')) {
      final match =
          RegExp(r'footnote-(\d+)$').firstMatch(footer.attributes['id'] ?? '');
      items.add(FootnoteItem(
        index: int.tryParse(match?.group(1) ?? '') ?? (items.length + 1),
        inlines: parseInlines(footer),
      ));
    }
    return FootnotesBlock(
        title: title == null ? '脚注' : textOf(title), items: items);
  }

  ListBlock parseList(Element element) {
    final ordered = element.localName == 'ol';
    final items = <ListItem>[];
    for (final li in childElements(element)) {
      if (li.localName != 'li') continue;
      final sub = li.children.where((Element child) {
        return child.localName == 'ul' || child.localName == 'ol';
      }).firstOrNull;
      final nested = <ContentBlock>[];
      if (sub != null) nested.add(parseList(sub));
      items.add(ListItem(
        inlines:
            parseInlines(li, skip: sub == null ? const <Node>{} : <Node>{sub}),
        children: nested,
      ));
    }
    return ListBlock(ordered: ordered, items: items);
  }

  List<ContentBlock> parseBlock(Element element) {
    final name = element.localName ?? '';
    final classes = element.classes;

    if (name == 'script' || name == 'style' || name == 'noscript') {
      return const <ContentBlock>[];
    }
    if (RegExp(r'^h[1-6]$').hasMatch(name)) {
      return <ContentBlock>[
        HeadingBlock(
            level: int.parse(name.substring(1)),
            inlines: parseInlines(element)),
      ];
    }
    if (name == 'p') {
      final inlines = parseInlines(element);
      return inlineText(inlines).trim().isEmpty
          ? const <ContentBlock>[]
          : <ContentBlock>[ParagraphBlock(inlines: inlines)];
    }
    if (name == 'ul' || name == 'ol') {
      return <ContentBlock>[parseList(element)];
    }
    if (name == 'table') {
      return <ContentBlock>[parseTable(element)];
    }
    if (name == 'blockquote') {
      return <ContentBlock>[
        QuoteBlock(variant: 'blockquote', blocks: parseBlocks(element))
      ];
    }
    if (name == 'hr') {
      return const <ContentBlock>[DividerBlock()];
    }
    if (name == 'pre') {
      return <ContentBlock>[
        CodeBlock(text: textOf(element, separator: '\n', strip: false))
      ];
    }
    if (name == 'iframe' ||
        (name == 'div' && classes.contains('iframe-container'))) {
      return <ContentBlock>[parseEmbed(element)];
    }

    if (name == 'div') {
      if (hasAnyClass(element, chromeClasses)) return const <ContentBlock>[];
      if (classes.contains('code')) {
        final code = firstDescendant(
                element, (Element candidate) => candidate.localName == 'pre') ??
            element;
        return <ContentBlock>[
          CodeBlock(text: textOf(code, separator: '\n', strip: false))
        ];
      }
      if (classes.contains('scp-image-block')) {
        return <ContentBlock>[parseImageBlock(element)];
      }
      if (classes.contains('gallery-grid-box') ||
          classes.contains('gallery-box')) {
        return <ContentBlock>[parseGallery(element)];
      }
      if (classes.contains('collapsible-block')) {
        return <ContentBlock>[parseCollapsible(element)];
      }
      if (classes.contains('yui-navset')) {
        return <ContentBlock>[parseTabView(element)];
      }
      if (classes.contains('forum-group')) {
        return <ContentBlock>[parseFoundRecord(element)];
      }
      if (classes.contains('footnotes-footer')) {
        return <ContentBlock>[parseFootnotes(element)];
      }
      for (final entry in _boxClasses) {
        if (classes.contains(entry.key)) {
          return <ContentBlock>[
            QuoteBlock(variant: entry.value, blocks: parseBlocks(element))
          ];
        }
      }
      // 普通容器：内部有块级元素则递归，否则当段落。
      if (hasDescendantMatching(element, isBlockTag)) {
        return parseBlocks(element);
      }
      final inlines = parseInlines(element);
      return inlineText(inlines).trim().isEmpty
          ? const <ContentBlock>[]
          : <ContentBlock>[ParagraphBlock(inlines: inlines)];
    }

    // 未知块级元素：不静默丢弃，记录并保留文本。
    final text = textOf(element, separator: ' ');
    // 诊断摘要不保留任何脚本/样式内容，避免把可执行片段写入缓存或日志。
    final html = element.outerHtml
        .replaceAll(
            RegExp(r'<script[\s\S]*?</script>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<style[\s\S]*?</style>', caseSensitive: false), '')
        .replaceAll(
            RegExp(r'<noscript[\s\S]*?</noscript>', caseSensitive: false), '');
    return <ContentBlock>[
      UnsupportedBlock(
        element: name,
        classes: classes.toList(growable: false),
        text: text.length > 2000 ? text.substring(0, 2000) : text,
        htmlExcerpt: html.length > 800 ? html.substring(0, 800) : html,
      ),
    ];
  }

  List<ContentBlock> parseBlocks(Element? container) {
    if (container == null) return const <ContentBlock>[];
    final out = <ContentBlock>[];
    var buffer = <Node>[];

    void flush() {
      if (buffer.isEmpty) return;
      final inlines = parseInlinesFromNodes(buffer);
      buffer = <Node>[];
      final hasImage = inlines.any((InlineContent node) => node is ImageInline);
      if (inlineText(inlines).trim().isNotEmpty || hasImage) {
        out.add(ParagraphBlock(inlines: inlines));
      }
    }

    for (final child in container.nodes) {
      if (child is Text) {
        // 文本节点与行内元素一起缓冲，避免把「文字 + 链接 + 文字」拆成多个段落。
        // 纯空白文本直接忽略（与块之间的排版空白语义一致）。
        if (child.data.trim().isNotEmpty) {
          buffer.add(child);
        }
        continue;
      }
      if (child is! Element) continue;
      final name = child.localName ?? '';
      if (_inlineTags.contains(name)) {
        buffer.add(child);
        continue;
      }
      flush();
      out.addAll(parseBlock(child));
    }
    flush();
    return out;
  }
}

bool _listEquals(List<String> a, List<String> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// 是否存在带指定 class 的祖先元素（限定在 [root] 子树内）。
bool _hasAncestorWithin(Element element, Element root, String className) {
  Element? current = element.parent;
  while (current != null && !identical(current, root)) {
    if (current.classes.contains(className)) return true;
    current = current.parent;
  }
  return false;
}
