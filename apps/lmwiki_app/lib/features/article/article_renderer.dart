/// 原生正文渲染器。
///
/// 覆盖：标题、段落、行内格式、列表、引用、代码、分隔线、表格、脚注、
/// 图片、长图门禁、画廊、折叠、Tab、嵌入外链。
/// 未完整实现的块必须显式降级，不得静默丢弃（Phase 3 第 9.3 节）。
///
/// 安全边界：不执行脚本、不加载第三方媒体、外部链接交给系统浏览器。
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../app/app_info.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_motion.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/foundation.dart';
import 'media/article_image.dart';
import 'media/image_viewer.dart';
import 'media/media_loader.dart';
import 'media/video_embed.dart';

class ArticleBody extends StatelessWidget {
  const ArticleBody({
    super.key,
    required this.blocks,
    required this.onInternalLink,
    required this.onExternalLink,
    required this.fontFamily,
    required this.scale,
    this.lineHeight = 1.7,
    this.headingKeys = const <int, GlobalKey>{},
    this.footnoteKeys = const <int, GlobalKey>{},
    this.footnoteRefCounts = const <int, int>{},
    this.activeFootnote,
    this.onFootnoteTap,
    this.onFootnoteReturn,
    this.media,
    this.embedPlayerBuilder,
    this.onUserTap,
    this.topPadding = AppSpacing.xl,
  });

  final List<ContentBlock> blocks;
  final ValueChanged<String> onInternalLink;
  final ValueChanged<Uri> onExternalLink;

  /// 点击正文中的用户提及（有官方主页地址时才可点击）。
  final ValueChanged<UserInline>? onUserTap;
  final ReadingFontFamily fontFamily;
  final double scale;
  final double lineHeight;

  /// 图片加载器；为空时使用进程内共享实例。
  final MediaLoader? media;

  /// 测试可替换的媒体播放器构造函数；为空时使用官方播放器 WebView。
  final EmbedPlayerBuilder? embedPlayerBuilder;

  /// 顶层标题锚点，供目录跳转使用（P4-03）。
  final Map<int, GlobalKey> headingKeys;

  /// 脚注条目锚点，供正文引用跳转使用（P4-04）。
  final Map<int, GlobalKey> footnoteKeys;

  /// 每条脚注在正文中被引用的次数（用于提示「同一脚注被多次引用」）。
  final Map<int, int> footnoteRefCounts;

  /// 当前刚从正文跳转过来的脚注编号；null 表示没有待返回的跳转。
  final int? activeFootnote;

  /// 脚注引用被点击（P4-04）。
  final ValueChanged<int>? onFootnoteTap;

  /// 从脚注返回引用位置（P4-04）。
  final ValueChanged<int>? onFootnoteReturn;

