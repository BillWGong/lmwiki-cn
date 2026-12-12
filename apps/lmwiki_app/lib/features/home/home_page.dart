/// 首页：应用框架 + 真实的本地数据与同步状态。
///
/// Phase 3 只提供框架；精选、最新发现等栏目属于 Phase 4，不在此假装已实现。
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
import '../../navigation/routes.dart';
import '../community/site_link.dart';
import 'home_controller.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bootstrap = ref.watch(bootstrapProvider);
    final sync = ref.watch(syncStatusProvider);
    final hasIndex = sync.value?.hasIndex ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('LMWiki CN'),
        actions: <Widget>[
          TextButton(
            onPressed: hasIndex
                ? () async {
                    final repository = await ref.read(
                      repositoryProvider.future,
                    );
                    final entry = repository.randomArticle();
                    if (entry == null || !context.mounted) return;
                    context.push(AppRoutes.article(entry.slug));
                  }
                : null,
            child: const Text('随机看看'),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: bootstrap.when(
        loading: () => const _InitializingView(),
        error: (Object error, StackTrace stackTrace) => ErrorInline(
          error: error,
          onRetry: () => ref.read(bootstrapProvider.notifier).retry(),
        ),
        data: (_) => sync.when(
          loading: () => const SkeletonRows(rows: 3),
          error: (Object error, StackTrace stackTrace) => ErrorInline(
            error: error,
            onRetry: () => ref.invalidate(syncStatusProvider),
          ),
          data: (SyncStatus status) => RefreshIndicator(
            onRefresh: () async {
              await ref
                  .read(syncStatusProvider.notifier)
                  .syncNow(incremental: true);
              await ref.read(homeFeedProvider.notifier).refresh();
            },
            child: ListView(
              padding: const EdgeInsets.only(bottom: AppSpacing.huge),
              children: <Widget>[
                _SyncHint(status: status),
                const _HomeFeedSection(),
              ],
            ),
          ),
        ),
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

/// 只在首次使用、同步中或同步失败时占用空间；日常首页不展示本地数据面板。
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
          AppSpacing.lg,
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
        child: _FirstRunCard(
          onStart: () => ref.read(syncStatusProvider.notifier).syncNow(),
        ),
      );
    }
    if (status.busy) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.lg,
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

class _FirstRunCard extends StatelessWidget {
  const _FirstRunCard({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: context.colors.surfaceAlt,
        border: Border.all(color: context.colors.line),
        borderRadius: AppRadius.borderM,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('还没有词条目录', style: context.text.subheading),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '同步一次后即可搜索标题与标签；打开过的词条会保存在本机，方便离线阅读。',
            style: context.text.bodySmall.copyWith(
              color: context.colors.inkSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton(onPressed: onStart, child: const Text('开始同步')),
        ],
      ),
    );
  }
}

