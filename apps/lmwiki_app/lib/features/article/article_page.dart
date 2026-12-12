/// 词条详情页：原生渲染，不使用 WebView。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/app_errors.dart';
import '../../app/app_info.dart';
import '../../bootstrap/app_providers.dart';
import '../../core/app_settings.dart';
import '../../core/link_launcher.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/badges.dart';
import '../../design_system/components/foundation.dart';
import '../../design_system/components/states.dart';
import '../../design_system/status_visual.dart';
import 'article_controller.dart';
import 'article_renderer.dart';

class ArticlePage extends ConsumerWidget {
  const ArticlePage({super.key, required this.slug});

  final String slug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final article = ref.watch(articleProvider(slug));
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final bookmarks =
        ref.watch(bookmarksProvider).value ?? const <BookmarkView>[];
    final normalized = slug.startsWith('/') ? slug : '/$slug';
    final isBookmarked = bookmarks.any(
      (BookmarkView item) =>
          (item.entry?.slug ?? item.bookmark.slugAtSave) == normalized,
    );

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/home');
            }
          },
        ),
        actions: <Widget>[
          if (article.value is FullArticleView)
            IconButton(
              tooltip: '分享',
              icon: const Icon(Icons.ios_share),
              onPressed: () => _shareArticle(context, article.value!),
            ),
          if (article.value is FullArticleView)
            IconButton(
              tooltip: isBookmarked ? '取消收藏' : '收藏',
              icon: Icon(isBookmarked ? Icons.star : Icons.star_border),
              onPressed: () async {
                try {
                  final result = await ref
                      .read(bookmarksProvider.notifier)
                      .toggle(normalized);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(result ? '已收藏' : '已取消收藏')),
                  );
                } catch (error) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(userMessageFor(error))),
                  );
                }
              },
            ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: article.when(
        loading: () => const _ArticleSkeleton(),
        error: (Object error, StackTrace stackTrace) => ErrorInline(
          error: error,
          onRetry: () => ref.read(articleProvider(slug).notifier).retry(),
        ),
        data: (ArticleView view) => switch (view) {
          FullArticleView() => _ArticleContentView(
            view: view,
            settings: settings,
            slug: normalized,
          ),
          RestrictedArticleView() => _RestrictedView(view: view),
          MissingArticleView() => _MissingView(view: view, slug: normalized),
        },
      ),
    );
  }
}

class _ArticleContentView extends ConsumerWidget {
  const _ArticleContentView({
    required this.view,
    required this.settings,
    required this.slug,
  });

  final FullArticleView view;
  final AppSettings settings;
  final String slug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final fontFamily = settings.readingFont == ReadingFont.serif
        ? ReadingFontFamily.serif
        : ReadingFontFamily.sans;
    return SelectionArea(
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.huge),
        children: <Widget>[
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSpacing.readingWidth,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (view.cached)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: Text(
                        '显示本地缓存 · 更新于 ${_formatDate(view.fetchedAt)}',
                        style: context.text.caption.copyWith(
                          color: colors.inkTertiary,
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.page,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(view.title, style: context.text.display),
                        const SizedBox(height: AppSpacing.sm),
                        BadgeRow(
                          badges: articleBadges(
                            status: _statusOf(view.tags),
                            type: _typeOf(view.tags),
                            tags: view.tags,
                            colors: colors,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        Hairline(),
                        const SizedBox(height: AppSpacing.xxl),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.page,
                    ),
                    child: _ArticleBodySection(
                      view: view,
                      settings: settings,
                      fontFamily: fontFamily,
                      onInternalLink: (String target) {
                        context.push('/article/${_encodeSlug(target)}');
                      },
                      onExternalLink: (Uri uri) =>
                          openExternalLink(context, uri),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.page,
                    ),
                    child: _SourceFooter(view: view),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _encodeSlug(String slug) =>
      slug.startsWith('/') ? slug.substring(1) : slug;

  static MediaStatus _statusOf(List<String> tags) =>
      const TagMapper().map(tags).primaryStatus;

  static MediaType _typeOf(List<String> tags) =>
      const TagMapper().map(tags).mediaType;

  static String _formatDate(DateTime time) {
    final local = time.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '${local.year}-$month-$day';
  }
}

/// 来源与授权：固定展示，不可隐藏（`docs/CONTENT_POLICY.md` 第 2 节）。
class _SourceFooter extends StatelessWidget {
  const _SourceFooter({required this.view});

  final FullArticleView view;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: AppSpacing.xxxl),
        Hairline(),
        const SizedBox(height: AppSpacing.lg),
        Text('来源与授权', style: context.text.subheading),
        const SizedBox(height: AppSpacing.sm),
        Text(
          '本词条文本来自${AppInfo.sourceName}，以 ${view.license} 授权。',
          style: context.text.caption.copyWith(color: colors.inkSecondary),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          AppInfo.licenseNote,
          style: context.text.caption.copyWith(color: colors.inkTertiary),
        ),
        const SizedBox(height: AppSpacing.md),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () =>
                openExternalLink(context, Uri.parse(view.sourceUrl)),
            icon: const Icon(Icons.open_in_new, size: 16),
            label: const Text('查看原文'),
          ),
        ),
      ],
    );
  }
}

class _RestrictedView extends StatelessWidget {
  const _RestrictedView({required this.view});