  /// 正文顶部留白。词条需要与头部拉开层级；帖子内可收紧。
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    return _UserTapScope(
      onTap: onUserTap,
      child: _FootnoteTapScope(
        onTap: onFootnoteTap,
        child: Padding(
          padding: EdgeInsets.only(top: topPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _buildBlocks(),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildBlocks() {
    final result = <Widget>[];
    var leadSeen = false;
    for (var index = 0; index < blocks.length; index++) {
      final block = blocks[index];
      final isLead = !leadSeen && block is ParagraphBlock;
      if (isLead) leadSeen = true;
      result.add(
        _BlockView(
          block: block,
          onInternalLink: onInternalLink,
          onExternalLink: onExternalLink,
          fontFamily: fontFamily,
          scale: scale,
          lineHeight: lineHeight,
          anchorKey: headingKeys[index],
          footnoteKeys: footnoteKeys,
          footnoteRefCounts: footnoteRefCounts,
          activeFootnote: activeFootnote,
          onFootnoteReturn: onFootnoteReturn,
          media: media,
          embedPlayerBuilder: embedPlayerBuilder,
          isLeadParagraph: isLead,
          isFirstBlock: index == 0,
        ),
      );
    }
    return result;
  }
}

/// 正文字体族（与设置里的 ReadingFont 对应，避免渲染层依赖设置模块）。
enum ReadingFontFamily { serif, sans }

class _BlockView extends StatelessWidget {
  const _BlockView({
    required this.block,
    required this.onInternalLink,
    required this.onExternalLink,
    required this.fontFamily,
    required this.scale,
    required this.lineHeight,
    this.anchorKey,
    this.footnoteKeys = const <int, GlobalKey>{},
    this.footnoteRefCounts = const <int, int>{},
    this.activeFootnote,
    this.onFootnoteReturn,
    this.media,
    this.embedPlayerBuilder,
    this.isLeadParagraph = false,
    this.isFirstBlock = false,
    this.bodyColor,
    this.bodySizeFactor = 1,
  });

  final ContentBlock block;
  final ValueChanged<String> onInternalLink;
  final ValueChanged<Uri> onExternalLink;
  final ReadingFontFamily fontFamily;
  final double scale;
  final double lineHeight;
  final GlobalKey? anchorKey;
  final Map<int, GlobalKey> footnoteKeys;
  final Map<int, int> footnoteRefCounts;
  final int? activeFootnote;
  final ValueChanged<int>? onFootnoteReturn;
  final MediaLoader? media;
  final EmbedPlayerBuilder? embedPlayerBuilder;

  /// 引用等嵌套块可覆盖正文颜色与字号，形成明确层级。
  final Color? bodyColor;
  final double bodySizeFactor;

  /// 正文第一段：稍微放大，建立编辑式阅读入口。
  final bool isLeadParagraph;

  /// 正文第一个块：收紧章节顶部留白，避免头部与正文之间出现大空洞。
  final bool isFirstBlock;

  TextStyle _bodyStyle(BuildContext context) {
    final text = context.text;
    // 主题的 body 已按阅读偏好切换字体族，这里直接使用，避免落到平台默认字体。
    final base = text.body;
    // 显式 w400：正文不继承任何外层字重；真实粗体只由行内 bold 标记产生。
    return base.copyWith(
      fontSize: base.fontSize! * scale * bodySizeFactor,
      height: lineHeight,
      fontWeight: FontWeight.w400,
      color: bodyColor,
    );
  }

  Widget _nested(
    ContentBlock child, {
    Color? bodyColor,
    double bodySizeFactor = 1,
  }) => _BlockView(
    block: child,
    onInternalLink: onInternalLink,
    onExternalLink: onExternalLink,
    fontFamily: fontFamily,
    scale: scale,
    lineHeight: lineHeight,
    footnoteKeys: footnoteKeys,
    footnoteRefCounts: footnoteRefCounts,
    activeFootnote: activeFootnote,
    onFootnoteReturn: onFootnoteReturn,
    media: media,
    embedPlayerBuilder: embedPlayerBuilder,
    bodyColor: bodyColor,
    bodySizeFactor: bodySizeFactor,
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    switch (block) {
      case final HeadingBlock heading:
        final base = switch (heading.level) {
          1 => context.text.heading,
          2 => context.text.heading.copyWith(fontSize: 18),
          _ => context.text.subheading.copyWith(fontWeight: FontWeight.w600),
        };
        final style = base.copyWith(fontSize: base.fontSize! * scale);
        return KeyedSubtree(
          key: anchorKey,
          child: Padding(
            padding: EdgeInsets.only(
              top: isFirstBlock
                  ? AppSpacing.sm
                  : (heading.level <= 2 ? AppSpacing.xxl : AppSpacing.xl),
              bottom: AppSpacing.sm,
            ),
            child: _InlineText(
              inlines: heading.inlines,
              style: style,
              onInternalLink: onInternalLink,
              onExternalLink: onExternalLink,
            ),
          ),
        );
      case final ParagraphBlock paragraph:
        final style = isLeadParagraph
            ? _bodyStyle(context).copyWith(
                fontSize: (_bodyStyle(context).fontSize ?? 16) + 1.2,
                height: lineHeight,
              )
            : _bodyStyle(context);
        return Padding(
          padding: EdgeInsets.only(bottom: AppSpacing.paragraph * scale),
          child: _InlineText(
            inlines: paragraph.inlines,
            style: style,
            onInternalLink: onInternalLink,
            onExternalLink: onExternalLink,
          ),
        );
      case final ListBlock list:
        return Padding(
          padding: EdgeInsets.only(bottom: AppSpacing.paragraph * scale),
          child: _ListView(
            block: list,
            depth: 0,
            bodyStyle: _bodyStyle(context),
            numberStyle: context.text.mono,
            fontFamily: fontFamily,
            scale: scale,
            lineHeight: lineHeight,
            onInternalLink: onInternalLink,
            onExternalLink: onExternalLink,
          ),
        );
      case final QuoteBlock quote:
        final isError = quote.variant.contains('error');
        return Container(
          margin: const EdgeInsets.only(bottom: AppSpacing.paragraph),
          padding: const EdgeInsets.only(left: AppSpacing.lg),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: isError ? colors.danger : colors.accent,
                width: 2,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final child in quote.blocks)
                _nested(
                  child,
                  bodyColor: isError ? colors.danger : colors.inkSecondary,
                  bodySizeFactor: 0.96,
                ),
            ],
          ),
        );
      case final CodeBlock code:
        return Container(
          margin: const EdgeInsets.only(bottom: AppSpacing.paragraph),
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: colors.surfaceAlt,
            borderRadius: AppRadius.borderM,
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Text(code.text, style: context.text.mono),
          ),
        );
      case DividerBlock():
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
          child: Hairline(),
        );
      case final ImageBlock image:
        return _ImageBlockView(
          block: image,
          media: media,
          onInternalLink: onInternalLink,
          onExternalLink: onExternalLink,
        );
      case final GalleryBlock gallery:
        if (gallery.images.isEmpty) {
          return const _DegradedBlock(label: '这部分图片暂时无法显示');
        }
        return _GalleryGrid(
          images: gallery.images,
          collapseLabel: gallery.collapseLabel,
          media: media,
        );
      case final TableBlock table:
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.paragraph),
          child: _TableView(
            block: table,
            bodyStyle: _bodyStyle(context).copyWith(fontSize: 16 * scale),
            onInternalLink: onInternalLink,
            onExternalLink: onExternalLink,
          ),
        );
      case final FoundRecordBlock record:
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.paragraph),
          child: _FoundRecordView(
            block: record,
            bodyStyle: _bodyStyle(context),
            headerStyle: context.text.caption,
          ),
        );
      case final FootnotesBlock footnotes:
        return Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Hairline(),
              const SizedBox(height: AppSpacing.md),
              Text(footnotes.title, style: context.text.subheading),
              const SizedBox(height: AppSpacing.sm),
              for (final item in footnotes.items)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: KeyedSubtree(
                    key: footnoteKeys[item.index],
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xxs,
                        vertical: AppSpacing.xxs,
                      ),
                      decoration: activeFootnote == item.index
                          ? BoxDecoration(
                              color: colors.accentSoft,
                              borderRadius: AppRadius.borderS,
                            )
                          : null,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          SizedBox(
                            width: 24,
                            child: Text(
                              '${item.index}.',
                              style: context.text.mono.copyWith(
                                color: colors.inkTertiary,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                _InlineText(
                                  inlines: item.displayInlines,
                                  style: context.text.caption.copyWith(
                                    color: colors.inkSecondary,
                                  ),
                                  onInternalLink: onInternalLink,
                                  onExternalLink: onExternalLink,
                                ),
                                if ((footnoteRefCounts[item.index] ?? 0) > 1)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      top: AppSpacing.xxs,
                                    ),
                                    child: Text(
                                      '正文中引用 ${footnoteRefCounts[item.index]} 处',
                                      style: context.text.micro.copyWith(
                                        color: colors.inkTertiary,
                                      ),
                                    ),
                                  ),
                                if (activeFootnote == item.index &&
                                    onFootnoteReturn != null)
                                  TextButton.icon(
                                    onPressed: () =>
                                        onFootnoteReturn!(item.index),
                                    style: TextButton.styleFrom(
                                      padding: EdgeInsets.zero,
                                      minimumSize: const Size(0, 32),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    icon: const Icon(
                                      Icons.arrow_upward,
                                      size: 14,
                                    ),
                                    label: const Text('返回引用'),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      case final CollapsibleBlock collapsible:
        return _Disclosure(
          label: collapsible.label,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final child in collapsible.blocks) _nested(child),
            ],
          ),
        );
      case final TabViewBlock tabView:
        return _TabSection(
          tabs: tabView.tabs,
          builder: (List<ContentBlock> blocks) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[for (final child in blocks) _nested(child)],
          ),
        );
      case final EmbedBlock embed:
        return MediaEmbed(
          block: embed,
          onOpenExternal: onExternalLink,
          playerBuilder: embedPlayerBuilder,
        );
      case final UnsupportedBlock unsupported:
        return _DegradedBlock(label: '这部分内容暂时无法显示', text: unsupported.text);
    }
  }
}

