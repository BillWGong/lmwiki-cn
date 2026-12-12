/// 首页：Direction C+ 的内容优先布局。
///
/// 数据全部来自本地索引与公开首页模块；不制造推荐数据，不伪造封面。
/// 词条标题完整保留，长标题自然换行。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../bootstrap/app_providers.dart';
import '../../core/sync_status.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/foundation.dart';
import '../../design_system/components/states.dart';
import '../../design_system/status_visual.dart';
import '../../navigation/routes.dart';
import '../community/site_link.dart';
import '../community/widgets/user_avatar.dart';
import 'home_controller.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bootstrap = ref.watch(bootstrapProvider);
    final sync = ref.watch(syncStatusProvider);
    final hasIndex = sync.value?.hasIndex ?? false;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: bootstrap.when(
          loading: () => const _InitializingView(),
          error: (Object error, StackTrace stackTrace) => ErrorInline(
            error: error,
            onRetry: () => ref.read(bootstrapProvider.notifier).retry(),
          ),
          data: (_) => sync.when(
            loading: () => const _HomeSkeleton(),
            error: (Object error, StackTrace stackTrace) => ErrorInline(
              error: error,
              onRetry: () => ref.invalidate(syncStatusProvider),
            ),
            data: (SyncStatus status) => RefreshIndicator(
              color: context.colors.accent,
              onRefresh: () async {
                await ref
                    .read(syncStatusProvider.notifier)
                    .syncNow(incremental: true);
                await ref.read(homeFeedProvider.notifier).refresh();
              },
              child: ListView(
                key: const PageStorageKey<String>('home'),
                padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
                children: <Widget>[
                  _HomeHeader(
                    onSearch: () => context.go(AppRoutes.exploreSearch()),
                    onRandom: hasIndex
                        ? () async {
                            final repository = await ref.read(
                              repositoryProvider.future,
                            );
                            final entry = repository.randomArticle();
                            if (entry == null || !context.mounted) return;
                            context.push(AppRoutes.article(entry.slug));
                          }
                        : null,
                  ),
                  _SyncHint(status: status),
                  const _HomeFeedSection(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.onSearch, required this.onRandom});

  final VoidCallback onSearch;
  final VoidCallback? onRandom;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.page,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border.all(color: colors.ink),
                ),
                child: Text(
                  'LM',
                  style: context.text.micro.copyWith(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w600,
                    fontSize: 9,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'LMWiki CN',
                style: context.text.subheading.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Padding(
            padding: const EdgeInsets.only(left: 34),
            child: Text(
              '失传媒体中文维基 · 非官方客户端',
              style: context.text.micro.copyWith(color: colors.inkTertiary),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Semantics(
            button: true,
            label: '搜索词条、标签或正文',
            excludeSemantics: true,
            child: InkWell(
              onTap: onSearch,
              borderRadius: AppRadius.borderM,
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                ),
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border.all(color: colors.line),
                  borderRadius: AppRadius.borderM,
                ),
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.search,
                      size: 20,
                      color: colors.inkTertiary,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        '搜索词条、标签或别名',
                        style: context.text.bodySmall.copyWith(
                          color: colors.inkTertiary,
                        ),
                      ),
                    ),
                    Text(
                      '搜索',
                      style: context.text.caption.copyWith(
                        color: colors.accent,
                        fontWeight: FontWeight.w600,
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
  }
}

class _InitializingView extends StatelessWidget {
  const _InitializingView();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SizedBox(height: AppSpacing.xxl),
          Text('正在准备内容目录', style: context.text.heading),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '首次使用需要同步一次词条目录，之后可以搜索标题与标签，打开过的词条可离线阅读。',
            style: context.text.bodySmall.copyWith(
              color: context.colors.inkSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          const SkeletonRows(rows: 2),
        ],
      ),
    );
  }
}

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
      children: const <Widget>[
        SizedBox(height: AppSpacing.lg),
        SkeletonRows(rows: 5),
      ],
    );
  }
}

class _SyncHint extends ConsumerWidget {
  const _SyncHint({required this.status});

  final SyncStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (status.error != null) {
      return ErrorInline(
        error: status.error!,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.md,
          AppSpacing.page,
          0,
        ),
        onRetry: () => ref.read(syncStatusProvider.notifier).syncNow(),
      );
    }
    if (!status.hasIndex && !status.busy) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.lg,
          AppSpacing.page,
          0,
        ),
        child: _FirstRun(onStart: () => ref.read(syncStatusProvider.notifier).syncNow()),
      );
    }
    if (status.busy) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.md,
          AppSpacing.page,
          0,
        ),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 1.5,
                color: context.colors.accent,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              '正在同步词条目录…',
              style: context.text.caption.copyWith(
                color: context.colors.inkSecondary,
              ),
            ),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

class _FirstRun extends StatelessWidget {
  const _FirstRun({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('还没有词条目录', style: context.text.subheading),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '同步一次后即可搜索标题与标签；打开过的词条会保存在本机，方便离线阅读。',
          style: context.text.bodySmall.copyWith(
            color: context.colors.inkSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton(onPressed: onStart, child: const Text('开始同步')),
      ],
    );
  }
}