  final RestrictedArticleView view;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final labels = view.reasons
        .map(_reasonLabel)
        .whereType<String>()
        .toSet()
        .toList(growable: false);
    return ListView(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.page,
        vertical: AppSpacing.xxl,
      ),
      children: <Widget>[
        Text(view.title, style: context.text.title),
        const SizedBox(height: AppSpacing.sm),
        BadgeRow(
          badges: <StatusVisual>[
            StatusVisual(
              label: labels.isEmpty ? '受限内容' : labels.join(' · '),
              icon: Icons.shield_outlined,
              color: colors.danger,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxl),
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: colors.surfaceAlt,
            border: Border.all(color: colors.line),
            borderRadius: AppRadius.borderM,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('本词条含内容警告，应用内不提供正文。', style: context.text.bodySmall),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '当前版本没有解锁入口；如需了解内容，请前往原文站点阅读。',
                style: context.text.caption.copyWith(
                  color: colors.inkSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextButton.icon(
                onPressed: () =>
                    openExternalLink(context, Uri.parse(view.sourceUrl)),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: const Text('前往原文'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String? _reasonLabel(String reason) {
    if (reason == 'adult') return '成人内容';
    if (reason == 'gore') return '血腥内容';
    return null;
  }
}

class _MissingView extends StatelessWidget {
  const _MissingView({required this.view, required this.slug});

  final MissingArticleView view;
  final String slug;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.article_outlined,
      title: view.degraded ? '暂时无法取得这个词条' : '本地索引里没有这个词条',
      hint: view.degraded ? '可能是网络不可用，或这个词条还没有缓存。' : '可以先在探索页搜索标题，或检查同步状态。',
      actionLabel: '打开原文',
      onAction: () => openExternalLink(
        context,
        Uri.parse('https://lostmedia.wikidot.com$slug'),
      ),
    );
  }
}

class _ArticleSkeleton extends StatelessWidget {
  const _ArticleSkeleton();

  @override
  Widget build(BuildContext context) {
    return const SkeletonRows(rows: 4);
  }
}

/// 正文区：目录锚点与脚注查看（P4-03、P4-04）。
class _ArticleBodySection extends StatefulWidget {
  const _ArticleBodySection({
    required this.view,
    required this.settings,
    required this.fontFamily,
    required this.onInternalLink,
    required this.onExternalLink,
  });

  final FullArticleView view;
  final AppSettings settings;
  final ReadingFontFamily fontFamily;
  final ValueChanged<String> onInternalLink;
  final ValueChanged<Uri> onExternalLink;

  @override
  State<_ArticleBodySection> createState() => _ArticleBodySectionState();
}

class _ArticleBodySectionState extends State<_ArticleBodySection> {
  final Map<int, GlobalKey> _headingKeys = <int, GlobalKey>{};
  final List<(int, int, String)> _headings = <(int, int, String)>[];

  @override
  void initState() {
    super.initState();
    _rebuildAnchors();
  }

  @override
  void didUpdateWidget(_ArticleBodySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.view.slug != widget.view.slug ||
        oldWidget.view.blocks.length != widget.view.blocks.length) {
      _rebuildAnchors();
    }
  }

  void _rebuildAnchors() {
    _headingKeys.clear();
    _headings.clear();
    for (var index = 0; index < widget.view.blocks.length; index++) {
      final block = widget.view.blocks[index];
      if (block is HeadingBlock) {
        final text = _plainText(block.inlines);
        if (text.isEmpty) continue;
        _headingKeys[index] = GlobalKey();
        _headings.add((index, block.level, text));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_headings.length > 1)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: TextButton.icon(
                onPressed: _openToc,
                icon: const Icon(Icons.toc_outlined, size: 18),
                label: const Text('目录'),
              ),
            ),
          ),
        ArticleBody(
          blocks: widget.view.blocks,
          fontFamily: widget.fontFamily,
          scale: widget.settings.readingScale.factor,
          lineHeight: widget.settings.readingLineHeight.factor,
          headingKeys: _headingKeys,
          onFootnoteTap: _showFootnote,
          onInternalLink: widget.onInternalLink,
          onExternalLink: widget.onExternalLink,
        ),
      ],
    );
  }

  Future<void> _openToc() async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text('目录', style: sheetContext.text.heading),
            ),
            for (final entry in _headings)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.only(
                  left: AppSpacing.page + (entry.$2 - 1) * AppSpacing.lg,
                  right: AppSpacing.page,
                ),
                title: Text(
                  entry.$3,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => Navigator.of(sheetContext).pop(entry.$1),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final anchor = _headingKeys[picked]?.currentContext;
    if (anchor != null && anchor.mounted) {
      await Scrollable.ensureVisible(
        anchor,
        duration: const Duration(milliseconds: 240),
        alignment: 0.05,
      );
    }
  }

  Future<void> _showFootnote(int index) async {
    FootnotesBlock? block;
    for (final item in widget.view.blocks) {
      if (item is FootnotesBlock) {
        block = item;
        break;
      }
    }
    if (block == null) return;
    FootnoteItem? target;
    for (final item in block.items) {
      if (item.index == index) {
        target = item;
        break;
      }
    }
    if (target == null || !mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.page),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('脚注 $index', style: sheetContext.text.heading),
              const SizedBox(height: AppSpacing.sm),
              Text(
                _plainText(target!.inlines),
                style: sheetContext.text.bodySmall,
              ),
            ],
          ),
        ),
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

/// 分享只包含标题与原文链接，不含正文（CONTENT_POLICY CP-5）。
Future<void> _shareArticle(BuildContext context, ArticleView view) async {
  final url = 'https://lostmedia.wikidot.com${view.slug}';
  await SharePlus.instance.share(
    ShareParams(text: '${view.title}\n$url', subject: view.title),
  );
}