/// 首页模块：统计、最新发现、最近创建、最近编辑、全站通告。
///
/// 模块缺失时整块隐藏（HO-3）；离线或请求失败不阻塞阅读入口。
class _HomeFeedSection extends ConsumerWidget {
  const _HomeFeedSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(homeFeedProvider);
    return feed.when(
      loading: () => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (var index = 0; index < 2; index++)
              Container(
                height: 56,
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                decoration: BoxDecoration(
                  color: context.colors.surfaceAlt,
                  borderRadius: AppRadius.borderM,
                ),
              ),
          ],
        ),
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.section,
        AppSpacing.page,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('暂时没有可显示的站点动态', style: context.text.subheading),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '联网后下拉刷新即可。',
            style: context.text.bodySmall.copyWith(
              color: context.colors.inkSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextButton(
            onPressed: () => context.go(AppRoutes.bookmarksTab('cached')),
            child: const Text('查看已缓存词条'),
          ),
        ],
      ),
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
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SizedBox(height: AppSpacing.lg),
          if (!snapshot.stats.isEmpty) ...<Widget>[
            const SectionHeader(title: '站点概览'),
            const SizedBox(height: AppSpacing.md),
            Semantics(
              button: true,
              label: '查看全部词条',
              child: InkWell(
                onTap: () => context.go(AppRoutes.explore),
                borderRadius: AppRadius.borderM,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Row(
                    children: <Widget>[
                      if (snapshot.stats.totalArticles != null)
                        Expanded(
                          child: _StatCell(
                            label: '词条',
                            value: snapshot.stats.totalArticles!,
                          ),
                        ),
                      if (snapshot.stats.weeklyCreated != null)
                        Expanded(
                          child: _StatCell(
                            label: '本周新增',
                            value: snapshot.stats.weeklyCreated!,
                          ),
                        ),
                      if (snapshot.stats.workingArticles != null)
                        Expanded(
                          child: _StatCell(
                            label: '编辑中',
                            value: snapshot.stats.workingArticles!,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.section),
          ],
          if (snapshot.found.isNotEmpty) ...<Widget>[
            SectionHeader(
              title: '最新发现',
              trailingLabel: _moreLabel(snapshot.found.length),
              trailingSemanticLabel: '在动态中查看全部最新发现',
              onTrailingTap: () => _openActivity('found'),
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final entry in snapshot.found.take(5)) _FoundRow(entry: entry),
            const SizedBox(height: AppSpacing.section),
          ],
          if (snapshot.recentCreated.isNotEmpty) ...<Widget>[
            SectionHeader(
              title: '最近创建',
              trailingLabel: _moreLabel(snapshot.recentCreated.length),
              trailingSemanticLabel: '在动态中查看全部最近创建',
              onTrailingTap: () => _openActivity('created'),
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final entry in snapshot.recentCreated.take(5))
              _SimpleArticleRow(
                title: entry.title,
                slug: entry.slug,
                trailing: '',
              ),
            const SizedBox(height: AppSpacing.section),
          ],
          if (snapshot.recentEdits.isNotEmpty) ...<Widget>[
            SectionHeader(
              title: '最近编辑',
              trailingLabel: _moreLabel(snapshot.recentEdits.length),
              trailingSemanticLabel: '在动态中查看全部最近编辑',
              onTrailingTap: () => _openActivity('edits'),
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final entry in snapshot.recentEdits.take(5))
              _RecentEditRow(entry: entry),
            const SizedBox(height: AppSpacing.section),
          ],
          if (snapshot.notices.isNotEmpty) ...<Widget>[
            SectionHeader(
              title: '全站通告',
              trailingLabel: snapshot.notices.length > 2
                  ? (_allNotices ? '收起' : '展开')
                  : null,
              trailingSemanticLabel: '展开或收起全站通告',
              trailingChevron: false,
              onTrailingTap: () => setState(() => _allNotices = !_allNotices),
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final notice
                in _allNotices ? snapshot.notices : snapshot.notices.take(2))
              InkWell(
                onTap: () => openSitePath(context, notice.url),
                borderRadius: AppRadius.borderM,
                child: Container(
                  margin: const EdgeInsets.only(bottom: AppSpacing.md),
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: colors.surfaceAlt,
                    borderRadius: AppRadius.borderM,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(notice.title, style: context.text.bodySmall),
                      if (notice.summary.isNotEmpty) ...<Widget>[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          notice.summary,
                          style: context.text.caption.copyWith(
                            color: colors.inkSecondary,
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      if (notice.author != null ||
                          notice.publishedAt != null) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          <String>[
                            if (notice.author != null) '由 ${notice.author} 发布',
                            if (notice.publishedAt != null)
                              _formatDay(notice.publishedAt!),
                          ].join(' · '),
                          style: context.text.micro.copyWith(
                            color: colors.inkTertiary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  static String _formatDay(DateTime time) {
    final local = time.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '${local.year}-$month-$day';
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: context.text.micro.copyWith(color: context.colors.inkTertiary),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          value.toString(),
          style: context.text.title.copyWith(color: context.colors.ink),
        ),
      ],
    );
  }
}

class _FoundRow extends StatelessWidget {
  const _FoundRow({required this.entry});

  final HomeFoundEntry entry;

  @override
  Widget build(BuildContext context) {
    final phrase = entry.phrase.isEmpty ? '发现' : entry.phrase;
    final meta = <String>[
      if (entry.dateLabel != null) entry.dateLabel!,
      if (entry.actors.isNotEmpty) '由 ${entry.actors.join('、')} $phrase',
    ];
    return _RowShell(
      slug: entry.slug,
      title: entry.title,
      meta: meta.join(' · '),
    );
  }
}

class _SimpleArticleRow extends StatelessWidget {
  const _SimpleArticleRow({
    required this.title,
    required this.slug,
    required this.trailing,
  });

  final String title;
  final String slug;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    return _RowShell(slug: slug, title: title, meta: trailing);
  }
}

/// 最近编辑：保留作者 userId / 头像 / 主页链接，头像在 Phase 5 换成真实图片前用首字占位。
class _RecentEditRow extends StatelessWidget {
  const _RecentEditRow({required this.entry});

  final HomeRecentEdit entry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final editor = entry.editor;
    final initial = editor.name.isEmpty
        ? '?'
        : String.fromCharCode(editor.name.runes.first);
    final meta = <String>[
      if (entry.editedAt != null) _formatMinute(entry.editedAt!),
      if (editor.name.isNotEmpty) editor.name,
    ].join(' · ');
    return InkWell(
      onTap: () => context.push(AppRoutes.article(entry.slug)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            CircleAvatar(
              radius: 14,
              backgroundColor: colors.surfaceAlt,
              child: Text(
                initial,
                style: context.text.micro.copyWith(color: colors.inkSecondary),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    entry.title,
                    style: context.text.bodySmall.copyWith(color: colors.ink),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (meta.isNotEmpty) ...<Widget>[
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      meta,
                      style: context.text.micro.copyWith(
                        color: colors.inkTertiary,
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

  static String _formatMinute(DateTime time) {
    final local = time.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$month-$day $hour:$minute';
  }
}

class _RowShell extends StatelessWidget {
  const _RowShell({
    required this.slug,
    required this.title,
    required this.meta,
  });

  final String slug;
  final String title;
  final String meta;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => context.push(AppRoutes.article(slug)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              title,
              style: context.text.bodySmall.copyWith(color: context.colors.ink),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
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
