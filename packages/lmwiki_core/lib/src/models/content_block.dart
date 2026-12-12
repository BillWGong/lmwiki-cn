/// 内容块模型。
///
/// `ArticleDocument.blocks` 的元素全部是 [ContentBlock] 的具体子类，
/// 不允许退化为 HTML 字符串或无类型 Map（Phase 2 要求）。
library;

import 'inline_content.dart';
import 'json_support.dart';

/// 内容块基类。
sealed class ContentBlock {
  const ContentBlock();

  /// JSON 判别值，与 `research/reports/parsed/*.json` 对齐（camelCase）。
  String get type;

  JsonMap toJson();

  /// 嵌套子块，用于遍历（目录、指标、搜索）。
  List<ContentBlock> get children => const <ContentBlock>[];

  /// 未知类型降级为 [UnsupportedBlock]，不静默丢弃。
  static ContentBlock fromJson(JsonMap json) {
    final type = requireString(json, 'type');
    switch (type) {
      case 'heading':
        return HeadingBlock(
          level: requireInt(json, 'level'),
          inlines: _inlines(json, 'inlines'),
        );
      case 'paragraph':
        return ParagraphBlock(inlines: _inlines(json, 'inlines'));
      case 'list':
        return ListBlock(
          ordered: readBoolOrFalse(json, 'ordered'),
          items: readObjectList(json, 'items')
              .map(ListItem.fromJson)
              .toList(growable: false),
        );
      case 'table':
        return TableBlock(
          rows: _tableRows(json['rows']),
          headerRows:
              readInt(json, 'headerRows') ?? readInt(json, 'header_rows') ?? 0,
        );
      case 'quote':
        return QuoteBlock(
          variant: readString(json, 'variant') ?? 'blockquote',
          blocks: _blocks(json, 'blocks'),
        );
      case 'code':
        return CodeBlock(
          text: readString(json, 'text') ?? '',
          language: readString(json, 'language'),
        );
      case 'image':
        final gate = json['gate'];
        return ImageBlock(
          src: readString(json, 'src') ?? '',
          fullSrc: readString(json, 'fullSrc') ?? readString(json, 'full_src'),
          alt: readString(json, 'alt') ?? '',
          caption: _inlines(json, 'caption'),
          float: readString(json, 'float'),
          gate: gate is Map
              ? ImageGate.fromJson(gate.cast<String, Object?>())
              : null,
        );
      case 'gallery':
        return GalleryBlock(
          images: readObjectList(json, 'images')
              .map(GalleryImage.fromJson)
              .toList(growable: false),
          collapseLabel: readString(json, 'collapseLabel') ??
              readString(json, 'collapse_label'),
        );
      case 'collapsible':
        return CollapsibleBlock(
          label: readString(json, 'label') ?? '',
          blocks: _blocks(json, 'blocks'),
        );
      case 'tabview':
        return TabViewBlock(
          tabs: readObjectList(json, 'tabs')
              .map(TabItem.fromJson)
              .toList(growable: false),
        );
      case 'embed':
        return EmbedBlock(
          provider: readString(json, 'provider') ?? 'unknown',
          src: readString(json, 'src') ?? '',
          title: readString(json, 'title') ?? '',
          bvid: readString(json, 'bvid'),
          page: readString(json, 'page'),
          start: readInt(json, 'start'),
          url: readString(json, 'url'),
          mediaType: readString(json, 'mediaType'),
          embedUrl: readString(json, 'embedUrl'),
          canonicalUrl: readString(json, 'canonicalUrl'),
          videoId: readString(json, 'videoId'),
          caption: readString(json, 'caption'),
          aspectRatio: readDouble(json, 'aspectRatio'),
          availability: readString(json, 'availability') ?? 'unsupported',
        );
      case 'foundRecord':
      case 'found_record':
        return FoundRecordBlock(
          headers: readStringList(json, 'headers'),
          rows: readObjectList(json, 'rows')
              .map((JsonMap row) => <String, String>{
                    for (final entry in row.entries)
                      entry.key: entry.value == null ? '' : '${entry.value}',
                  })
              .toList(growable: false),
        );
      case 'footnotes':
        return FootnotesBlock(
          title: readString(json, 'title') ?? '脚注',
          items: readObjectList(json, 'items')
              .map(FootnoteItem.fromJson)
              .toList(growable: false),
        );
      case 'divider':
        return const DividerBlock();
      case 'unsupported':
        return UnsupportedBlock(
          element: readString(json, 'element') ?? 'unknown',
          classes: readStringList(json, 'classes'),
          text: readString(json, 'text') ?? '',
          htmlExcerpt: readString(json, 'htmlExcerpt') ??
              readString(json, 'html_excerpt') ??
              '',
        );
      default:
        // 未来版本新增的块：保留原始 JSON 供诊断，显式降级。
        return UnsupportedBlock(
          element: type,
          classes: const <String>[],
          text: json['text'] is String ? json['text']! as String : '',
          htmlExcerpt: '',
        );
    }
  }