class _HomeFeedSection extends ConsumerWidget {
  const _HomeFeedSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(homeFeedProvider);
    return feed.when(
      loading: () => const Padding(
        padding: EdgeInsets.only(top: AppSpacing.lg),
        child: SkeletonRows(rows: 3),
      ),
      error: (Object error, StackTrace stackTrace) => ErrorInline(
        error: error,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.lg,
          AppSpacing.page,
          0,
        ),
        onRetry: () => ref.invalidate(homeFeedProvider),
      ),
      data: (HomeSnapshot? snapshot) => snapshot == null
          ? const _FeedUnavailable()
          : _HomeModules(snapshot: snapshot),
    );
  }
}

class _FeedUnavailable extends StatelessWidget {
  const _FeedUnavailable();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        EmptyState(
          icon: Icons.cloud_off,
          title: '暂时没有可显示的站点动态',
          hint: '联网后下拉刷新即可。',
          actionLabel: '查看已缓存词条',
          onAction: () => context.go(AppRoutes.bookmarksTab('cached')),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
          child: _RandomRow(),
        ),
      ],
    );
  }
}

class _HomeModules extends ConsumerStatefulWidget {
  const _HomeModules({required this.snapshot});

  final HomeSnapshot snapshot;

  @override
  ConsumerState<_HomeModules> createState() => _HomeModulesState();
}

class _HomeModulesState extends ConsumerState<_HomeModules> {
  bool _allNotices = false;

  String? _moreLabel(int total) => total > 5 ? '更多' : null;

  void _openActivity(String category) =>
      context.go(AppRoutes.activityCategory(category));

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.snapshot;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (snapshot.found.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          _LeadStory(entry: snapshot.found.first),
          for (final entry in snapshot.found.skip(1).take(2))
            _FoundLine(entry: entry),
          if (snapshot.found.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.xxs,
                AppSpacing.page,
                0,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => _openActivity('found'),
                  child: Text('更多发现 ${snapshot.found.length - 1}'),
                ),
              ),
            ),
        ],
        if (snapshot.recentCreated.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.xl),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: SectionHeader(
              title: '最近创建',
              trailingLabel: _moreLabel(snapshot.recentCreated.length),
              trailingSemanticLabel: '在动态中查看全部最近创建',
              onTrailingTap: () => _openActivity('created'),
            ),
          ),
          for (final entry in snapshot.recentCreated.take(5))
            _CreatedRow(entry: entry),
        ],
        if (snapshot.recentEdits.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.xl),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: SectionHeader(
              title: '最近编辑',
              trailingLabel: _moreLabel(snapshot.recentEdits.length),
              trailingSemanticLabel: '在动态中查看全部最近编辑',
              onTrailingTap: () => _openActivity('edits'),
            ),
          ),
          for (final entry in snapshot.recentEdits.take(5))
            _EditRow(entry: entry),
        ],
        if (snapshot.notices.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.xl),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: SectionHeader(
              title: '全站通告',
              trailingLabel: snapshot.notices.length > 2
                  ? (_allNotices ? '收起' : '展开')
                  : null,
              trailingSemanticLabel: '展开或收起全站通告',
              trailingChevron: false,
              onTrailingTap: () => setState(() => _allNotices = !_allNotices),
            ),
          ),
          for (final notice
              in _allNotices ? snapshot.notices : snapshot.notices.take(2))
            _NoticeRow(notice: notice),
        ],
        const SizedBox(height: AppSpacing.xl),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
          child: _RandomRow(),
        ),
        if (!snapshot.stats.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.xxl,
              AppSpacing.page,
              0,
            ),
            child: Text(
              <String>[
                if (snapshot.stats.totalArticles != null)
                  '${snapshot.stats.totalArticles} 词条',
                if (snapshot.stats.weeklyCreated != null)
                  '${snapshot.stats.weeklyCreated} 本周新增',
                if (snapshot.stats.workingArticles != null)
                  '${snapshot.stats.workingArticles} 编写中',
              ].join(' · '),
              style: context.text.micro.copyWith(
                color: context.colors.inkTertiary,
              ),
            ),
          ),
      ],
    );
  }
}

class _LeadStory extends StatelessWidget {
  const _LeadStory({required this.entry});

