/// 原生论坛只读页面：板块列表、板块主题、主题正文。
///
/// 阅读体验与词条一致：同一套设计 tokens、正文块渲染、用户头像与资料入口。
/// 发帖 / 回复 / 编辑不在客户端实现，只提供官方网页入口（B 层）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../app/app_errors.dart';
import '../../bootstrap/app_providers.dart';
import '../../core/app_settings.dart';
import '../../core/link_launcher.dart';
import '../../core/time_labels.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/app_detail_scaffold.dart';
import '../../design_system/components/app_top_bar.dart';
import '../../design_system/components/badges.dart';
import '../../design_system/components/states.dart';
import '../../navigation/routes.dart';
import '../article/article_renderer.dart';
import '../article/media/media_loader.dart';
import 'forum_controllers.dart';
import 'official_web_entry.dart';
import 'site_link.dart';
import 'widgets/user_mention.dart';

/// 论坛板块列表（无页面外壳，供一级社区入口与独立路由复用）。
class ForumHomeBody extends ConsumerWidget {
  const ForumHomeBody({
    super.key,
    this.padding = const EdgeInsets.only(bottom: 24),
  });

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final forum = ref.watch(forumIndexProvider);
    final offline = ref.watch(networkStatusProvider);
    return forum.when(
      loading: () => const SkeletonRows(rows: 4),
      error: (Object error, StackTrace stackTrace) => isBudgetExhausted(error)
          ? EmptyState(
              icon: Icons.hourglass_disabled_outlined,
              title: '今日请求已达上限',
              hint: '论坛内容需要联网，明天再试；已缓存的词条仍可阅读。',
              actionLabel: '网络设置',
              onAction: () => context.push(AppRoutes.settings),
            )
          : ErrorInline(
              error: error,
              onRetry: () => ref.invalidate(forumIndexProvider),
            ),
      data: (ForumIndex index) => RefreshIndicator(
        color: context.colors.accent,
        onRefresh: () => ref.read(forumIndexProvider.notifier).refresh(),
        child: ListView(
          key: const PageStorageKey<String>('forum-home'),
          padding: padding,
          children: <Widget>[
            if (offline) const _OfflineBanner(),
            const SizedBox(height: AppSpacing.sm),
            for (final group in index.groups) ...<Widget>[
              if (group.title.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    AppSpacing.lg,
                    AppSpacing.page,
                    AppSpacing.xs,
                  ),
                  child: Text(
                    group.title,
                    style: context.text.micro.copyWith(
                      color: context.colors.inkSecondary,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              for (final category in group.categories)
                _CategoryRow(category: category),
            ],
          ],
        ),
      ),
    );
  }
}

/// 论坛板块列表（独立路由）。
class ForumHomePage extends ConsumerWidget {
  const ForumHomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            AppTopBar(
              title: '论坛',
              onBack: () => context.canPop()
                  ? context.pop()
                  : context.go(AppRoutes.activity),
            ),
            const Expanded(child: ForumHomeBody()),
          ],
        ),
      ),
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.md,
        AppSpacing.page,
        0,
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.cloud_off, size: 16, color: context.colors.inkTertiary),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              '当前离线，显示上次加载的内容。',
              style: context.text.micro.copyWith(
                color: context.colors.inkTertiary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.category});

  final ForumCategory category;

  @override
  Widget build(BuildContext context) {
    final lastPost = category.lastPostBy;
    return InkWell(
      onTap: () => context.push(AppRoutes.forumCategory(category.id)),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.row,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    category.title,
                    style: context.text.bodySmall.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  size: 16,
                  color: context.colors.inkTertiary,
                ),
              ],
            ),
            if (category.description.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.xxs),
              Text(
                category.description,
                style: context.text.caption.copyWith(
                  color: context.colors.inkSecondary,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: <Widget>[
                Text(
                  '${category.threadCount} 主题 · ${category.postCount} 帖',
                  style: context.text.micro.copyWith(
                    color: context.colors.inkTertiary,
                  ),
                ),
                if (lastPost != null) ...<Widget>[
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(
                    child: UserMention(
                      user: lastPost,
                      avatarSize: 16,
                      suffix: category.lastPostAt == null
                          ? null
                          : _shortTime(category.lastPostAt!),
                      style: context.text.micro,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 板块主题列表。
class ForumCategoryPageView extends ConsumerWidget {
  const ForumCategoryPageView({
    super.key,
    required this.categoryId,
    required this.page,
  });

  final int categoryId;
  final int page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final args = (id: categoryId, page: page);
    final feed = ref.watch(forumCategoryProvider(args));
    final offline = ref.watch(networkStatusProvider);
    return AppDetailScaffold(
      title: '板块',
      actions: <Widget>[
        IconButton(
          tooltip: '在官方网页发新主题',
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => openOfficialWeb(
            context,
            CommunityLinks.newThread(categoryId),
            title: '发起新主题',
          ),
        ),
      ],
      child: feed.when(
        loading: () => const SkeletonRows(rows: 4),
        error: (Object error, StackTrace stackTrace) => isBudgetExhausted(error)
            ? EmptyState(
                icon: Icons.hourglass_disabled_outlined,
                title: '今日请求已达上限',
                hint: '这个板块需要联网加载，明天再试。',
                actionLabel: '网络设置',
                onAction: () => context.push(AppRoutes.settings),
              )
            : ErrorInline(
                error: error,
                onRetry: () => ref.invalidate(forumCategoryProvider(args)),
              ),
        data: (ForumCategoryPage data) => RefreshIndicator(
          color: context.colors.accent,
          onRefresh: () =>
              ref.read(forumCategoryProvider(args).notifier).refresh(),
          child: ListView(
            key: PageStorageKey<String>('forum-category-$categoryId-$page'),
            padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
            children: <Widget>[
              if (offline) const _OfflineBanner(),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  14,
                  AppSpacing.page,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      data.category.title,
                      style: context.text.title.copyWith(
                        fontSize: 22,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (data.category.description.isNotEmpty) ...<Widget>[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        data.category.description,
                        style: context.text.caption.copyWith(
                          color: context.colors.inkSecondary,
                          height: 1.6,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '${data.category.threadCount} 主题 · ${data.category.postCount} 帖',
                      style: context.text.micro.copyWith(
                        color: context.colors.inkTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              for (final thread in data.threads) _ThreadRow(thread: thread),
              if (data.totalPages > 1)
                _Pager(
                  page: data.pageIndex,
                  total: data.totalPages,
                  onChanged: (int next) => context.pushReplacement(
                    AppRoutes.forumCategory(categoryId, page: next),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThreadRow extends StatelessWidget {
  const _ThreadRow({required this.thread});

  final ForumThreadSummary thread;

  @override
  Widget build(BuildContext context) {
    final author = thread.lastPostBy ?? thread.startedBy;
    final authorTime = thread.lastPostBy != null
        ? thread.lastPostAt
        : thread.startedAt;
    return InkWell(
      onTap: () => context.push(AppRoutes.forumThread(thread.id)),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.row,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (thread.pinned) ...<Widget>[
                  const TagBadge(label: '置顶'),
                  const SizedBox(width: AppSpacing.xs),
                ],
                Expanded(
                  child: Text(
                    thread.displayTitle,
                    style: context.text.bodySmall.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  '${thread.postCount} 帖',
                  style: context.text.micro.copyWith(
                    color: context.colors.inkTertiary,
                  ),
                ),
              ],
            ),
            if (thread.summary.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.xxs),
              Text(
                thread.summary,
                style: context.text.caption.copyWith(
                  color: context.colors.inkSecondary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: <Widget>[
                if (author != null)
                  Flexible(
                    child: UserMention(
                      user: author,
                      avatarSize: 16,
                      suffix: authorTime == null
                          ? null
                          : _shortTime(authorTime),
                      style: context.text.micro,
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

class _ThreadReplyBar extends StatelessWidget {
  const _ThreadReplyBar({required this.sourceUrl});

  final String sourceUrl;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: context.colors.paper,
          border: Border(top: BorderSide(color: context.colors.line)),
        ),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.sm,
          AppSpacing.page,
          AppSpacing.sm,
        ),
        child: OutlinedButton.icon(
          onPressed: () =>
              openOfficialWeb(context, Uri.parse(sourceUrl), title: '回复'),
          icon: const Icon(Icons.open_in_new, size: 15),
          label: const Text('在官方网页回复'),
        ),
      ),
    );
  }
}

/// 主题正文与全部帖子。
class ForumThreadPageView extends ConsumerStatefulWidget {
  const ForumThreadPageView({
    super.key,
    required this.threadId,
    this.anchorPostId,
  });

  final int threadId;

  /// `#post-123` 定位：从词条讨论、动态或搜索结果跳转时滚动到该帖。
  final int? anchorPostId;

  @override
  ConsumerState<ForumThreadPageView> createState() =>
      _ForumThreadPageViewState();
}

class _ForumThreadPageViewState extends ConsumerState<ForumThreadPageView> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _anchorKey = GlobalKey();
  bool _anchorScheduled = false;

  @override
  void didUpdateWidget(ForumThreadPageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.threadId != widget.threadId ||
        oldWidget.anchorPostId != widget.anchorPostId) {
      _anchorScheduled = false;
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scheduleAnchorScroll() {
    if (_anchorScheduled || widget.anchorPostId == null) return;
    _anchorScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _anchorKey.currentContext;
      if (target == null) return;
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 240),
        alignment: 0.05,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final thread = ref.watch(forumThreadProvider(widget.threadId));
    final offline = ref.watch(networkStatusProvider);
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final media = ref.watch(mediaLoaderProvider);
    final fontFamily = settings.readingFont == ReadingFont.serif
        ? ReadingFontFamily.serif
        : ReadingFontFamily.sans;

    return AppDetailScaffold(
      title: '主题',
      bottomBar:
          thread.value?.sourceUrl == null ||
              (thread.value?.posts.isEmpty ?? false)
          ? null
          : _ThreadReplyBar(sourceUrl: thread.value!.sourceUrl),
      actions: <Widget>[
        PopupMenuButton<String>(
          tooltip: '更多',
          icon: const Icon(Icons.more_horiz, size: 22),
          onSelected: (String value) {
            switch (value) {
              case 'reply':
                final url = thread.value?.sourceUrl;
                if (url != null) {
                  openOfficialWeb(context, Uri.parse(url), title: '回复');
                }
                break;
              case 'rules':
                openExternalLink(context, CommunityLinks.siteRules());
                break;
              case 'staff':
                openExternalLink(context, CommunityLinks.staff());
                break;
            }
          },
          itemBuilder: (BuildContext context) => const <PopupMenuEntry<String>>[
            PopupMenuItem<String>(value: 'reply', child: Text('在官方网页回复')),
            PopupMenuItem<String>(value: 'rules', child: Text('站规')),
            PopupMenuItem<String>(value: 'staff', child: Text('联系站务')),
          ],
        ),
      ],
      child: thread.when(
        loading: () => const SkeletonRows(rows: 4),
        error: (Object error, StackTrace stackTrace) => isBudgetExhausted(error)
            ? EmptyState(
                icon: Icons.hourglass_disabled_outlined,
                title: '今日请求已达上限',
                hint: '主题内容需要联网加载，明天再试。',
                actionLabel: '网络设置',
                onAction: () => context.push(AppRoutes.settings),
              )
            : ErrorInline(
                error: error,
                onRetry: () =>
                    ref.invalidate(forumThreadProvider(widget.threadId)),
              ),
        data: (ForumThread data) {
          if (data.posts.isEmpty) {
            return EmptyState(
              icon: Icons.forum_outlined,
              title: '暂无讨论',
              hint: '这个主题还没有回复。',
              actionLabel: '发起讨论',
              onAction: () => openOfficialWeb(
                context,
                Uri.parse(data.sourceUrl),
                title: '发起讨论',
              ),
            );
          }
          _scheduleAnchorScroll();
          return RefreshIndicator(
            color: context.colors.accent,
            onRefresh: () => ref
                .read(forumThreadProvider(widget.threadId).notifier)
                .refresh(),
            child: ListView(
              controller: _scrollController,
              key: PageStorageKey<String>('forum-thread-${widget.threadId}'),
              padding: const EdgeInsets.only(bottom: AppSpacing.huge),
              children: <Widget>[
                if (offline) const _OfflineBanner(),
                _ThreadHeader(thread: data),
                for (final post in _flatten(data.posts))
                  _PostView(
                    key: post.post.id == widget.anchorPostId
                        ? _anchorKey
                        : null,
                    post: post,
                    thread: data,
                    settings: settings,
                    fontFamily: fontFamily,
                    media: media,
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// 深度优先展开；超过 5 层的层级由 [_PostView] 标注。
  static List<({ForumPost post, int depth})> _flatten(List<ForumPost> posts) {
    final result = <({ForumPost post, int depth})>[];
    void walk(ForumPost post, int depth) {
      result.add((post: post, depth: depth));
      for (final child in post.children) {
        walk(child, depth + 1);
      }
    }

    for (final post in posts) {
      walk(post, post.depth);
    }
    return result;
  }
}

class _ThreadHeader extends StatelessWidget {
  const _ThreadHeader({required this.thread});

  final ForumThread thread;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        14,
        AppSpacing.page,
        AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (thread.categoryTitle != null)
            InkWell(
              onTap: thread.categoryId == null
                  ? null
                  : () => context.push(
                      AppRoutes.forumCategory(thread.categoryId!),
                    ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  thread.categoryTitle!,
                  style: context.text.micro.copyWith(
                    color: context.colors.accent,
                  ),
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            thread.title,
            style: context.text.title.copyWith(
              fontSize: 22,
              height: 1.35,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (thread.summary.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              thread.summary,
              style: context.text.caption.copyWith(
                color: context.colors.inkSecondary,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: <Widget>[
              if (thread.startedBy != null) ...<Widget>[
                UserMention(
                  user: thread.startedBy!,
                  avatarSize: 18,
                  style: context.text.micro,
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
              Text(
                '${thread.postCount} 篇',
                style: context.text.micro.copyWith(
                  color: context.colors.inkTertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
        ],
      ),
    );
  }
}

class _PostView extends StatelessWidget {
  const _PostView({
    super.key,
    required this.post,
    required this.thread,
    required this.settings,
    required this.fontFamily,
    required this.media,
  });

  final ({ForumPost post, int depth}) post;
  final ForumThread thread;
  final AppSettings settings;
  final ReadingFontFamily fontFamily;
  final MediaLoader media;

  @override
  Widget build(BuildContext context) {
    final data = post.post;
    final depth = post.depth.clamp(0, 5);
    final showTitle =
        data.title.trim().isNotEmpty &&
        data.title.trim() != thread.title.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Divider(height: 1, color: context.colors.line),
        Container(
          margin: EdgeInsets.only(
            left: depth == 0 ? 0 : AppSpacing.page + (depth - 1) * 12,
          ),
          padding: EdgeInsets.fromLTRB(
            depth == 0 ? AppSpacing.page : 10,
            AppSpacing.row,
            AppSpacing.page,
            0,
          ),
          decoration: depth == 0
              ? null
              : BoxDecoration(
                  border: Border(
                    left: BorderSide(color: context.colors.line, width: 1.5),
                  ),
                ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  if (data.author != null)
                    Expanded(
                      child: UserMention(
                        user: data.author!,
                        avatarSize: 20,
                        style: context.text.caption,
                      ),
                    )
                  else
                    const Spacer(),
                  if (data.createdAt != null)
                    Text(
                      formatForumTime(data.createdAt!),
                      style: context.text.micro.copyWith(
                        color: context.colors.inkTertiary,
                      ),
                    ),
                ],
              ),
              if (data.parentId != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xxs),
                  child: Text(
                    '回复 #${data.parentId}',
                    style: context.text.micro.copyWith(
                      color: context.colors.inkTertiary,
                    ),
                  ),
                ),
              if (post.depth > 5)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xxs),
                  child: Text(
                    '层级过深，已按同一层展示。',
                    style: context.text.micro.copyWith(
                      color: context.colors.inkTertiary,
                    ),
                  ),
                ),
              if (showTitle) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  data.title.trim(),
                  style: context.text.bodySmall.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.xs),
              ArticleBody(
                blocks: data.blocks,
                fontFamily: fontFamily,
                scale: settings.readingScale.factor,
                lineHeight: settings.readingLineHeight.factor,
                media: media,
                topPadding: AppSpacing.xs,
                onInternalLink: (String target) =>
                    openSitePath(context, target),
                onExternalLink: (Uri uri) => openExternalLink(context, uri),
                onUserTap: (UserInline user) => context.push(
                  AppRoutes.user(
                    name: user.name,
                    profileUrl: user.profileUrl,
                    avatarUrl: user.avatarUrl,
                  ),
                ),
              ),
              if (data.editedNote != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Text(
                    data.editedNote!,
                    style: context.text.micro.copyWith(
                      color: context.colors.inkTertiary,
                    ),
                  ),
                ),
              const SizedBox(height: AppSpacing.md),
            ],
          ),
        ),
      ],
    );
  }
}

class _Pager extends StatelessWidget {
  const _Pager({
    required this.page,
    required this.total,
    required this.onChanged,
  });

  final int page;
  final int total;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.page,
        vertical: AppSpacing.md,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          IconButton(
            tooltip: '上一页',
            onPressed: page > 1 ? () => onChanged(page - 1) : null,
            icon: const Icon(Icons.chevron_left),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Text(
              '第 $page / $total 页',
              style: context.text.caption.copyWith(
                color: context.colors.inkSecondary,
              ),
            ),
          ),
          IconButton(
            tooltip: '下一页',
            onPressed: page < total ? () => onChanged(page + 1) : null,
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }
}

String _shortTime(DateTime time) {
  final local = time.toLocal();
  final now = DateTime.now();
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  if (local.year == now.year) return '$month-$day';
  return '${local.year}-$month-$day';
}