  static List<InlineContent> _inlines(JsonMap json, String key) {
    final value = json[key];
    if (value == null) return const <InlineContent>[];
    if (value is List) return _inlinesFromList(value.map(_asMap).toList());
    throw JsonFormatException(key, '期望 List，实际 ${value.runtimeType}');
  }

  static List<InlineContent> _inlinesFromValue(Object? value) {
    if (value is List) return _inlinesFromList(value.map(_asMap).toList());
    throw JsonFormatException('cell', '期望行内列表，实际 ${value.runtimeType}');
  }

  /// 表格行是「行 → 单元格 → 行内数组」的三层数组，不能用 `readObjectList`。
  static List<List<List<InlineContent>>> _tableRows(Object? value) {
    if (value == null) return const <List<List<InlineContent>>>[];
    if (value is! List) {
      throw JsonFormatException('rows', '期望 List，实际 ${value.runtimeType}');
    }
    return value.map((Object? row) {
      if (row is! List) {
        throw JsonFormatException('rows', '每行期望 List，实际 ${row.runtimeType}');
      }
      return row.map(_inlinesFromValue).toList(growable: false);
    }).toList(growable: false);
  }

  static List<InlineContent> _inlinesFromList(List<JsonMap> rows) =>
      rows.map(InlineContent.fromJson).toList(growable: false);

  static List<ContentBlock> _blocks(JsonMap json, String key) {
    final value = json[key];
    if (value == null) return const <ContentBlock>[];
    if (value is List) {
      return value
          .map((Object? item) => ContentBlock.fromJson(_asMap(item)))
          .toList(growable: false);
    }
    throw JsonFormatException(key, '期望 List，实际 ${value.runtimeType}');
  }

  static JsonMap _asMap(Object? value) {
    if (value is JsonMap) return value;
    if (value is Map) return value.cast<String, Object?>();
    throw JsonFormatException('item', '期望对象，实际 ${value.runtimeType}');
  }
}

/// 标题，`level` 1–6。
final class HeadingBlock extends ContentBlock {
  HeadingBlock({required this.level, required List<InlineContent> inlines})
      : inlines = List<InlineContent>.unmodifiable(inlines);

  final int level;
  final List<InlineContent> inlines;

  @override
  String get type => 'heading';

  @override
  JsonMap toJson() => <String, Object?>{
        'type': type,
        'level': level,
        'inlines': inlines
            .map((InlineContent inline) => inline.toJson())
            .toList(growable: false),
      };
}

/// 段落。
final class ParagraphBlock extends ContentBlock {
  ParagraphBlock({required List<InlineContent> inlines})
      : inlines = List<InlineContent>.unmodifiable(inlines);

  final List<InlineContent> inlines;

  @override
  String get type => 'paragraph';

  @override
  JsonMap toJson() => <String, Object?>{
        'type': type,
        'inlines': inlines
            .map((InlineContent inline) => inline.toJson())
            .toList(growable: false),
      };
}

/// 列表项：本层行内内容 + 嵌套列表。
final class ListItem {
  ListItem(
      {required List<InlineContent> inlines,
      List<ContentBlock> children = const <ContentBlock>[]})
      : inlines = List<InlineContent>.unmodifiable(inlines),
        children = List<ContentBlock>.unmodifiable(children);

  final List<InlineContent> inlines;
  final List<ContentBlock> children;

  JsonMap toJson() => <String, Object?>{
        'inlines': inlines
            .map((InlineContent inline) => inline.toJson())
            .toList(growable: false),
        'children': children
            .map((ContentBlock block) => block.toJson())
            .toList(growable: false),
      };

  static ListItem fromJson(JsonMap json) {
    final rawChildren = json['children'];
    final children = rawChildren is List
        ? rawChildren
            .map((Object? item) => ContentBlock.fromJson(
                  item is Map
                      ? item.cast<String, Object?>()
                      : <String, Object?>{},
                ))
            .toList(growable: false)
        : const <ContentBlock>[];
    final rawInlines = json['inlines'];
    final inlines = rawInlines is List
        ? rawInlines
            .map((Object? item) => InlineContent.fromJson(
                  item is Map
                      ? item.cast<String, Object?>()
                      : <String, Object?>{},
                ))
            .toList(growable: false)
        : const <InlineContent>[];
    return ListItem(inlines: inlines, children: children);
  }
}