  final HomeFoundEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final phrase = entry.phrase.isEmpty ? '发现' : entry.phrase;
    final meta = <String>[
      if (entry.dateLabel != null) entry.dateLabel!,
      if (entry.actors.isNotEmpty) '由 ${entry.actors.join('、')} $phrase',
    ].join(' · ');
    return Semantics(
      button: true,
      label: '${entry.title}，最新发现',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => context.push(AppRoutes.article(entry.slug)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.md,
            AppSpacing.page,
            AppSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: colors.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    '最新发现',
                    style: context.text.micro.copyWith(
                      color: colors.accent,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.4,
                    ),
                  ),
                  if (entry.dateLabel != null) ...<Widget>[
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      entry.dateLabel!,
                      style: context.text.micro.copyWith(
                        color: colors.inkTertiary,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(entry.title, style: context.text.title),
              if (meta.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  meta,
                  style: context.text.caption.copyWith(
                    color: colors.inkSecondary,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Row(
                children: <Widget>[
                  Text(
                    '阅读词条',
                    style: context.text.caption.copyWith(
                      color: colors.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xxs),
                  Icon(Icons.arrow_forward, size: 15, color: colors.accent),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FoundLine extends StatelessWidget {
  const _FoundLine({required this.entry});

  final HomeFoundEntry entry;

  @override
  Widget build(BuildContext context) {
    final phrase = entry.phrase.isEmpty ? '发现' : entry.phrase;
    final meta = <String>[
      if (entry.dateLabel != null) entry.dateLabel!,
      if (entry.actors.isNotEmpty) '由 ${entry.actors.join('、')} $phrase',
    ].join(' · ');
    return InkWell(
      onTap: () => context.push(AppRoutes.article(entry.slug)),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(entry.title, style: context.text.bodySmall),
            if (meta.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.xxs),
              Text(
                meta,
                style: context.text.micro.copyWith(
                  color: context.colors.inkTertiary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CreatedRow extends StatelessWidget {
  const _CreatedRow({required this.entry});

  final HomeRecentCreated entry;

  @override
  Widget build(BuildContext context) {
    final mapped = const TagMapper().map(entry.tags);
    final badges = articleBadges(
      status: mapped.primaryStatus,
      type: mapped.mediaType,
      tags: entry.tags,
      colors: context.colors,
    ).take(2).toList(growable: false);
    return InkWell(
      onTap: () => context.push(AppRoutes.article(entry.slug)),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (badges.isNotEmpty) ...<Widget>[
              Wrap(
                spacing: AppSpacing.sm,
                children: <Widget>[
                  for (final badge in badges) _MiniBadge(visual: badge),
                ],
              ),
              const SizedBox(height: AppSpacing.xxs),
            ],
            Text(
              entry.title,
              style: context.text.bodySmall.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  const _MiniBadge({required this.visual});

  final StatusVisual visual;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 5,
          height: 5,
          decoration: BoxDecoration(
            color: visual.color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          visual.label,
          style: context.text.micro.copyWith(color: visual.color),
        ),
      ],
    );
  }
}

class _EditRow extends StatelessWidget {
  const _EditRow({required this.entry});

  final HomeRecentEdit entry;

  @override
  Widget build(BuildContext context) {
    final editor = entry.editor;
    final meta = <String>[
      if (entry.editedAt != null) _formatMinute(entry.editedAt!),
    ].join(' · ');
    return InkWell(
      onTap: () => context.push(AppRoutes.article(entry.slug)),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.md,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            UserAvatar(
              user: UserReference(
                name: editor.name,
                userId: editor.userId,
                profileUrl: editor.profileUrl,
                avatarUrl: editor.avatarUrl,
                source: 'home_recent_edits',
              ),
              size: 24,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    entry.title,
                    style: context.text.bodySmall.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    <String>[
                      if (editor.name.isNotEmpty) editor.name,
                      if (meta.isNotEmpty) meta,
                    ].join(' · '),
                    style: context.text.micro.copyWith(
                      color: context.colors.inkTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _formatMinute(DateTime time) {
    final local = time.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.month}月${local.day}日 $hour:$minute';
  }
}

class _NoticeRow extends StatelessWidget {
  const _NoticeRow({required this.notice});

  final HomeNotice notice;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => openSitePath(context, notice.url),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(notice.title, style: context.text.bodySmall),
            if (notice.summary.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.xxs),
              Text(
                notice.summary,
                style: context.text.caption.copyWith(
                  color: context.colors.inkSecondary,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            if (notice.author != null || notice.publishedAt != null) ...<Widget>[
              const SizedBox(height: AppSpacing.xxs),
              Text(
                <String>[
                  if (notice.author != null) '由 ${notice.author} 发布',
                  if (notice.publishedAt != null) _formatDay(notice.publishedAt!),
                ].join(' · '),
                style: context.text.micro.copyWith(
                  color: context.colors.inkTertiary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _formatDay(DateTime time) {
    final local = time.toLocal();
    return '${local.month}月${local.day}日';
  }
}

class _RandomRow extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    return InkWell(
      borderRadius: AppRadius.borderM,
      onTap: () async {
        final repository = await ref.read(repositoryProvider.future);
        final entry = repository.randomArticle();
        if (entry == null || !context.mounted) return;
        context.push(AppRoutes.article(entry.slug));
      },
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          border: Border.all(color: colors.line),
          borderRadius: AppRadius.borderM,
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.accentSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.shuffle, size: 16, color: colors.accent),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('随机看看', style: context.text.bodySmall),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    '从全部词条中随机打开一篇',
                    style: context.text.micro.copyWith(
                      color: colors.inkTertiary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 18, color: colors.inkTertiary),
          ],
        ),
      ),
    );
  }
}
