/// 首页：Direction C+ 的内容优先布局。
///
/// 数据全部来自本地索引与公开首页模块；不制造推荐数据，不伪造封面。
/// 词条标题完整保留，长标题自然换行。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../app/app_errors.dart';
import '../../bootstrap/app_providers.dart';
import '../../core/sync_status.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/app_pressable.dart';
import '../../design_system/components/archive_mark.dart';
import '../../design_system/components/foundation.dart';
import '../../design_system/components/states.dart';
import '../../design_system/status_visual.dart';
import '../../navigation/routes.dart';
import '../community/site_link.dart';
import '../community/official_web_entry.dart';
import '../community/widgets/user_avatar.dart';
import 'home_controller.dart';
import 'remote_content.dart';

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
                unawaited(
                  ref.read(remoteConfigProvider.notifier).refresh(force: true),
                );
                final refreshed = await ref
                    .read(homeFeedProvider.notifier)
                    .refresh();
                if (refreshed || !context.mounted) return;
                if (ref.read(homeFeedOriginProvider) == HomeFeedOrigin.budget) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('今日请求已达上限，已保留当前内容。')),
                  );
                }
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
                  const RemoteBannersSection(),
                  const HomeAnnouncementsSection(),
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
        12,
        AppSpacing.page,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              const ArchiveMark(size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'LMWiki CN',
                      style: context.text.display.copyWith(
                        fontSize: 20,
                        height: 1.15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '失传媒体中文维基 · 非官方客户端',
                      style: context.text.micro.copyWith(
                        fontSize: 11,
                        color: colors.inkTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Semantics(
            button: true,
            textField: true,
            label: '搜索词条、标签或正文',
            excludeSemantics: true,
            child: AppPressable(
              onTap: onSearch,
              borderRadius: AppRadius.borderInput,
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 13),
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border.all(color: colors.line),
                  borderRadius: AppRadius.borderInput,
                ),
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.search,
                      size: 18,
                      color: colors.inkTertiary,
                      semanticLabel: '搜索',
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        '搜索词条、标签或别名',
                        style: context.text.caption.copyWith(
                          color: colors.inkTertiary,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.arrow_outward,
                      size: 15,
                      color: colors.inkTertiary,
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
      if (isBudgetExhausted(status.error!)) {
        return const _BudgetLine();
      }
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
        child: _FirstRun(
          onStart: () => ref.read(syncStatusProvider.notifier).syncNow(),
        ),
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
    final origin = ref.watch(homeFeedOriginProvider);
    return feed.when(
      loading: () => const Padding(
        padding: EdgeInsets.only(top: AppSpacing.lg),
        child: SkeletonRows(rows: 3),
      ),
      error: (Object error, StackTrace stackTrace) => isBudgetExhausted(error)
          ? const _FeedUnavailable(origin: HomeFeedOrigin.budget)
          : const _FeedError(),
      data: (HomeSnapshot? snapshot) => snapshot == null
          ? _FeedUnavailable(origin: origin)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (!snapshot.stats.isEmpty) _StatsStrip(stats: snapshot.stats),
                if (origin == HomeFeedOrigin.budget ||
                    origin == HomeFeedOrigin.offline ||
                    origin == HomeFeedOrigin.stale)
                  _FeedOriginNotice(
                    origin: origin,
                    fetchedAt: snapshot.fetchedAt,
                  ),
                _HomeModules(snapshot: snapshot),
              ],
            ),
    );
  }
}

class _BudgetLine extends StatelessWidget {
  const _BudgetLine();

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
          Icon(
            Icons.hourglass_disabled_outlined,
            size: 14,
            color: context.colors.inkTertiary,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              '今日请求已达上限，同步与站点动态将在明天恢复。',
              style: context.text.micro.copyWith(
                color: context.colors.inkSecondary,
              ),
            ),
          ),
          TextButton(
            onPressed: () => context.push(AppRoutes.settings),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              visualDensity: VisualDensity.compact,
            ),
            child: const Text('网络设置'),
          ),
        ],
      ),
    );
  }
}

class _FeedOriginNotice extends StatelessWidget {
  const _FeedOriginNotice({required this.origin, required this.fetchedAt});

  final HomeFeedOrigin origin;
  final DateTime fetchedAt;