/// 行内富文本。
class _InlineText extends StatefulWidget {
  const _InlineText({
    required this.inlines,
    required this.style,
    required this.onInternalLink,
    required this.onExternalLink,
  });

  final List<InlineContent> inlines;
  final TextStyle style;
  final ValueChanged<String> onInternalLink;
  final ValueChanged<Uri> onExternalLink;

  @override
  State<_InlineText> createState() => _InlineTextState();
}

class _InlineTextState extends State<_InlineText> {
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final colors = context.colors;
    final onFootnoteTap = _FootnoteTapScope.of(context);
    final onUserTap = _UserTapScope.of(context);
    final spans = <InlineSpan>[];
    for (final inline in widget.inlines) {
      switch (inline) {
        case TextInline():
          spans.add(
            TextSpan(
              text: inline.text,
              style: _applyMarks(widget.style, inline.marks, colors),
            ),
          );
        case UserInline():
          if (inline.hasProfileLink && onUserTap != null) {
            late final TapGestureRecognizer recognizer;
            recognizer = TapGestureRecognizer()
              ..onTap = () => onUserTap(inline);
            _recognizers.add(recognizer);
            spans.add(
              TextSpan(
                text: inline.name,
                recognizer: recognizer,
                style: widget.style.copyWith(
                  color: colors.link,
                  decoration: TextDecoration.underline,
                  decorationColor: colors.link,
                  decorationStyle: TextDecorationStyle.dotted,
                ),
              ),
            );
          } else {
            spans.add(
              TextSpan(
                text: inline.name,
                style: widget.style.copyWith(color: colors.inkSecondary),
              ),
            );
          }
        case ImageInline():
          // 行内图片不自动下载：用文字占位，避免静默丢内容。
          spans.add(
            TextSpan(
              text: inline.alt.isEmpty ? '［图片］' : '［图片：${inline.alt}］',
              style: widget.style.copyWith(color: colors.inkTertiary),
            ),
          );
        case FootnoteRefInline():
          spans.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.top,
              child: Semantics(
                container: true,
                button: onFootnoteTap != null,
                label: '脚注 ${inline.index}',
                child: GestureDetector(
                  key: ValueKey<String>('footnote-ref-${inline.index}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: onFootnoteTap == null
                      ? null
                      : () => onFootnoteTap(inline.index),
                  child: SizedBox(
                    width: 32,
                    height: 32,
                    child: Center(
                      child: Text(
                        '${inline.index}',
                        style: context.text.caption.copyWith(
                          color: colors.accent,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                          decorationColor: colors.accent,
                          decorationThickness: 1.2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        case LinkInline():
          spans.add(_linkSpan(context, inline, colors));
      }
    }
    return Text.rich(TextSpan(children: spans, style: widget.style));
  }

  InlineSpan _linkSpan(
    BuildContext context,
    LinkInline link,
    AppColors colors,
  ) {
    final target = _classify(link.href);
    if (target == null) {
      // 不安全或不支持的链接：保留文字，不可点击。
      return TextSpan(
        text: link.text,
        style: widget.style.copyWith(color: colors.inkSecondary),
      );
    }
    late final TapGestureRecognizer recognizer;
    recognizer = TapGestureRecognizer()
      ..onTap = () {
        if (target.isInternal) {
          widget.onInternalLink(target.slug!);
        } else {
          widget.onExternalLink(target.uri!);
        }
      };
    _recognizers.add(recognizer);
    return TextSpan(
      text: link.text,
      recognizer: recognizer,
      style: widget.style.copyWith(
        color: colors.link,
        decoration: TextDecoration.underline,
        decorationColor: colors.link,
      ),
    );
  }

  static TextStyle _applyMarks(
    TextStyle base,
    List<String> marks,
    AppColors colors,
  ) {
    var style = base;
    for (final mark in marks) {
      if (mark == 'bold') style = style.copyWith(fontWeight: FontWeight.w600);
      if (mark == 'italic') style = style.copyWith(fontStyle: FontStyle.italic);
      if (mark == 'code') {
        style = style.copyWith(
          fontFamily: 'SF Mono',
          fontFamilyFallback: AppFontFamilies.mono,
          backgroundColor: colors.surfaceAlt,
        );
      }
      if (mark == 'sup' || mark == 'sub') {
        style = style.copyWith(fontSize: (style.fontSize ?? 17) * 0.75);
      }
    }
    return style;
  }
}

/// 把正文用户提及的点击回调传给深层行内文本。
class _UserTapScope extends InheritedWidget {
  const _UserTapScope({required this.onTap, required super.child});

  final ValueChanged<UserInline>? onTap;

  static ValueChanged<UserInline>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_UserTapScope>()?.onTap;

  @override
  bool updateShouldNotify(_UserTapScope oldWidget) => oldWidget.onTap != onTap;
}

/// 把脚注引用点击回调传给深层行内文本，避免逐层透传。
class _FootnoteTapScope extends InheritedWidget {
  const _FootnoteTapScope({required this.onTap, required super.child});

  final ValueChanged<int>? onTap;

  static ValueChanged<int>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_FootnoteTapScope>()?.onTap;

  @override
  bool updateShouldNotify(_FootnoteTapScope oldWidget) =>
      oldWidget.onTap != onTap;
}

/// 站内链接解析结果。
final class ArticleLinkTarget {
  const ArticleLinkTarget.internal(this.slug) : uri = null, isInternal = true;
  const ArticleLinkTarget.external(this.uri) : slug = null, isInternal = false;

  final String? slug;
  final Uri? uri;
  final bool isInternal;
}

/// 解析链接：站内路径走应用内跳转，其余 HTTPS 链接交给系统浏览器。
///
/// 不在应用内加载任何站外内容，因此不需要为可信 HTTPS 链接再插一层确认。
ArticleLinkTarget? _classify(String href) {
  final value = href.trim();
  if (value.isEmpty) return null;
  if (value.startsWith('/') && !value.startsWith('//')) {
    return ArticleLinkTarget.internal(value);
  }
  final normalized = value.startsWith('//') ? 'https:$value' : value;
  final uri = Uri.tryParse(normalized);
  if (uri == null) return null;
  if (uri.scheme != 'https') return null;
  // 站内域名 + 单段路径 → 词条，直接应用内打开。
  final segments = uri.pathSegments;
  if (AppInfo.allowedHosts.contains(uri.host) &&
      segments.length == 1 &&
      segments.first.isNotEmpty) {
    return ArticleLinkTarget.internal('/${segments.first}');
  }
  return ArticleLinkTarget.external(uri);
}

class _ListView extends StatelessWidget {
  const _ListView({
    required this.block,
    required this.depth,
    required this.bodyStyle,
    required this.numberStyle,
    required this.fontFamily,
    required this.scale,
    required this.lineHeight,
    required this.onInternalLink,
    required this.onExternalLink,
  });

  final ListBlock block;
  final int depth;
  final TextStyle bodyStyle;
  final TextStyle numberStyle;
  final ReadingFontFamily fontFamily;
  final double scale;
  final double lineHeight;
  final ValueChanged<String> onInternalLink;
  final ValueChanged<Uri> onExternalLink;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var index = 0; index < block.items.length; index++)
          Padding(
            padding: EdgeInsets.only(
              left: depth * AppSpacing.xl,
              bottom: AppSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(
                      width: 24,
                      child: Text(
                        block.ordered ? '${index + 1}.' : '•',
                        style: numberStyle.copyWith(
                          color: context.colors.inkTertiary,
                        ),
                      ),
                    ),
                    Expanded(
                      child: _InlineText(
                        inlines: block.items[index].inlines,
                        style: bodyStyle,
                        onInternalLink: onInternalLink,
                        onExternalLink: onExternalLink,
                      ),
                    ),
                  ],
                ),
                for (final child in block.items[index].children)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: child is ListBlock
                        ? _ListView(
                            block: child,
                            depth: depth + 1,
                            bodyStyle: bodyStyle,
                            numberStyle: numberStyle,
                            fontFamily: fontFamily,
                            scale: scale,
                            lineHeight: lineHeight,
                            onInternalLink: onInternalLink,
                            onExternalLink: onExternalLink,
                          )
                        : _BlockView(
                            block: child,
                            onInternalLink: onInternalLink,
                            onExternalLink: onExternalLink,
                            fontFamily: fontFamily,
                            scale: scale,
                            lineHeight: lineHeight,
                          ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _TableView extends StatelessWidget {
  const _TableView({
    required this.block,
    required this.bodyStyle,
    required this.onInternalLink,
    required this.onExternalLink,
  });

  final TableBlock block;
  final TextStyle bodyStyle;
  final ValueChanged<String> onInternalLink;
  final ValueChanged<Uri> onExternalLink;

  @override
  Widget build(BuildContext context) {
    if (block.rows.isEmpty) {
      return const _DegradedBlock(label: '这个表格暂时无法显示');
    }
    return Semantics(
      label: '表格，可横向滚动',
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder(
            horizontalInside: BorderSide(color: context.colors.line),
            bottom: BorderSide(color: context.colors.line),
          ),
          children: <TableRow>[
            for (var rowIndex = 0; rowIndex < block.rows.length; rowIndex++)
              TableRow(
                children: <Widget>[
                  for (final cell in block.rows[rowIndex])
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.sm,
                      ),
                      child: _InlineText(
                        inlines: cell,
                        style: rowIndex < block.headerRows
                            ? context.text.micro.copyWith(
                                color: context.colors.inkTertiary,
                                fontWeight: FontWeight.w600,
                              )
                            : bodyStyle,
                        onInternalLink: onInternalLink,
                        onExternalLink: onExternalLink,
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _FoundRecordView extends StatelessWidget {
  const _FoundRecordView({
    required this.block,
    required this.bodyStyle,
    required this.headerStyle,
  });

  final FoundRecordBlock block;
  final TextStyle bodyStyle;
  final TextStyle headerStyle;

  @override
  Widget build(BuildContext context) {
    if (block.rows.isEmpty) {
      return const _DegradedBlock(label: '这部分寻回履历暂时无法显示');
    }
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: context.colors.line),
        borderRadius: AppRadius.borderM,
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final row in block.rows)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (final header in block.headers)
                    if ((row[header] ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            SizedBox(
                              width: 88,
                              child: Text(
                                header,
                                style: headerStyle.copyWith(
                                  color: context.colors.inkTertiary,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                row[header]!,
                                style: bodyStyle.copyWith(fontSize: 15),
                              ),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 图库：两列等宽缩略图，点击进入可切换的全屏查看器。
class _GalleryGrid extends StatefulWidget {
  const _GalleryGrid({required this.images, this.collapseLabel, this.media});

  final List<GalleryImage> images;
  final String? collapseLabel;
  final MediaLoader? media;

  @override
  State<_GalleryGrid> createState() => _GalleryGridState();
}

class _GalleryGridState extends State<_GalleryGrid> {
  /// 每张缩略图一个独立 Hero 标识，避免同页重复。
  late List<Object> _tags = _makeTags(widget.images.length);

  static List<Object> _makeTags(int count) =>
      List<Object>.generate(count, (_) => Object(), growable: false);

  @override
  void didUpdateWidget(_GalleryGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.images.length != widget.images.length) {
      _tags = _makeTags(widget.images.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    final images = widget.images;
    final data = <ArticleImageData>[
      for (var index = 0; index < images.length; index++)
        ArticleImageData(
          src: images[index].src,
          fullSrc: images[index].fullSrc,
          alt: images[index].alt,
          caption: images[index].alt,
          heroTag: _tags[index],
        ),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.paragraph),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              const gap = AppSpacing.sm;
              final width = (constraints.maxWidth - gap) / 2;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: <Widget>[
                  for (var index = 0; index < images.length; index++)
                    SizedBox(
                      width: width,
                      child: _GalleryTile(
                        key: ValueKey<String>('gallery-tile-$index'),
                        image: images[index],
                        media: widget.media,
                        heroTag: _tags[index],
                        onTap: () => showImageViewer(
                          context,
                          images: data,
                          initialIndex: index,
                          media: widget.media,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          if (widget.collapseLabel != null &&
              widget.collapseLabel!.trim().isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              widget.collapseLabel!,
              style: context.text.micro.copyWith(
                color: context.colors.inkTertiary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _GalleryTile extends StatelessWidget {
  const _GalleryTile({
    super.key,
    required this.image,
    required this.onTap,
    this.media,
    this.heroTag,
  });

  final GalleryImage image;
  final VoidCallback onTap;
  final MediaLoader? media;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final hasImage =
        ArticleImageData(src: image.src, alt: image.alt).displayUri != null;
    if (!hasImage) {
      return Container(
        height: 108,
        alignment: Alignment.center,
        color: context.colors.surfaceAlt,
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Text(
          image.alt.trim().isEmpty ? '图片无法显示' : image.alt.trim(),
          style: context.text.micro.copyWith(color: context.colors.inkTertiary),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
        ),
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AspectRatio(
        aspectRatio: 1,
        child: ArticleImage(
          src: image.src,
          fullSrc: image.fullSrc,
          alt: image.alt,
          media: media,
          heroTag: heroTag,
          fit: BoxFit.cover,
          alignment: Alignment.center,
          tappable: false,
        ),
      ),
    );
  }
}

/// 单张正文图片：长图与内容警告默认折叠，展开后才请求图片。
class _ImageBlockView extends StatefulWidget {
  const _ImageBlockView({
    required this.block,
    required this.onInternalLink,
    required this.onExternalLink,
    this.media,
  });

  final ImageBlock block;
  final ValueChanged<String> onInternalLink;
  final ValueChanged<Uri> onExternalLink;
  final MediaLoader? media;

  @override
  State<_ImageBlockView> createState() => _ImageBlockViewState();
}

class _ImageBlockViewState extends State<_ImageBlockView> {
  bool _revealed = false;

  /// 与全屏查看器共享的 Hero 标识，每张图独立。
  final Object _heroTag = Object();

  @override
  void didUpdateWidget(_ImageBlockView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.block != widget.block) _revealed = false;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: AppMotion.resolve(context, AppMotion.normal),
      curve: AppMotion.expandCurve,
      alignment: Alignment.topCenter,
      child: _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final block = widget.block;
    final gate = block.gate;
    final kind = gate == null ? null : ImageGateKind.fromWire(gate.kind);
    final isLong = kind == ImageGateKind.long;
    final captionText = _plainText(block.caption);
    final data = ArticleImageData(
      src: block.src,
      fullSrc: block.fullSrc,
      alt: block.alt,
      caption: captionText,
    );

    if (gate != null && !_revealed) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.paragraph),
        child: _ImageGate(
          kind: kind!,
          gate: gate,
          onReveal: () => setState(() => _revealed = true),
        ),
      );
    }

    if (data.displayUri == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.paragraph),
        child: Text(
          '这张图片无法在应用内显示',
          style: context.text.caption.copyWith(
            color: context.colors.inkTertiary,
          ),
        ),
      );
    }

    final image = ArticleImage(
      src: block.src,
      fullSrc: block.fullSrc,
      alt: block.alt,
      caption: captionText,
      media: widget.media,
      heroTag: _heroTag,
    );

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        image,
        if (block.caption.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          _InlineText(
            inlines: block.caption,
            style: context.text.caption.copyWith(
              color: context.colors.inkSecondary,
            ),
            onInternalLink: widget.onInternalLink,
            onExternalLink: widget.onExternalLink,
          ),
        ],
        if (isLong) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => _revealed = false),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, AppSpacing.touchTarget),
                visualDensity: VisualDensity.compact,
                foregroundColor: context.colors.inkSecondary,
              ),
              icon: const Icon(Icons.unfold_less, size: 16),
              label: const Text('收起长图'),
            ),
          ),
        ],
      ],
    );

    // 站点用 block-right / block-center 控制固定宽度浮动图。
    final alignment = switch (block.float) {
      'right' => Alignment.centerRight,
      'center' => Alignment.center,
      _ => null,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.paragraph),
      child: alignment == null
          ? content
          : LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final width = constraints.maxWidth < 280
                    ? constraints.maxWidth
                    : 280.0;
                return Align(
                  alignment: alignment,
                  child: SizedBox(width: width, child: content),
                );
              },
            ),
    );
  }

  static String _plainText(List<InlineContent> inlines) {
    final buffer = StringBuffer();
    for (final inline in inlines) {
      switch (inline) {
        case TextInline():
          buffer.write(inline.text);
        case LinkInline():
          buffer.write(inline.text);
        case UserInline():
          buffer.write(inline.name);
        case ImageInline():
          buffer.write(inline.alt);
        case FootnoteRefInline():
          break;
      }
    }
    return buffer.toString().trim();
  }
}

/// 长图 / 内容警告的折叠入口。
class _ImageGate extends StatelessWidget {
  const _ImageGate({
    required this.kind,
    required this.gate,
    required this.onReveal,
  });

  final ImageGateKind kind;
  final ImageGate gate;
  final VoidCallback onReveal;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isLong = kind == ImageGateKind.long;
    final title = gate.title.trim().isNotEmpty
        ? gate.title.trim()
        : (isLong ? '长图' : '内容提示');
    final hint = isLong ? _firstSentence(gate.message) : gate.message.trim();
    final action = gate.revealLabel?.trim().isNotEmpty == true
        ? gate.revealLabel!.trim()
        : (isLong ? '展开长图' : '显示图片');
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: AppRadius.borderS,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                isLong ? Icons.unfold_more : Icons.visibility_outlined,
                size: 18,
                color: isLong ? colors.inkTertiary : colors.warning,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Text(title, style: context.text.subheading)),
            ],
          ),
          if (hint.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            Text(
              hint,
              style: context.text.caption.copyWith(color: colors.inkSecondary),
            ),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: onReveal,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, AppSpacing.touchTarget),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
              ),
              child: Text(action),
            ),
          ),
        ],
      ),
    );
  }

  /// 站点把两段说明合成一句；长图只需要第一句解释「为什么折叠」。
  static String _firstSentence(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return '';
    final index = value.indexOf('。');
    if (index < 0) return value;
    return value.substring(0, index + 1);
  }
}