/// 有序 / 无序列表。
final class ListBlock extends ContentBlock {
  ListBlock({required this.ordered, required List<ListItem> items})
      : items = List<ListItem>.unmodifiable(items);

  final bool ordered;
  final List<ListItem> items;

  @override
  String get type => 'list';

  @override
  List<ContentBlock> get children =>
      items.expand((ListItem item) => item.children).toList(growable: false);

  @override
  JsonMap toJson() => <String, Object?>{
        'type': type,
        'ordered': ordered,
        'items':
            items.map((ListItem item) => item.toJson()).toList(growable: false),
      };
}

/// 表格：行 → 单元格 → 行内内容。
final class TableBlock extends ContentBlock {
  TableBlock(
      {required List<List<List<InlineContent>>> rows, required this.headerRows})
      : rows = List<List<List<InlineContent>>>.unmodifiable(
          rows.map((List<List<InlineContent>> row) =>
              List<List<InlineContent>>.unmodifiable(
                row.map((List<InlineContent> cell) =>
                    List<InlineContent>.unmodifiable(cell)),
              )),
        );

  final List<List<List<InlineContent>>> rows;
  final int headerRows;

  @override
  String get type => 'table';

  @override
  JsonMap toJson() => <String, Object?>{
        'type': type,
        'rows': rows
            .map((List<List<InlineContent>> row) => row
                .map((List<InlineContent> cell) => cell
                    .map((InlineContent inline) => inline.toJson())
                    .toList(growable: false))
                .toList(growable: false))
            .toList(growable: false),
        'headerRows': headerRows,
      };
}

/// 引用块，`variant` 决定样式：`box` `box-dark` `quote` `quote-dark` `lyrics` `note` `error` `blockquote`。
final class QuoteBlock extends ContentBlock {
  QuoteBlock({required this.variant, required List<ContentBlock> blocks})
      : blocks = List<ContentBlock>.unmodifiable(blocks);

  final String variant;
  final List<ContentBlock> blocks;

  @override
  String get type => 'quote';

  @override
  List<ContentBlock> get children => blocks;

  @override
  JsonMap toJson() => <String, Object?>{
        'type': type,
        'variant': variant,
        'blocks': blocks
            .map((ContentBlock block) => block.toJson())
            .toList(growable: false),
      };
}

/// 代码块。
final class CodeBlock extends ContentBlock {
  const CodeBlock({required this.text, this.language});

  final String text;
  final String? language;

  @override
  String get type => 'code';

  @override
  JsonMap toJson() => <String, Object?>{
        'type': type,
        'text': text,
        'language': language,
      };
}

/// 受限 / 长图折叠的提示信息。
final class ImageGate {
  const ImageGate({
    required this.kind,
    required this.title,
    required this.message,
    this.revealLabel,
  });

  /// `adult` `gore` `scary` `long` `unknown`。
  final String kind;
  final String title;
  final String message;
  final String? revealLabel;

  JsonMap toJson() => <String, Object?>{
        'kind': kind,
        'title': title,
        'message': message,
        'revealLabel': revealLabel,
      };

  static ImageGate fromJson(JsonMap json) => ImageGate(
        kind: readString(json, 'kind') ?? 'unknown',
        title: readString(json, 'title') ?? '',
        message: readString(json, 'message') ?? '',
        revealLabel:
            readString(json, 'revealLabel') ?? readString(json, 'reveal_label'),
      );
}

/// 图片块。`float` 保留站点语义：`right` / `center` / null。
final class ImageBlock extends ContentBlock {
  ImageBlock({
    required this.src,
    this.fullSrc,
    required this.alt,
    List<InlineContent> caption = const <InlineContent>[],
    this.float,
    this.gate,
  }) : caption = List<InlineContent>.unmodifiable(caption);

  final String src;
  final String? fullSrc;
  final String alt;
  final List<InlineContent> caption;
  final String? float;
  final ImageGate? gate;

  @override
  String get type => 'image';

  @override
  JsonMap toJson() => <String, Object?>{
        'type': type,
        'src': src,
        'fullSrc': fullSrc,
        'alt': alt,
        'caption': caption
            .map((InlineContent inline) => inline.toJson())
            .toList(growable: false),
        'float': float,
        'gate': gate?.toJson(),
      };
}