  @override
  Widget build(BuildContext context) {
    final text = switch (origin) {
      HomeFeedOrigin.budget => '今日请求已达上限，显示上次保存的站点动态。',
      HomeFeedOrigin.offline => '当前离线，显示上次保存的站点动态。',
      HomeFeedOrigin.stale => '站点暂时无法访问，显示上次保存的站点动态。',
      _ => '',
    };
    if (text.isEmpty) return const SizedBox.shrink();
    final local = fetchedAt.toLocal();
    final time =
        '${local.month}月${local.day}日 ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.md,
        AppSpacing.page,
        0,
      ),
      child: Row(
        children: <Widget>[
          Icon(
            origin == HomeFeedOrigin.budget
                ? Icons.hourglass_disabled_outlined
                : Icons.history,
            size: 14,
            color: context.colors.inkTertiary,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              '$text 上次更新 $time',
              style: context.text.micro.copyWith(
                color: context.colors.inkSecondary,
              ),
            ),
          ),
          if (origin == HomeFeedOrigin.budget)
            TextButton(
              onPressed: () => context.push(AppRoutes.settings),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 30),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                visualDensity: VisualDensity.compact,
              ),
              child: const Text('网络设置'),
            ),
        ],
      ),
    );
  }
}

class _FeedUnavailable extends StatelessWidget {
  const _FeedUnavailable({required this.origin});

  final HomeFeedOrigin origin;

