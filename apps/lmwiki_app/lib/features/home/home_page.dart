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
import 'home_controller.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bootstrap = ref.watch(bootstrapProvider);
    final sync = ref.watch(syncStatusProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('LMWiki CN'),
        actions: <Widget>[
          IconButton(
            tooltip: '同步状态',
            icon: const Icon(Icons.sync),
            onPressed: () => context.go(AppRoutes.settings),
          ),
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
                _StatusSection(status: status),
                const SizedBox(height: AppSpacing.section),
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
          Text('正在准备本地资料库', style: context.text.heading),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '首次启动需要建立索引，之后可以离线浏览已缓存的词条。',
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

class _StatusSection extends ConsumerWidget {
  const _StatusSection({required this.status});

  final SyncStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SizedBox(height: AppSpacing.lg),
          if (status.busy)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.5,
                      color: colors.accent,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    '正在获取词条索引…',
                    style: context.text.caption.copyWith(
                      color: colors.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
          if (status.error != null)
            ErrorInline(
              error: status.error!,
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              onRetry: () => ref.read(syncStatusProvider.notifier).syncNow(),
            ),
          if (!status.hasIndex && !status.busy && status.error == null)
            _FirstRunCard(
              onStart: () => ref.read(syncStatusProvider.notifier).syncNow(),
            ),
          const SectionHeader(title: '本地资料库'),
          _MetricRow(label: '词条', value: _formatCount(status.articles)),
          _MetricRow(label: '已缓存正文', value: _formatCount(status.documents)),
          _MetricRow(label: '收藏', value: _formatCount(status.bookmarks)),
          const SizedBox(height: AppSpacing.md),
          TimestampLine(
            text: status.lastSyncedAt == null
                ? '尚未同步索引'
                : '上次同步 ${_formatTime(status.lastSyncedAt!)}',
          ),
          const SizedBox(height: AppSpacing.xl),
          FilledButton(
            onPressed: status.hasIndex
                ? () => context.go(AppRoutes.explore)
                : null,
            child: Text(status.hasIndex ? '搜索词条' : '索引就绪后可搜索'),
          ),
          const SizedBox(height: AppSpacing.section),
        ],
      ),
    );
  }

  static String _formatCount(int value) {
    final text = value.toString();
    final buffer = StringBuffer();
    for (var index = 0; index < text.length; index++) {
      if (index > 0 && (text.length - index) % 3 == 0) buffer.write(',');
      buffer.write(text[index]);
    }
    return buffer.toString();
  }

  static String _formatTime(DateTime time) {
    final local = time.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.year}-$month-$day $hour:$minute';
  }
}

/// 时间戳与来源说明。
class TimestampLine extends StatelessWidget {
  const TimestampLine({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: context.text.caption.copyWith(color: context.colors.inkTertiary),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(label, style: context.text.bodySmall)),
          Text(
            value,
            style: context.text.mono.copyWith(color: context.colors.ink),
          ),
        ],
      ),
    );
  }
}

class _FirstRunCard extends StatelessWidget {
  const _FirstRunCard({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.xxl),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: context.colors.surfaceAlt,
        border: Border.all(color: context.colors.line),
        borderRadius: AppRadius.borderM,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('还没有词条索引', style: context.text.subheading),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '获取一次轻量索引大约需要两次请求，不会下载全部正文。',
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

/// 首页模块（P4-01）：统计、最新发现、最近创建、全站通告。
///
/// 模块缺失时整块隐藏（HO-3）；离线或请求失败不阻塞本地资料库区块（HO-4）。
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
      error: (Object error, StackTrace stackTrace) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
        child: ErrorInline(
          error: error,
          onRetry: () => ref.invalidate(homeFeedProvider),
        ),
      ),
      data: (HomeSnapshot? snapshot) => snapshot == null
          ? const SizedBox.shrink()
          : _HomeModules(snapshot: snapshot),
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
                            label: '正在工作',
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
              onTrailingTap: () => setState(() => _allNotices = !_allNotices),
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final notice
                in _allNotices ? snapshot.notices : snapshot.notices.take(2))
              Container(
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: colors.surfaceAlt,
                  border: Border.all(color: colors.line),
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
                          if (notice.author != null) 'BY ${notice.author}',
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
          ],
          const SizedBox(height: AppSpacing.md),
          OutlinedButton.icon(
            onPressed: () async {
              final repository = await ref.read(repositoryProvider.future);
              final entry = repository.randomArticle();
              if (entry == null || !context.mounted) return;
              context.go(AppRoutes.article(entry.slug));
            },
            icon: const Icon(Icons.casino_outlined, size: 18),
            label: const Text('随机看看'),
          ),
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
          style: context.text.caption.copyWith(
            color: context.colors.inkTertiary,
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          value.toString(),
          style: context.text.subheading.copyWith(color: context.colors.ink),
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
    final meta = <String>[
      if (entry.dateLabel != null) entry.dateLabel!,
      if (entry.actors.isNotEmpty)
        '由 ${entry.actors.join('、')}${entry.phrase.isNotEmpty ? entry.phrase : '发现'}',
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
      onTap: () => context.go(AppRoutes.article(entry.slug)),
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
      onTap: () => context.go(AppRoutes.article(slug)),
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