/// 正文行内富文本（脚注弹层等复用）。
class ArticleInlineText extends StatelessWidget {
  const ArticleInlineText({
    super.key,
    required this.inlines,
    required this.style,
    required this.onInternalLink,
    required this.onExternalLink,
  });

  final List<InlineContent> inlines;
  final TextStyle style;
  final ValueChanged<String> onInternalLink;
  final ValueChanged<Uri> onExternalLink;

  @override
  Widget build(BuildContext context) {
    return _InlineText(
      inlines: inlines,
      style: style,
      onInternalLink: onInternalLink,
      onExternalLink: onExternalLink,
    );
  }
}

class _Disclosure extends StatefulWidget {
  const _Disclosure({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  State<_Disclosure> createState() => _DisclosureState();
}

class _DisclosureState extends State<_Disclosure> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.paragraph),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Hairline(),
          InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      widget.label.isEmpty ? '展开内容' : widget.label,
                      style: context.text.bodySmall,
                    ),
                  ),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: AppMotion.resolve(context, AppMotion.normal),
                    curve: AppMotion.expandCurve,
                    child: Icon(
                      Icons.expand_more,
                      size: 18,
                      color: context.colors.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: AppMotion.resolve(context, AppMotion.normal),
            curve: AppMotion.expandCurve,
            alignment: Alignment.topCenter,
            child: _open
                ? Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: widget.child,
                  )
                : const SizedBox(width: double.infinity),
          ),
          const Hairline(),
        ],
      ),
    );
  }
}