  @override
  Widget build(BuildContext context) {
    final budget = origin == HomeFeedOrigin.budget;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        EmptyState(
          icon: budget
              ? Icons.hourglass_disabled_outlined
              : Icons.cloud_off_outlined,
          title: budget ? '今日请求已达上限' : '暂时没有可显示的站点动态',
          hint: budget ? '词条搜索、收藏与已缓存正文不受影响；站点动态明天恢复。' : '联网后下拉刷新即可。',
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

class _FeedError extends ConsumerWidget {
  const _FeedError();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        EmptyState(
          icon: Icons.sync_problem_outlined,
          title: '站点动态暂时不可用',
          hint: '词条搜索、收藏与已缓存正文不受影响；可以稍后重试，或先读一篇本地词条。',
          actionLabel: '重试',
          onAction: () => ref.invalidate(homeFeedProvider),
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
  String? _moreLabel(int total) => total > 5 ? '更多' : null;

  /// 首页模块只展示少量条目；「更多」打开原站完整列表，
  /// 避免落到社区默认页后仍只看到同一份首页快照。
  Future<void> _openFullList(String path, String title) {
    final uri = Uri.parse('https://lostmedia.wikidot.com$path');
    return openOfficialWeb(context, uri, title: title);
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.snapshot;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (snapshot.found.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: _FoundSectionHeader(
              entry: snapshot.found.first,
              total: snapshot.found.length,
              onOpenAll: () => _openFullList('/list:found', '最新发现'),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _LeadStory(entry: snapshot.found.first),
        ],
        if (snapshot.recentCreated.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.xl),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: SectionHeader(
              title: '最近创建',
              trailingLabel: _moreLabel(snapshot.recentCreated.length),
              trailingSemanticLabel: '查看完整最近创建列表',
              onTrailingTap: () => _openFullList(
                '/most-recently-created',
                '最近创建',
              ),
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
              trailingSemanticLabel: '查看完整最近编辑列表',
              onTrailingTap: () => _openFullList(
                '/system:recent-changes',
                '最近编辑',
              ),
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
              trailingLabel: '全部',
              trailingSemanticLabel: '查看完整全站通告列表',
              onTrailingTap: () => _openFullList('/notice', '全站通告'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: context.colors.surfaceAlt,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final notice in snapshot.notices.take(2))
                    _NoticeRow(notice: notice),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
          child: _RandomRow(totalArticles: snapshot.stats.totalArticles),
        ),
      ],
    );
  }
}

class _FoundSectionHeader extends StatelessWidget {
  const _FoundSectionHeader({
    required this.entry,
    required this.total,
    required this.onOpenAll,
  });

  final HomeFoundEntry entry;
  final int total;
  final VoidCallback onOpenAll;

  /// 原文只给「12月8日」，月份标题里才有年份；跨年时补上年份，不推断缺失日期。
  String? get _dateLabel {
    final date = entry.dateLabel;
    final month = entry.monthLabel;
    final year = RegExp(r'(\d{4})\s*年').firstMatch(month ?? '')?.group(1);
    if (date != null && year != null) return '$year年$date';
    return date ?? month;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: <Widget>[
        Container(
          width: 5,
          height: 5,
          decoration: BoxDecoration(
            color: colors.accent,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 7),
        Text(
          '最新发现',
          style: context.text.mono.copyWith(
            fontSize: 10.5,
            color: colors.accent,
            letterSpacing: 0.8,
          ),
        ),
        if (_dateLabel != null) ...<Widget>[
          const SizedBox(width: AppSpacing.sm),
          Text(
            _dateLabel!,
            style: context.text.mono.copyWith(
              fontSize: 10.5,
              color: colors.inkTertiary,
            ),
          ),
        ],
        const Spacer(),
        if (total > 1)
          AppPressable(
            onTap: onOpenAll,
            semanticLabel: '查看全部 $total 条发现',
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.xxs,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    '全部 $total',
                    style: context.text.micro.copyWith(
                      color: colors.accent,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 1),
                  Icon(Icons.chevron_right, size: 14, color: colors.accent),
                ],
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
      if (entry.actors.isNotEmpty) '由 ${entry.actors.join('、')} $phrase',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border.all(color: colors.line),
          borderRadius: BorderRadius.circular(12),
        ),
        child: AppPressable(
          onTap: () => context.push(AppRoutes.article(entry.slug)),
          semanticLabel: '${entry.title}，最新发现，阅读词条',
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  entry.title,
                  style: context.text.display.copyWith(
                    fontSize: 23,
                    height: 32 / 23,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (meta.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    meta,
                    style: context.text.caption.copyWith(
                      color: colors.inkSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                const Hairline(),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Text(
                      '阅读词条',
                      style: context.text.caption.copyWith(
                        color: colors.accent,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Icon(Icons.arrow_forward, size: 14, color: colors.accent),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatsStrip extends StatelessWidget {
  const _StatsStrip({required this.stats});

  final HomeStats stats;

  @override
  Widget build(BuildContext context) {
    final entries = <(int, String)>[
      if (stats.totalArticles != null) (stats.totalArticles!, '词条'),
      if (stats.weeklyCreated != null) (stats.weeklyCreated!, '本周新增'),
      if (stats.workingArticles != null) (stats.workingArticles!, '编写中'),
    ];
    if (entries.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.page,
        0,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          for (var index = 0; index < entries.length; index++) ...<Widget>[
            if (index > 0)
              Container(
                width: 1,
                height: 22,
                margin: const EdgeInsets.symmetric(horizontal: 14),
                color: context.colors.line,
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${entries[index].$1}',
                    style: context.text.display.copyWith(
                      fontSize: 19,
                      height: 1.1,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    entries[index].$2,
                    style: context.text.micro.copyWith(
                      color: context.colors.inkTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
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
      // 行首已有媒体类型圆标，徽标不再重复同一个图标与文字。
      includeType: false,
    ).take(2).toList(growable: false);
    return AppPressable(
      onTap: () => context.push(AppRoutes.article(entry.slug)),
      semanticLabel: entry.title,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.row,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: context.colors.surfaceAlt,
                shape: BoxShape.circle,
              ),
              child: Icon(
                StatusVisual.mediaTypeIcon(mapped.mediaType),
                size: 15,
                color: context.colors.inkSecondary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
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
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Icon(
              Icons.chevron_right,
              size: 16,
              color: context.colors.inkTertiary,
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
        Icon(visual.icon, size: 12, color: visual.color),
        const SizedBox(width: 3),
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
    return AppPressable(
      onTap: () => context.push(AppRoutes.article(entry.slug)),
      semanticLabel: '${entry.title}，由 ${editor.name} 编辑',
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.row,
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
              size: 26,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    entry.title,
                    style: context.text.bodySmall.copyWith(
                      fontWeight: FontWeight.w500,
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
    return AppPressable(
      onTap: () => openSitePath(context, notice.url),
      semanticLabel: notice.title,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (notice.publishedAt != null)
              SizedBox(
                width: 52,
                child: Text(
                  _formatDay(notice.publishedAt!),
                  style: context.text.mono.copyWith(
                    fontSize: 10.5,
                    color: context.colors.inkTertiary,
                  ),
                ),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    notice.title,
                    style: context.text.caption.copyWith(fontSize: 13.5),
                  ),
                  if (notice.summary.isNotEmpty) ...<Widget>[
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      notice.summary,
                      style: context.text.micro.copyWith(
                        color: context.colors.inkSecondary,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (notice.author != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      '由 ${notice.author} 发布',
                      style: context.text.micro.copyWith(
                        color: context.colors.inkTertiary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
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
  const _RandomRow({this.totalArticles});

  final int? totalArticles;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final total = totalArticles;
    return AppPressable(
      semanticLabel: '随机档案，从本机词条中随机打开一篇',
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final repository = await ref.read(repositoryProvider.future);
        final entry = repository.randomArticle();
        if (entry == null || !context.mounted) return;
        context.push(AppRoutes.article(entry.slug));
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border.all(color: colors.line),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.accentSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.shuffle,
                size: 18,
                color: colors.accent,
                semanticLabel: '随机',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '随机档案',
                    style: context.text.display.copyWith(
                      fontSize: 18,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    total == null ? '从本机词条中随机打开一篇' : '从 $total 个词条里，随便翻一页',
                    style: context.text.micro.copyWith(
                      color: colors.inkTertiary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_outward, size: 17, color: colors.inkTertiary),
          ],
        ),
      ),
    );
  }
}