/// 画廊中的一张图。
final class GalleryImage {
  const GalleryImage({required this.src, this.fullSrc, required this.alt});

  final String src;
  final String? fullSrc;
  final String alt;

  JsonMap toJson() => <String, Object?>{
        'src': src,
        'fullSrc': fullSrc,
        'alt': alt,
      };

  static GalleryImage fromJson(JsonMap json) => GalleryImage(
        src: readString(json, 'src') ?? '',
        fullSrc: readString(json, 'fullSrc') ?? readString(json, 'full_src'),
        alt: readString(json, 'alt') ?? '',
      );
}

/// 画廊。
final class GalleryBlock extends ContentBlock {
  GalleryBlock({required List<GalleryImage> images, this.collapseLabel})
      : images = List<GalleryImage>.unmodifiable(images);

  final List<GalleryImage> images;
  final String? collapseLabel;

  @override
  String get type => 'gallery';

  @override
  JsonMap toJson() => <String, Object?>{
        'type': type,
        'images': images
            .map((GalleryImage image) => image.toJson())
            .toList(growable: false),
        'collapseLabel': collapseLabel,
      };
}

/// 折叠块。
final class CollapsibleBlock extends ContentBlock {
  CollapsibleBlock({required this.label, required List<ContentBlock> blocks})
      : blocks = List<ContentBlock>.unmodifiable(blocks);

  final String label;
  final List<ContentBlock> blocks;

  @override
  String get type => 'collapsible';

  @override
  List<ContentBlock> get children => blocks;

  @override
  JsonMap toJson() => <String, Object?>{
        'type': type,
        'label': label,
        'blocks': blocks
            .map((ContentBlock block) => block.toJson())
            .toList(growable: false),
      };
}

/// Tab 页。
final class TabItem {
  TabItem({required this.label, required List<ContentBlock> blocks})
      : blocks = List<ContentBlock>.unmodifiable(blocks);

  final String label;
  final List<ContentBlock> blocks;

  JsonMap toJson() => <String, Object?>{
        'label': label,
        'blocks': blocks
            .map((ContentBlock block) => block.toJson())
            .toList(growable: false),
      };

  static TabItem fromJson(JsonMap json) {
    final raw = json['blocks'];
    final blocks = raw is List
        ? raw
            .map((Object? item) => ContentBlock.fromJson(
                  item is Map
                      ? item.cast<String, Object?>()
                      : <String, Object?>{},
                ))
            .toList(growable: false)
        : const <ContentBlock>[];
    return TabItem(label: readString(json, 'label') ?? '', blocks: blocks);
  }
}

/// Tab 容器。
final class TabViewBlock extends ContentBlock {
  TabViewBlock({required List<TabItem> tabs})
      : tabs = List<TabItem>.unmodifiable(tabs);

  final List<TabItem> tabs;

  @override
  String get type => 'tabview';

  @override
  List<ContentBlock> get children =>
      tabs.expand((TabItem tab) => tab.blocks).toList(growable: false);

  @override
  JsonMap toJson() => <String, Object?>{
        'type': type,
        'tabs': tabs.map((TabItem tab) => tab.toJson()).toList(growable: false),
      };
}

/// 嵌入内容。`provider` 保留原始值（`bilibili` `audio` `unknown` 或未来新增值）。
final class EmbedBlock extends ContentBlock {
  const EmbedBlock({
    required this.provider,
    required this.src,
    required this.title,
    this.bvid,
    this.page,
    this.start,
    this.url,
    this.mediaType,
    this.embedUrl,
    this.canonicalUrl,
    this.videoId,
    this.caption,
    this.aspectRatio,
    this.availability = 'unsupported',
  });

  final String provider;
  final String src;
  final String title;
  final String? bvid;
  final String? page;
  final int? start;
  final String? url;

  /// `video` / `audio` / `other`。
  final String? mediaType;

  /// 官方播放器地址（HTTPS），仅受支持平台才有。
  final String? embedUrl;

  /// 原视频页面（HTTPS）。
  final String? canonicalUrl;

  /// 平台视频 ID（B 站为 BV 号或 `av123`）。
  final String? videoId;

  /// 播放器下方的说明文字。
  final String? caption;

  /// 建议宽高比；视频为 16:9。
  final double? aspectRatio;

  /// `available` / `linkOnly` / `unsupported`（解析期结论，不做网络探测）。
  final String availability;

  @override
  String get type => 'embed';

