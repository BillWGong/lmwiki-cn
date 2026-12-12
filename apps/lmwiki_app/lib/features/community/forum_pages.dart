/// 原生论坛只读页面：板块列表、板块主题、主题正文。
///
/// 阅读体验与词条一致：同一套设计 tokens、正文块渲染、用户头像与资料入口。
/// 发帖 / 回复 / 编辑不在客户端实现，只提供官方网页入口（B 层）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../bootstrap/app_providers.dart';
import '../../core/app_settings.dart';
import '../../core/link_launcher.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/badges.dart';
import '../../design_system/components/foundation.dart';
import '../../design_system/components/states.dart';
import '../../navigation/routes.dart';
import '../article/article_renderer.dart';
import '../article/media/media_loader.dart';
import 'forum_controllers.dart';
import 'official_web_entry.dart';
import 'widgets/user_mention.dart';

/// 论坛板块列表。
class ForumHomePage extends ConsumerWidget {
  const ForumHomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final forum = ref.watch(forumIndexProvider);
    final offline = ref.watch(networkStatusProvider);
    return Scaffold(
      appBar: AppBar(leading: _BackButton(), title: const Text('论坛')),
      body: forum.when(
        loading: () => const SkeletonRows(rows: 4),
        error: (Object error, StackTrace stackTrace) => ErrorInline(
          error: error,
          onRetry: () => ref.invalidate(forumIndexProvider),
        ),
        data: (ForumIndex index) => RefreshIndicator(
          onRefresh: () => ref.read(forumIndexProvider.notifier).refresh(),
          child: ListView(
            padding: const EdgeInsets.only(bottom: AppSpacing.huge),
            children: <Widget>[
              if (offline) const _OfflineBanner(),
              for (final group in index.groups) ...<Widget>[
                if (group.title.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.page,
                      AppSpacing.xl,
                      AppSpacing.page,
                      AppSpacing.xs,
                    ),
                    child: Text(
                      group.title,
                      style: context.text.caption.copyWith(
                        color: context.colors.inkSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                for (final category in group.categories)
                  _CategoryRow(category: category),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.xl,
                  AppSpacing.page,
                  0,
                ),
                child: Text(
                  '论坛内容来自 Wikidot 公开页面；发帖与回复在官方网页完成。',
                  style: context.text.micro.copyWith(
                    color: context.colors.inkTertiary,
                  ),
                ),
              ),
            ],
          ),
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
          vertical: AppSpacing.md,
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
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  size: 18,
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
    return Scaffold(
      appBar: AppBar(
        leading: _BackButton(),
        title: Text(
          feed.value?.category.title ?? '板块',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: <Widget>[
          IconButton(
            tooltip: '在浏览器中发新主题',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => openOfficialPage(
              context,
              CommunityLinks.newThread(categoryId),
              action: '发起新主题',
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: feed.when(
        loading: () => const SkeletonRows(rows: 4),
        error: (Object error, StackTrace stackTrace) => ErrorInline(
          error: error,
          onRetry: () => ref.invalidate(forumCategoryProvider(args)),
        ),
        data: (ForumCategoryPage data) => RefreshIndicator(
          onRefresh: () =>
              ref.read(forumCategoryProvider(args).notifier).refresh(),
          child: ListView(
            padding: const EdgeInsets.only(bottom: AppSpacing.xl),
            children: <Widget>[
              if (offline) const _OfflineBanner(),
              if (data.category.description.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    AppSpacing.lg,
                    AppSpacing.page,
                    AppSpacing.sm,
                  ),
                  child: Text(
                    data.category.description,
                    style: context.text.caption.copyWith(
                      color: context.colors.inkSecondary,
                    ),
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
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.lg,
                  AppSpacing.page,
                  0,
                ),
                child: Text(
                  '回复与发帖在 Wikidot 官方网页完成，应用内为只读。',
                  style: context.text.micro.copyWith(
                    color: context.colors.inkTertiary,
                  ),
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
          vertical: AppSpacing.md,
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
                    style: context.text.bodySmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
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

/// 主题正文与全部帖子。
class ForumThreadPageView extends ConsumerWidget {
  const ForumThreadPageView({super.key, required this.threadId});

  final int threadId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final thread = ref.watch(forumThreadProvider(threadId));
    final offline = ref.watch(networkStatusProvider);
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final media = ref.watch(mediaLoaderProvider);
    final fontFamily = settings.readingFont == ReadingFont.serif
        ? ReadingFontFamily.serif
        : ReadingFontFamily.sans;

    return Scaffold(
      appBar: AppBar(
        leading: _BackButton(),
        title: const Text('讨论'),
        actions: <Widget>[
          PopupMenuButton<String>(
            tooltip: '更多',
            onSelected: (String value) {
              switch (value) {
                case 'reply':
                  final url = thread.value?.sourceUrl;
                  if (url != null) {
                    openOfficialPage(context, Uri.parse(url), action: '回复');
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
            itemBuilder: (BuildContext context) =>
                const <PopupMenuEntry<String>>[
                  PopupMenuItem<String>(value: 'reply', child: Text('在浏览器中回复')),
                  PopupMenuItem<String>(value: 'rules', child: Text('站规')),
                  PopupMenuItem<String>(value: 'staff', child: Text('联系站务')),
                ],
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: thread.when(
        loading: () => const SkeletonRows(rows: 4),
        error: (Object error, StackTrace stackTrace) => ErrorInline(
          error: error,
          onRetry: () => ref.invalidate(forumThreadProvider(threadId)),
        ),
        data: (ForumThread data) => RefreshIndicator(
          onRefresh: () =>
              ref.read(forumThreadProvider(threadId).notifier).refresh(),
          child: ListView(
            padding: const EdgeInsets.only(bottom: AppSpacing.huge),
            children: <Widget>[
              if (offline) const _OfflineBanner(),
              _ThreadHeader(thread: data),
              for (final post in _flatten(data.posts))
                _PostView(
                  post: post,
                  thread: data,
                  settings: settings,
                  fontFamily: fontFamily,
                  media: media,
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.lg,
                  AppSpacing.page,
                  0,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => openOfficialPage(
                      context,
                      Uri.parse(data.sourceUrl),
                      action: '回复',
                    ),
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: const Text('在浏览器中回复'),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.sm,
                  AppSpacing.page,
                  0,
                ),
                child: Text(
                  '应用内为只读；浏览器中的登录状态不会同步到本应用。',
                  style: context.text.micro.copyWith(
                    color: context.colors.inkTertiary,
                  ),
                ),
              ),
            ],
          ),
        ),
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
        AppSpacing.lg,
        AppSpacing.page,
        AppSpacing.md,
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
          Text(thread.title, style: context.text.heading),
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
          const Hairline(),
        ],
      ),
    );
  }
}

class _PostView extends StatelessWidget {
  const _PostView({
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
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.page + depth * 12,
        AppSpacing.md,
        AppSpacing.page,
        0,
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
                    avatarSize: 24,
                    style: context.text.caption,
                  ),
                )
              else
                const Spacer(),
              if (data.createdAt != null)
                Text(
                  _shortTime(data.createdAt!),
                  style: context.text.micro.copyWith(
                    color: context.colors.inkTertiary,
                  ),
                ),
            ],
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
          const SizedBox(height: AppSpacing.sm),
          ArticleBody(
            blocks: data.blocks,
            fontFamily: fontFamily,
            scale: settings.readingScale.factor,
            lineHeight: settings.readingLineHeight.factor,
            media: media,
            onInternalLink: (String target) => _openSiteLink(context, target),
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
          const Hairline(),
        ],
      ),
    );
  }
}

/// 帖内站内链接：论坛链接进原生页，其余按词条打开。
void _openSiteLink(BuildContext context, String href) {
  final uri = Uri.tryParse(href);
  final path = uri?.path ?? href;
  final threadId = CommunityUrls.parseThreadPath(path);
  if (threadId != null) {
    context.push(AppRoutes.forumThread(threadId));
    return;
  }
  final category = CommunityUrls.parseCategoryPath(path);
  if (category != null) {
    context.push(AppRoutes.forumCategory(category.id, page: category.page));
    return;
  }
  if (path.startsWith('/')) {
    context.push(AppRoutes.article(path));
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

class _BackButton extends StatelessWidget {
  const _BackButton();

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: '返回',
      icon: const Icon(Icons.arrow_back),
      onPressed: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(AppRoutes.home);
        }
      },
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
