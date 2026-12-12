/// 首页：应用框架 + 真实的本地数据与同步状态。
///
/// Phase 3 只提供框架；精选、最新发现等栏目属于 Phase 4，不在此假装已实现。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../bootstrap/app_providers.dart';
import '../../core/sync_status.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/foundation.dart';
import '../../design_system/components/states.dart';
import '../../navigation/routes.dart';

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
            onRefresh: () => ref
                .read(syncStatusProvider.notifier)
                .syncNow(incremental: true),
            child: ListView(
              padding: const EdgeInsets.only(bottom: AppSpacing.huge),
              children: <Widget>[
                _StatusSection(status: status),
                const SizedBox(height: AppSpacing.section),
                const _ComingSections(),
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

class _ComingSections extends StatelessWidget {
  const _ComingSections();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SectionHeader(title: '后续版本'),
          const SizedBox(height: AppSpacing.md),
          Text(
            '最新发现、最近更新、随机词条等首页栏目将在后续版本上线。'
            '当前版本优先保证搜索、阅读与收藏可用。',
            style: context.text.bodySmall.copyWith(
              color: context.colors.inkSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
