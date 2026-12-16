/// 词条详情页：原生渲染，不使用 WebView。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../../design_system/app_motion.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/app_pressable.dart';
import '../../design_system/components/app_top_bar.dart';
import '../../design_system/components/badges.dart';
import '../../design_system/components/foundation.dart';
import '../../design_system/components/states.dart';
import '../../design_system/status_visual.dart';
import '../../navigation/routes.dart';
import '../community/official_web_entry.dart';
import '../community/site_link.dart';
import '../community/widgets/user_avatar.dart';
import '../community/widgets/user_mention.dart';
import 'article_controller.dart';
import 'article_renderer.dart';
import 'media/media_loader.dart';

class ArticlePage extends ConsumerStatefulWidget {
  const ArticlePage({super.key, required this.slug});

  final String slug;

  @override
  ConsumerState<ArticlePage> createState() => _ArticlePageState();
}

class _ArticlePageState extends ConsumerState<ArticlePage> {
  final ValueNotifier<double> _scrollOffset = ValueNotifier<double>(0);
  final ValueNotifier<double> _progress = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(analyticsReporterProvider)
          ?.track('article_open', slug: widget.slug);
    });
  }

  @override
  void dispose() {
    _scrollOffset.dispose();
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final article = ref.watch(articleProvider(widget.slug));
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final media = ref.watch(mediaLoaderProvider);
    final bookmarks =
        ref.watch(bookmarksProvider).value ?? const <BookmarkView>[];
    final normalized = widget.slug.startsWith('/')
        ? widget.slug
        : '/${widget.slug}';
    final isBookmarked = bookmarks.any(
      (BookmarkView item) =>
          (item.entry?.slug ?? item.bookmark.slugAtSave) == normalized,
    );

    final view = article.value;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            ValueListenableBuilder<double>(
              valueListenable: _scrollOffset,
              builder: (BuildContext context, double offset, Widget? child) {
                return AppTopBar(
                  title: offset > 140 && view != null ? view.title : '词条',
                  onBack: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go('/home');
                    }
                  },
                  actions: <Widget>[
                    if (view is FullArticleView ||
                        view is RestrictedArticleView)
                      IconButton(
                        tooltip: isBookmarked ? '取消收藏' : '收藏',
                        icon: AnimatedSwitcher(
                          duration: AppMotion.resolve(context, AppMotion.fast),
                          transitionBuilder:
                              (Widget child, Animation<double> animation) {
                                return FadeTransition(
                                  opacity: animation,
                                  child: child,
                                );
                              },
                          child: TweenAnimationBuilder<double>(
                            key: ValueKey<bool>(isBookmarked),
                            tween: Tween<double>(begin: 1.16, end: 1),
                            duration: AppMotion.resolve(
                              context,
                              AppMotion.fast,
                            ),
                            curve: AppMotion.configOf(context).springAnimations
                                ? Curves.easeOutBack
                                : Curves.easeOut,
                            builder: (
                              BuildContext context,
                              double scale,
                              Widget? child,
                            ) => Transform.scale(scale: scale, child: child),
                            child: Icon(
                              isBookmarked
                                  ? Icons.bookmark
                                  : Icons.bookmark_border,
                              color: isBookmarked
                                  ? context.colors.accent
                                  : context.colors.ink,
                            ),
                          ),
                        ),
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
                    PopupMenuButton<String>(
                      tooltip: '更多',
                      icon: const Icon(Icons.more_horiz, size: 22),
                      onSelected: (String value) {
                        if (value == 'draft' && view is FullArticleView) {
                          context.push(
                            AppRoutes.editorPage(
                              slug: view.slug,
                              title: view.title,
                            ),
                          );
                        } else if (value == 'share') {
                          _shareArticle(view!);
                        } else if (value == 'copy') {
                          final uri =
                              'https://lostmedia.wikidot.com${view!.slug}';
                          unawaited(
                            Clipboard.setData(ClipboardData(text: uri))
                                .then((_) {
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('已复制原文链接')),
                                  );
                                }),
                          );
                        } else if (value == 'source' &&
                            view is FullArticleView) {
                          openExternalLink(context, Uri.parse(view.sourceUrl));
                        }
                      },
                      itemBuilder: (BuildContext context) =>
                          <PopupMenuEntry<String>>[
                            if (view is FullArticleView)
                              const PopupMenuItem<String>(
                                value: 'draft',
                                child: Text('本地编辑草稿'),
                              ),
                            if (view is FullArticleView)
                              const PopupMenuItem<String>(
                                value: 'share',
                                child: Text('分享词条'),
                              ),
                            if (view is FullArticleView)
                              const PopupMenuItem<String>(
                                value: 'copy',
                                child: Text('复制原文链接'),
                              ),
                            if (view is FullArticleView)
                              const PopupMenuItem<String>(
                                value: 'source',
                                child: Text('在浏览器中查看原文'),
                              ),
                          ],
                    ),
                  ],
                );
              },
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: AppMotion.resolve(context, AppMotion.normal),
                child: KeyedSubtree(
                  key: ValueKey<String>(_stateKey(article)),
                  child: article.when(
                    loading: () => const _ArticleSkeleton(),
                    error: (Object error, StackTrace stackTrace) => ErrorInline(
                      error: error,
                      onRetry: () => ref
                          .read(articleProvider(widget.slug).notifier)
                          .retry(),
                    ),
                    data: (ArticleView view) => switch (view) {
                      FullArticleView() => _ArticleContentView(
                        view: view,
                        settings: settings,
                        slug: normalized,
                        media: media,
                        scrollOffset: _scrollOffset,
                        progress: _progress,
                      ),
                      RestrictedArticleView() => _RestrictedView(view: view),
                      MissingArticleView() => _MissingView(
                        view: view,
                        slug: normalized,
                        onRetry: () => ref
                            .read(articleProvider(widget.slug).notifier)
                            .retry(),
                      ),
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 只在状态真正变化时切换，避免每次重建都触发淡入。
  static String _stateKey(AsyncValue<ArticleView> article) {
    if (article.isLoading) return 'loading';
    if (article.hasError) return 'error';
    return switch (article.value) {
      FullArticleView() => 'full',
      RestrictedArticleView() => 'restricted',
      MissingArticleView() => 'missing',
      _ => 'empty',
    };
  }
}

class _ArticleContentView extends ConsumerStatefulWidget {
  const _ArticleContentView({
    required this.view,
    required this.settings,
    required this.slug,
    required this.media,
    required this.scrollOffset,
    required this.progress,
  });

  final FullArticleView view;
  final AppSettings settings;
  final String slug;
  final MediaLoader media;

  /// 当前滚动偏移，用于顶栏标题切换。
  final ValueNotifier<double> scrollOffset;

  /// 0–1 阅读进度。
  final ValueNotifier<double> progress;

  @override
  ConsumerState<_ArticleContentView> createState() =>
      _ArticleContentViewState();
}

class _ArticleContentViewState extends ConsumerState<_ArticleContentView>
    with WidgetsBindingObserver {
  late ScrollController _scrollController;
  final GlobalKey<_ArticleBodySectionState> _bodyKey =
      GlobalKey<_ArticleBodySectionState>();

  @override
  void initState() {
    super.initState();
    _scrollController = _createController();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addObserver(this);
    // 缓存命中且有已知变更迹象时，在首帧后静默验证；不阻塞阅读。
    if (widget.view.needsRefresh) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(ref.read(articleProvider(widget.slug).notifier).refresh());
      });
    }
  }

  @override
  void didUpdateWidget(_ArticleContentView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.slug != widget.slug) {
      _savePosition(oldWidget.slug);
      _scrollController.removeListener(_onScroll);
      _scrollController.dispose();
      _scrollController = _createController();
      _scrollController.addListener(_onScroll);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _savePosition(widget.slug);
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    widget.scrollOffset.value = position.pixels;
    widget.progress.value = position.maxScrollExtent <= 0
        ? 0
        : (position.pixels / position.maxScrollExtent).clamp(0.0, 1.0);
  }

  /// 从后台恢复时按新鲜度验证，不强制刷新（避免每次切回都请求）。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    unawaited(ref.read(articleProvider(widget.slug).notifier).refresh());
  }

  /// 从官方编辑页返回后强制验证：用户可能已提交修改，也可能没有；
  /// 无法可靠判断时以一次受控正文请求为准，不用请求失败覆盖缓存。
  Future<void> _afterOfficialPage(Uri uri, String title) async {
    await openOfficialWeb(context, uri, title: title);
    if (!mounted) return;
    await ref.read(articleProvider(widget.slug).notifier).refresh(force: true);
  }

  ScrollController _createController() {
    // 恢复上次的阅读位置：初始偏移由数据引擎的 ScrollPosition 在布局后自动收敛到合法范围。
    final offset =
        ref.read(readingPositionsProvider.notifier).offsetFor(widget.slug) ?? 0;
    return ScrollController(initialScrollOffset: offset);
  }

  void _savePosition(String slug) {
    if (!_scrollController.hasClients) return;
    ref
        .read(readingPositionsProvider.notifier)
        .save(slug, _scrollController.offset);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final view = widget.view;
    final settings = widget.settings;
    final fontFamily = settings.readingFont == ReadingFont.serif
        ? ReadingFontFamily.serif
        : ReadingFontFamily.sans;
    return SelectionArea(
      child: Stack(
        children: <Widget>[
          RefreshIndicator(
            color: colors.accent,
            onRefresh: () => ref
                .read(articleProvider(widget.slug).notifier)
                .refresh(force: true),
            child: NotificationListener<ScrollEndNotification>(
              onNotification: (ScrollEndNotification notification) {
                _savePosition(widget.slug);
                return false;
              },
              child: ListView(
                controller: _scrollController,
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
                          if (_cacheNotice(view) case final String notice)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                AppSpacing.page,
                                0,
                                AppSpacing.page,
                                AppSpacing.md,
                              ),
                              child: Text(
                                notice,
                                style: context.text.caption.copyWith(
                                  color: colors.inkTertiary,
                                ),
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.page,
                            ),
                            child: _ArticleHeader(
                              view: view,
                              colors: colors,
                              hasToc: view.blocks.any(
                                (ContentBlock block) =>
                                    block is HeadingBlock &&
                                    block.level >= 2 &&
                                    block.level <= 4,
                              ),
                              onOpenToc: () => _bodyKey.currentState?.openToc(),
                              onOpenEdit: (Uri uri) =>
                                  _afterOfficialPage(uri, '编辑词条'),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.page,
                            ),
                            child: _ArticleBodySection(
                              key: _bodyKey,
                              view: view,
                              settings: settings,
                              fontFamily: fontFamily,
                              scrollController: _scrollController,
                              media: widget.media,
                              onInternalLink: (String target) =>
                                  openSitePath(context, target),
                              onExternalLink: (Uri uri) =>
                                  openExternalLink(context, uri),
                              onUserTap: (UserInline user) => context.push(
                                AppRoutes.user(
                                  name: user.name,
                                  profileUrl: user.profileUrl,
                                  avatarUrl: user.avatarUrl,
                                ),
                              ),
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
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _ReadingProgress(progress: widget.progress),
          ),
          Positioned(
            right: 16,
            bottom: 20 + MediaQuery.paddingOf(context).bottom,
            child: _BackToTop(
              controller: _scrollController,
              offset: widget.scrollOffset,
            ),
          ),
        ],
      ),
    );
  }

  /// 只有离线或内容可能过期时才提示来源版本，正常联网阅读不打扰。
  static String? _cacheNotice(FullArticleView view) {
    final offline = view.errorCode == 'network_unavailable';
    if (!offline && !view.stale) return null;
    final date = _formatDate(view.fetchedAt);
    return offline ? '当前没有网络连接 · 显示 $date 保存的版本' : '显示 $date 保存的版本，可能不是最新';
  }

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

/// 顶部阅读进度：只占 2px，不遮挡正文与点按。
class _ReadingProgress extends StatelessWidget {
  const _ReadingProgress({required this.progress});

  final ValueNotifier<double> progress;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: progress,
      builder: (BuildContext context, double value, Widget? child) {
        return IgnorePointer(
          child: SizedBox(
            height: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: value <= 0.005 ? 0 : value.clamp(0.0, 1.0),
                child: Container(color: context.colors.accent),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 返回顶部：只在长文滚动后出现，遵守动效配置。
class _BackToTop extends StatelessWidget {
  const _BackToTop({required this.controller, required this.offset});

  final ScrollController controller;
  final ValueNotifier<double> offset;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: offset,
      builder: (BuildContext context, double value, Widget? child) {
        final visible = value > 640;
        final duration = AppMotion.resolve(context, AppMotion.fast);
        return IgnorePointer(
          ignoring: !visible,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: duration,
            child: AnimatedScale(
              scale: visible ? 1 : 0.86,
              duration: duration,
              curve: AppMotion.statusCurve,
              child: Material(
                color: context.colors.surface,
                elevation: 2,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () {
                    if (!controller.hasClients) return;
                    final animate = AppMotion.resolve(
                      context,
                      AppMotion.normal,
                    );
                    if (animate == Duration.zero) {
                      controller.jumpTo(0);
                    } else {
                      controller.animateTo(
                        0,
                        duration: animate,
                        curve: AppMotion.pageCurve,
                      );
                    }
                  },
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Icon(
                      Icons.arrow_upward,
                      size: 20,
                      color: context.colors.ink,
                      semanticLabel: '返回顶部',
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 词条头部：完整标题、状态、作者与常用操作。
///
/// 标题始终使用原站完整标题，不拆分、不缩写；长标题通过排版换行呈现。
/// 作者信息只在这里出现一次，文末只保留来源与授权。
class _ArticleHeader extends StatelessWidget {
  const _ArticleHeader({
    required this.view,
    required this.colors,
    required this.hasToc,
    required this.onOpenToc,
    required this.onOpenEdit,
  });

  final FullArticleView view;
  final AppColors colors;
  final bool hasToc;
  final VoidCallback onOpenToc;
  final ValueChanged<Uri> onOpenEdit;

  @override
  Widget build(BuildContext context) {
    final discussion = _discussionUri();
    final edit = _editUri();
    final metadata = view.metadata;
    final hasCreated =
        metadata.createdByRef != null ||
        (metadata.createdBy?.trim().isNotEmpty ?? false);
    final hasEdited =
        metadata.lastEditedByRef != null ||
        (metadata.lastEditedBy?.trim().isNotEmpty ?? false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: BadgeRow(
            badges: articleBadges(
              status: _ArticleContentViewState._statusOf(view.tags),
              type: _ArticleContentViewState._typeOf(view.tags),
              tags: view.tags,
              colors: colors,
            ),
          ),
        ),
        const SizedBox(height: 9),
        Text(view.title, style: context.text.display),
        if (hasCreated || hasEdited) ...<Widget>[
          const SizedBox(height: 10),
          Column(
            children: <Widget>[
              if (hasCreated)
                _AuthorLine(
                  label: '创建',
                  reference: metadata.createdByRef,
                  name: metadata.createdBy,
                  time: metadata.createdAt,
                ),
              if (hasCreated && hasEdited) const SizedBox(height: 6),
              if (hasEdited)
                _AuthorLine(
                  label: '最近编辑',
                  reference: metadata.lastEditedByRef,
                  name: metadata.lastEditedBy,
                  time: metadata.lastEditedAt,
                ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        if (hasToc || discussion != null || edit != null)
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: colors.line),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: <Widget>[
                if (hasToc)
                  Expanded(
                    child: _HeaderAction(
                      icon: Icons.toc_outlined,
                      label: '目录',
                      onTap: onOpenToc,
                    ),
                  ),
                if (discussion != null)
                  Expanded(
                    child: _HeaderAction(
                      icon: Icons.forum_outlined,
                      label: view.discussionCount == null
                          ? '讨论'
                          : '讨论 ${view.discussionCount}',
                      onTap: () {
                        final threadId = CommunityUrls.parseThreadPath(
                          discussion.path,
                        );
                        if (threadId == null) {
                          openExternalLink(context, discussion);
                          return;
                        }
                        context.push(AppRoutes.forumThread(threadId));
                      },
                    ),
                  ),
                if (edit != null)
                  Expanded(
                    child: _HeaderAction(
                      icon: Icons.edit_outlined,
                      label: '编辑',
                      onTap: () => onOpenEdit(edit),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }

  Uri? _discussionUri() {
    final raw = view.discussionUrl;
    if (raw == null || raw.isEmpty) return null;
    return Uri.tryParse(raw);
  }

  Uri? _editUri() {
    final uri = Uri.tryParse(view.sourceUrl);
    if (uri == null || !uri.hasScheme) return null;
    final path = uri.path.endsWith('/') ? uri.path : '${uri.path}/';
    return uri.replace(path: '${path}edit/true', query: null, fragment: null);
  }
}

/// 作者行：头像 + 可点击用户名 + 时间。
class _AuthorLine extends StatelessWidget {
  const _AuthorLine({
    required this.label,
    required this.reference,
    required this.name,
    required this.time,
  });

  final String label;
  final UserReference? reference;
  final String? name;
  final DateTime? time;

  @override
  Widget build(BuildContext context) {
    final style = context.text.caption.copyWith(
      color: context.colors.inkTertiary,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 54,
            child: Text(
              label,
              style: context.text.micro.copyWith(
                color: context.colors.inkTertiary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (reference != null)
            Flexible(
              child: UserMention(
                user: reference!,
                avatarSize: 22,
                style: context.text.caption.copyWith(
                  color: context.colors.inkSecondary,
                ),
              ),
            )
          else ...<Widget>[
            UserAvatar(
              user: UserReference(
                name: name?.trim() ?? '',
                source: 'article_byline',
              ),
              size: 22,
            ),
            const SizedBox(width: AppSpacing.xs),
            Flexible(
              child: Text(
                name?.trim() ?? '',
                style: style.copyWith(color: context.colors.inkSecondary),
              ),
            ),
          ],
          if (time != null) ...<Widget>[
            const SizedBox(width: AppSpacing.sm),
            Text(_SourceFooter._formatDate(time!), style: style),
          ],
        ],
      ),
    );
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AppPressable(
      onTap: onTap,
      semanticLabel: label,
      child: SizedBox(
        height: 48,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(icon, size: 16, color: colors.inkSecondary),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.caption.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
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

  static String _formatDate(DateTime time) {
    final local = time.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '${local.year}-$month-$day';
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
                '如需了解内容，请前往原文站点阅读。',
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
  const _MissingView({
    required this.view,
    required this.slug,
    required this.onRetry,
  });

  final MissingArticleView view;
  final String slug;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final degraded = view.degraded;
    final budget = view.errorCode == 'budget_exhausted';
    void openSource() => openExternalLink(
      context,
      Uri.parse('https://lostmedia.wikidot.com$slug'),
    );
    return EmptyState(
      icon: budget
          ? Icons.hourglass_disabled_outlined
          : degraded
          ? Icons.cloud_off
          : Icons.article_outlined,
      title: budget
          ? '今日请求已达上限'
          : degraded
          ? '暂时无法取得这个词条'
          : '还没有这个词条',
      hint: budget
          ? '这篇词条尚未保存在本机；已缓存的词条仍可继续阅读。'
          : degraded
          ? (_degradedHint(view.errorCode) ?? '暂时无法取得这个词条，请稍后再试。')
          : '可以在探索页搜索标题，或下拉刷新首页后再试。',
      actionLabel: budget
          ? '网络设置'
          : degraded
          ? '重试'
          : '打开原文',
      onAction: budget
          ? () => context.push(AppRoutes.settings)
          : (degraded ? onRetry : openSource),
      secondaryActionLabel: budget ? '打开原文' : (degraded ? '打开原文' : null),
      onSecondaryAction: budget || degraded ? openSource : null,
    );
  }

  /// 按稳定错误码给出不同提示：离线、超时、连接失败、站点故障各不相同。
  static String? _degradedHint(String? code) => switch (code) {
    'network_unavailable' => '当前没有网络连接，此词条尚未缓存。',
    'timeout' => '连接超时，可能是网络较慢，稍后再试一次。',
    'connection_failed' => '无法连接到站点，请检查网络或稍后再试。',
    'budget_exhausted' => '这篇词条尚未保存在本机；已缓存的词条仍可继续阅读。',
    'parse_failure' => '这篇词条暂时无法显示，请前往原文阅读。',
    final String value when value.startsWith('http_5') => '站点暂时不可用，请稍后再试。',
    _ => null,
  };
}

class _ArticleSkeleton extends StatelessWidget {
  const _ArticleSkeleton();

  @override
  Widget build(BuildContext context) {
    return const SkeletonRows(rows: 4);
  }
}

/// 正文区：目录锚点与脚注双向跳转（P4-03、P4-04）。
class _ArticleBodySection extends StatefulWidget {
  const _ArticleBodySection({
    super.key,
    required this.view,
    required this.settings,
    required this.fontFamily,
    required this.scrollController,
    required this.onInternalLink,
    required this.onExternalLink,
    required this.media,
    this.onUserTap,
  });

  final FullArticleView view;
  final AppSettings settings;
  final ReadingFontFamily fontFamily;
  final ScrollController scrollController;
  final ValueChanged<String> onInternalLink;
  final ValueChanged<Uri> onExternalLink;
  final MediaLoader media;
  final ValueChanged<UserInline>? onUserTap;

  @override
  State<_ArticleBodySection> createState() => _ArticleBodySectionState();
}

class _ArticleBodySectionState extends State<_ArticleBodySection> {
  final Map<int, GlobalKey> _headingKeys = <int, GlobalKey>{};
  final List<(int, int, String)> _headings = <(int, int, String)>[];
  final Map<int, GlobalKey> _footnoteKeys = <int, GlobalKey>{};
  final Map<int, int> _footnoteRefCounts = <int, int>{};
  final Map<int, FootnoteItem> _footnoteItems = <int, FootnoteItem>{};

  /// 刚跳转到的脚注编号；用于高亮与「返回引用」。
  int? _activeFootnote;

  /// 跳转前的阅读位置；同一脚注被多次引用时，以实际点击的那一处的偏移为准。
  double? _referenceOffset;

  @override
  void initState() {
    super.initState();
    _rebuildAnchors();
  }

  @override
  void didUpdateWidget(_ArticleBodySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.view.slug != widget.view.slug) {
      _activeFootnote = null;
      _referenceOffset = null;
    }
    if (oldWidget.view.slug != widget.view.slug ||
        oldWidget.view.contentHash != widget.view.contentHash ||
        oldWidget.view.blocks.length != widget.view.blocks.length) {
      _rebuildAnchors();
    }
  }

  void _rebuildAnchors() {
    _headingKeys.clear();
    _headings.clear();
    _footnoteKeys.clear();
    _footnoteRefCounts.clear();
    _footnoteItems.clear();
    for (var index = 0; index < widget.view.blocks.length; index++) {
      final block = widget.view.blocks[index];
      if (block is HeadingBlock) {
        final text = _plainText(block.inlines);
        if (text.isEmpty) continue;
        _headingKeys[index] = GlobalKey();
        _headings.add((index, block.level, text));
      } else if (block is FootnotesBlock) {
        for (final item in block.items) {
          _footnoteKeys[item.index] = GlobalKey();
          _footnoteItems[item.index] = item;
        }
      }
      if (block is! FootnotesBlock) {
        _countFootnoteRefs(block, _footnoteRefCounts);
      }
    }
  }

  /// 统计正文中每条脚注被引用的次数（含嵌套块，排除脚注区自身）。
  static void _countFootnoteRefs(ContentBlock block, Map<int, int> counts) {
    switch (block) {
      case HeadingBlock(:final inlines):
      case ParagraphBlock(:final inlines):
        _countInlines(inlines, counts);
      case ImageBlock(:final caption):
        _countInlines(caption, counts);
      case ListBlock(:final items):
        for (final item in items) {
          _countInlines(item.inlines, counts);
          for (final child in item.children) {
            _countFootnoteRefs(child, counts);
          }
        }
      case TableBlock(:final rows):
        for (final row in rows) {
          for (final cell in row) {
            _countInlines(cell, counts);
          }
        }
      case QuoteBlock(:final blocks):
      case CollapsibleBlock(:final blocks):
        for (final child in blocks) {
          _countFootnoteRefs(child, counts);
        }
      case TabViewBlock(:final tabs):
        for (final tab in tabs) {
          for (final child in tab.blocks) {
            _countFootnoteRefs(child, counts);
          }
        }
      default:
        break;
    }
  }

  static void _countInlines(List<InlineContent> inlines, Map<int, int> counts) {
    for (final inline in inlines) {
      if (inline is FootnoteRefInline) {
        counts.update(
          inline.index,
          (int value) => value + 1,
          ifAbsent: () => 1,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ArticleBody(
          blocks: widget.view.blocks,
          fontFamily: widget.fontFamily,
          scale: widget.settings.readingScale.factor,
          lineHeight: widget.settings.readingLineHeight.factor,
          topPadding: AppSpacing.md,
          headingKeys: _headingKeys,
          footnoteKeys: _footnoteKeys,
          footnoteRefCounts: _footnoteRefCounts,
          activeFootnote: _activeFootnote,
          onFootnoteTap: _showFootnote,
          onFootnoteReturn: _returnToReference,
          onInternalLink: widget.onInternalLink,
          onExternalLink: widget.onExternalLink,
          onUserTap: widget.onUserTap,
          media: widget.media,
        ),
      ],
    );
  }

  /// 由词条头部触发目录；目录数据在正文状态里维护。
  void openToc() => _openToc();

  Future<void> _openToc() async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      sheetAnimationStyle: AnimationStyle(
        duration: AppMotion.resolve(context, AppMotion.drawer),
        reverseDuration: AppMotion.resolve(context, AppMotion.fast),
      ),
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

  /// 点击脚注引用：先在底部弹层里直接看内容，需要时再去文末定位。
  Future<void> _showFootnote(int index) async {
    final item = _footnoteItems[index];
    if (item == null) {
      _jumpToFootnote(index);
      return;
    }
    final count = _footnoteRefCounts[index] ?? 1;
    final locate = await showFootnoteSheet(
      context,
      index: index,
      item: item,
      referenceCount: count,
      onInternalLink: widget.onInternalLink,
      onExternalLink: widget.onExternalLink,
    );
    if (locate == true && mounted) _jumpToFootnote(index);
  }

  /// 从正文引用跳到脚注，并记住点击时的阅读位置。
  void _jumpToFootnote(int index) {
    final controller = widget.scrollController;
    if (controller.hasClients) {
      _referenceOffset = controller.offset;
    }
    setState(() => _activeFootnote = index);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final anchor = _footnoteKeys[index]?.currentContext;
      if (anchor != null && anchor.mounted) {
        Scrollable.ensureVisible(
          anchor,
          duration: const Duration(milliseconds: 260),
          alignment: 0.02,
        );
      }
    });
  }

  /// 从脚注返回点击引用时的位置（不同引用各自记录，不会串位）。
  void _returnToReference(int index) {
    final offset = _referenceOffset;
    setState(() => _activeFootnote = null);
    final controller = widget.scrollController;
    if (offset == null || !controller.hasClients) return;
    final max = controller.position.maxScrollExtent;
    controller.animateTo(
      offset.clamp(0.0, max),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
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
String articleShareText(ArticleView view) =>
    '${view.title}\nhttps://lostmedia.wikidot.com${view.slug}';

Future<void> _shareArticle(ArticleView view) async {
  await SharePlus.instance.share(
    ShareParams(text: articleShareText(view), subject: view.title),
  );
}

/// 脚注弹层：短脚注自适应高度，长脚注在弹层内滚动。
///
/// 宽度跟随屏幕安全区；最大高度为可用高度的 75%，操作区固定在底部，
/// 不会被长文本或系统大字号挤出屏幕。
Future<bool?> showFootnoteSheet(
  BuildContext context, {
  required int index,
  required FootnoteItem item,
  required int referenceCount,
  required ValueChanged<String> onInternalLink,
  required ValueChanged<Uri> onExternalLink,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    sheetAnimationStyle: AnimationStyle(
      duration: AppMotion.resolve(context, AppMotion.drawer),
      reverseDuration: AppMotion.resolve(context, AppMotion.fast),
    ),
    builder: (BuildContext sheetContext) => FootnoteSheet(
      index: index,
      item: item,
      referenceCount: referenceCount,
      onInternalLink: onInternalLink,
      onExternalLink: onExternalLink,
    ),
  );
}

class FootnoteSheet extends StatelessWidget {
  const FootnoteSheet({
    super.key,
    required this.index,
    required this.item,
    required this.referenceCount,
    required this.onInternalLink,
    required this.onExternalLink,
  });

  final int index;
  final FootnoteItem item;
  final int referenceCount;
  final ValueChanged<String> onInternalLink;
  final ValueChanged<Uri> onExternalLink;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.75;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: double.infinity,
          maxHeight: maxHeight,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.xs,
                AppSpacing.page,
                AppSpacing.xs,
              ),
              child: Text('脚注 $index', style: context.text.subheading),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.page,
                  vertical: AppSpacing.sm,
                ),
                child: ArticleInlineText(
                  inlines: item.displayInlines,
                  style: context.text.bodySmall.copyWith(color: colors.ink),
                  onInternalLink: (String target) {
                    Navigator.of(context).pop();
                    onInternalLink(target);
                  },
                  onExternalLink: (Uri uri) {
                    Navigator.of(context).pop();
                    onExternalLink(uri);
                  },
                ),
              ),
            ),
            if (referenceCount > 1)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.page,
                ),
                child: Text(
                  '正文中引用 $referenceCount 处',
                  style: context.text.micro.copyWith(color: colors.inkTertiary),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.sm,
                AppSpacing.page,
                AppSpacing.md,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, AppSpacing.touchTarget),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('在文末定位'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