class _TabSection extends StatefulWidget {
  const _TabSection({required this.tabs, required this.builder});

  final List<TabItem> tabs;
  final Widget Function(List<ContentBlock> blocks) builder;

  @override
  State<_TabSection> createState() => _TabSectionState();
}

class _TabSectionState extends State<_TabSection> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    if (widget.tabs.isEmpty) {
      return const _DegradedBlock(label: '这部分内容暂时无法显示');
    }
    final safeIndex = _index.clamp(0, widget.tabs.length - 1);
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.paragraph),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: context.colors.line),
          bottom: BorderSide(color: context.colors.line),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: <Widget>[
                for (var index = 0; index < widget.tabs.length; index++)
                  InkWell(
                    onTap: () => setState(() => _index = index),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.md,
                      ),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: index == safeIndex
                                ? context.colors.accent
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                      child: Text(
                        widget.tabs[index].label,
                        style: context.text.caption.copyWith(
                          color: index == safeIndex
                              ? context.colors.accent
                              : context.colors.inkSecondary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: widget.builder(widget.tabs[safeIndex].blocks),
          ),
        ],
      ),
    );
  }
}

/// 显式降级：用一行自然提示说明这里的内容暂时看不到，不展示技术细节。
class _DegradedBlock extends StatelessWidget {
  const _DegradedBlock({required this.label, this.text});

  final String label;
  final String? text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.paragraph),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              Icons.info_outline,
              size: 15,
              color: context.colors.inkTertiary,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: context.text.caption.copyWith(
                    color: context.colors.inkSecondary,
                  ),
                ),
                if (text != null && text!.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    text!,
                    style: context.text.caption.copyWith(
                      color: context.colors.inkTertiary,
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