  @override
  JsonMap toJson() => <String, Object?>{
        'type': type,
        'provider': provider,
        'src': src,
        'title': title,
        if (bvid != null) 'bvid': bvid,
        if (page != null) 'page': page,
        if (start != null) 'start': start,
        if (url != null) 'url': url,
        if (mediaType != null) 'mediaType': mediaType,
        if (embedUrl != null) 'embedUrl': embedUrl,
        if (canonicalUrl != null) 'canonicalUrl': canonicalUrl,
        if (videoId != null) 'videoId': videoId,
        if (caption != null) 'caption': caption,
        if (aspectRatio != null) 'aspectRatio': aspectRatio,
        'availability': availability,
      };
}

/// 寻回履历（简历式表格）。
final class FoundRecordBlock extends ContentBlock {
  FoundRecordBlock(
      {required List<String> headers, required List<Map<String, String>> rows})
      : headers = List<String>.unmodifiable(headers),
        rows = List<Map<String, String>>.unmodifiable(
          rows.map((Map<String, String> row) =>
              Map<String, String>.unmodifiable(row)),
        );

  final List<String> headers;
  final List<Map<String, String>> rows;

  @override
  String get type => 'foundRecord';

  @override
  JsonMap toJson() => <String, Object?>{
        'type': type,
        'headers': headers,
        'rows': rows
            .map((Map<String, String> row) => Map<String, String>.from(row))
            .toList(growable: false),
      };
}

/// 脚注条目。
final class FootnoteItem {
  FootnoteItem({required this.index, required List<InlineContent> inlines})
      : inlines = List<InlineContent>.unmodifiable(inlines);

  final int index;
  final List<InlineContent> inlines;

  /// 展示用行内内容：去掉站点在脚注正文前输出的「N.」编号。
  ///
  /// 上游 HTML 的 `.footnote-footer` 自带一个指回正文的编号链接，
  /// 客户端文末列表与弹层会另行渲染编号；这里只做展示归一化，
  /// 不修改原始 JSON，也不影响正文引用编号。
  List<InlineContent> get displayInlines {
    if (inlines.isEmpty) return inlines;
    final first = inlines.first;
    if (first is! TextInline) return inlines;
    final stripped = first.text.replaceFirst(RegExp(r'^\s*\d+\s*[.、．]\s*'), '');
    if (stripped == first.text) return inlines;
    return <InlineContent>[
      if (stripped.isNotEmpty) TextInline(text: stripped, marks: first.marks),
      ...inlines.skip(1),
    ];
  }

  JsonMap toJson() => <String, Object?>{
        'index': index,
        'inlines': inlines
            .map((InlineContent inline) => inline.toJson())
            .toList(growable: false),
      };

  static FootnoteItem fromJson(JsonMap json) {
    final raw = json['inlines'];
    final inlines = raw is List
        ? raw
            .map((Object? item) => InlineContent.fromJson(
                  item is Map
                      ? item.cast<String, Object?>()
                      : <String, Object?>{},
                ))
            .toList(growable: false)
        : const <InlineContent>[];
    return FootnoteItem(index: readInt(json, 'index') ?? 0, inlines: inlines);
  }
}

/// 文末脚注列表。
final class FootnotesBlock extends ContentBlock {
  FootnotesBlock({required this.title, required List<FootnoteItem> items})
      : items = List<FootnoteItem>.unmodifiable(items);

  final String title;
  final List<FootnoteItem> items;

  @override
  String get type => 'footnotes';

  @override
  JsonMap toJson() => <String, Object?>{
        'type': type,
        'title': title,
        'items': items
            .map((FootnoteItem item) => item.toJson())
            .toList(growable: false),
      };
}

/// 分隔线。
final class DividerBlock extends ContentBlock {
  const DividerBlock();

  @override
  String get type => 'divider';

  @override
  JsonMap toJson() => <String, Object?>{'type': type};
}

/// 未支持 / 未知元素。必须显式降级，不允许静默丢弃。
final class UnsupportedBlock extends ContentBlock {
  UnsupportedBlock({
    required this.element,
    required List<String> classes,
    required this.text,
    required this.htmlExcerpt,
  }) : classes = List<String>.unmodifiable(classes);

  final String element;
  final List<String> classes;
  final String text;
  final String htmlExcerpt;

  @override
  String get type => 'unsupported';

  @override
  JsonMap toJson() => <String, Object?>{
        'type': type,
        'element': element,
        'classes': classes,
        'text': text,
        'htmlExcerpt': htmlExcerpt,
      };
}
