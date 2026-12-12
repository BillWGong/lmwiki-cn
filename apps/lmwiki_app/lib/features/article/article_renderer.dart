/// 原生正文渲染器（Phase 3 子集）。
///
/// 覆盖：标题、段落、行内格式、列表、引用、代码、分隔线、表格、脚注、
/// 图片占位、折叠、Tab、嵌入外链。
/// 未完整实现的块必须显式降级，不得静默丢弃（Phase 3 第 9.3 节）。
///
/// 安全边界：不加载第三方媒体、不执行脚本、外部链接需用户确认后交给系统浏览器。
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../app/app_info.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/foundation.dart';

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
  });

  final List<ContentBlock> blocks;
  final ValueChanged<String> onInternalLink;
  final ValueChanged<Uri> onExternalLink;
  final ReadingFontFamily fontFamily;
  final double scale;
  final double lineHeight;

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

  @override
  Widget build(BuildContext context) {
    return _FootnoteTapScope(
      onTap: onFootnoteTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var index = 0; index < blocks.length; index++)
            _BlockView(
              block: blocks[index],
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
            ),
        ],
      ),
    );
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

  TextStyle _bodyStyle(BuildContext context) {
    final text = context.text;
    final base = fontFamily == ReadingFontFamily.serif
        ? text.body
        : text.bodySerif;
    return base.copyWith(fontSize: base.fontSize! * scale, height: lineHeight);
  }

  Widget _nested(ContentBlock child) => _BlockView(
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
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    switch (block) {
      case final HeadingBlock heading:
        final style = switch (heading.level) {
          1 => context.text.title,
          2 => context.text.heading,
          _ => context.text.subheading,
        };
        return KeyedSubtree(
          key: anchorKey,
          child: Padding(
            padding: EdgeInsets.only(
              top: heading.level <= 2 ? AppSpacing.xxxl : AppSpacing.xxl,
              bottom: AppSpacing.md,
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
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.paragraph),
          child: _InlineText(
            inlines: paragraph.inlines,
            style: _bodyStyle(context),
            onInternalLink: onInternalLink,
            onExternalLink: onExternalLink,
          ),
        );
      case final ListBlock list:
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.paragraph),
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
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: colors.surfaceAlt,
            border: Border(
              left: BorderSide(
                color: isError ? colors.danger : colors.line,
                width: 2,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final child in quote.blocks) _nested(child),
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
        return _MediaPlaceholder(
          alt: image.alt,
          captionInlines: image.caption,
          gateMessage: image.gate?.message,
          float: image.float,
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
                                  inlines: item.inlines,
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
        return _EmbedCard(block: embed, onExternalLink: onExternalLink);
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
          spans.add(
            TextSpan(
              text: inline.name,
              style: widget.style.copyWith(color: colors.inkSecondary),
            ),
          );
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
                    width: 28,
                    height: 28,
                    child: Center(
                      child: Text(
                        '${inline.index}',
                        style: context.text.micro.copyWith(
                          color: colors.accent,
                          decoration: TextDecoration.underline,
                          decorationColor: colors.accent,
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

/// 解析链接：只允许站内路径与白名单域名的 HTTPS 链接。
ArticleLinkTarget? _classify(String href) {
  final value = href.trim();
  if (value.isEmpty) return null;
  if (value.startsWith('/') && !value.startsWith('//')) {
    return ArticleLinkTarget.internal(value);
  }
  final uri = Uri.tryParse(value);
  if (uri == null) return null;
  if (uri.scheme != 'https') return null;
  if (!AppInfo.allowedHosts.contains(uri.host)) return null;
  // 站内域名 + 词条路径 → 站内跳转，避免打开浏览器。
  final segments = uri.pathSegments;
  if (segments.length == 1 && segments.first.isNotEmpty) {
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
          border: TableBorder.all(color: context.colors.line),
          children: <TableRow>[
            for (var rowIndex = 0; rowIndex < block.rows.length; rowIndex++)
              TableRow(
                decoration: rowIndex < block.headerRows
                    ? BoxDecoration(color: context.colors.surfaceAlt)
                    : null,
                children: <Widget>[
                  for (final cell in block.rows[rowIndex])
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      child: _InlineText(
                        inlines: cell,
                        style: rowIndex < block.headerRows
                            ? bodyStyle.copyWith(fontWeight: FontWeight.w600)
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

/// 图库：紧凑两列网格，避免十几张占位图把正文拉成很长的一列。
class _GalleryGrid extends StatelessWidget {
  const _GalleryGrid({required this.images, this.collapseLabel});

  final List<GalleryImage> images;
  final String? collapseLabel;

  @override
  Widget build(BuildContext context) {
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
                  for (final image in images)
                    SizedBox(
                      width: width,
                      child: _GalleryTile(alt: image.alt),
                    ),
                ],
              );
            },
          ),
          if (collapseLabel != null && collapseLabel!.trim().isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              collapseLabel!,
              style: context.text.caption.copyWith(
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
  const _GalleryTile({required this.alt});

  final String alt;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 96,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: context.colors.surfaceAlt,
        borderRadius: AppRadius.borderS,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(
            Icons.image_outlined,
            size: 20,
            color: context.colors.inkTertiary,
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            alt.trim().isEmpty ? '图片' : alt.trim(),
            style: context.text.micro.copyWith(
              color: context.colors.inkSecondary,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _MediaPlaceholder extends StatelessWidget {
  const _MediaPlaceholder({
    required this.alt,
    required this.captionInlines,
    required this.onInternalLink,
    required this.onExternalLink,
    this.gateMessage,
    this.float,
  });

  final String alt;
  final List<InlineContent> captionInlines;
  final ValueChanged<String> onInternalLink;
  final ValueChanged<Uri> onExternalLink;
  final String? gateMessage;

  /// `right` / `center` 保留站点排版语义（`RENDERER_SPEC` 第 4 节）。
  final String? float;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          height: 160,
          decoration: BoxDecoration(
            color: context.colors.surfaceAlt,
            border: Border.all(color: context.colors.line),
            borderRadius: AppRadius.borderM,
          ),
          alignment: Alignment.center,
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.image_outlined,
                size: 24,
                color: context.colors.inkTertiary,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                alt.isEmpty ? '图片' : alt,
                style: context.text.caption.copyWith(
                  color: context.colors.inkSecondary,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        if (gateMessage != null && gateMessage!.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Text(
            gateMessage!,
            style: context.text.caption.copyWith(color: context.colors.danger),
          ),
        ],
        if (captionInlines.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          _InlineText(
            inlines: captionInlines,
            style: context.text.caption.copyWith(
              color: context.colors.inkSecondary,
            ),
            onInternalLink: onInternalLink,
            onExternalLink: onExternalLink,
          ),
        ],
      ],
    );
    final alignment = switch (float) {
      'right' => Alignment.centerRight,
      'center' => Alignment.center,
      _ => null,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.paragraph),
      child: alignment == null
          ? content
          : Align(
              alignment: alignment,
              child: SizedBox(width: 240, child: content),
            ),
    );
  }
}

class _EmbedCard extends StatelessWidget {
  const _EmbedCard({required this.block, required this.onExternalLink});

  final EmbedBlock block;
  final ValueChanged<Uri> onExternalLink;

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(block.url ?? block.src);
    final label = switch (block.provider) {
      'bilibili' => '哔哩哔哩视频',
      'audio' => '音频',
      _ => '嵌入内容',
    };
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.paragraph),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: context.colors.surfaceAlt,
        borderRadius: AppRadius.borderS,
      ),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.ondemand_video_outlined,
            size: 20,
            color: context.colors.inkSecondary,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  block.title.isEmpty ? label : block.title,
                  style: context.text.bodySmall,
                  maxLines: 2,
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  '在浏览器中打开',
                  style: context.text.micro.copyWith(
                    color: context.colors.inkTertiary,
                  ),
                ),
              ],
            ),
          ),
          if (uri != null && uri.scheme == 'https' && uri.hasAuthority)
            TextButton(
              onPressed: () => onExternalLink(uri),
              child: const Text('打开'),
            )
          else
            Text(
              '链接不可用',
              style: context.text.micro.copyWith(
                color: context.colors.inkTertiary,
              ),
            ),
        ],
      ),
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
                  Icon(
                    _open ? Icons.expand_less : Icons.expand_more,
                    size: 18,
                    color: context.colors.inkSecondary,
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeInOut,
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
