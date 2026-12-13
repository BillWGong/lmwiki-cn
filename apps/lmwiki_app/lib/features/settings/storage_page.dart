/// 存储与缓存：路径、容量上限、清理与阅读历史。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_errors.dart';
import '../../bootstrap/app_providers.dart';
import '../../core/app_settings.dart';
import '../../core/storage_usage.dart';
import '../../core/sync_status.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/app_detail_scaffold.dart';
import '../bookmarks/library_controller.dart';

class StoragePage extends ConsumerWidget {
  const StoragePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final repository = ref.watch(repositoryProvider).value;
    final stats = repository?.stats();
    final documents = _asInt(stats?['documents']);
    final bookmarks = _asInt(stats?['bookmarks']);
    final history = _asInt(stats?['history']);
    final usage = ref.watch(storageUsageProvider).value ?? StorageUsage.empty;
    final usageLoading = ref.watch(storageUsageProvider).isLoading;

    return AppDetailScaffold(
      title: '存储与缓存',
      fallbackLocation: '/settings',
      actions: <Widget>[
        IconButton(
          tooltip: '重新统计',
          icon: const Icon(Icons.refresh, size: 20),
          onPressed: () => ref.invalidate(storageUsageProvider),
        ),
      ],
      child: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.xl,
        ),
        children: <Widget>[
          Text('空间占用', style: context.text.subheading),
          const SizedBox(height: AppSpacing.sm),
          if (usageLoading)
            Text(
              '正在统计…',
              style: context.text.caption.copyWith(
                color: context.colors.inkTertiary,
              ),
            )
          else ...<Widget>[
            _InfoRow(label: '数据库', value: _formatBytes(usage.databaseBytes)),
            _InfoRow(
              label: '正文缓存（$documents 条）',
              value: _formatBytes(usage.articleCacheBytes),
            ),
            _InfoRow(label: '本地草稿', value: _formatBytes(usage.draftBytes)),
            _InfoRow(label: '设置与诊断', value: _formatBytes(usage.settingsBytes)),
            _InfoRow(label: '网页数据', value: _formatBytes(usage.webViewBytes)),
            _InfoRow(label: '临时文件', value: _formatBytes(usage.temporaryBytes)),
            _InfoRow(label: '其他', value: _formatBytes(usage.otherBytes)),
            const Divider(height: AppSpacing.lg),
            _InfoRow(label: '合计', value: _formatBytes(usage.totalBytes)),
          ],
          const SizedBox(height: AppSpacing.sm),
          Text(
            '这里只统计应用可测量的私有目录。Android 系统设置中的占用可能包含额外缓存，'
            '两者不会合并成一个数字。',
            style: context.text.micro.copyWith(
              color: context.colors.inkTertiary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _InfoRow(label: '收藏', value: '$bookmarks 条'),
          _InfoRow(label: '阅读历史', value: '$history 条'),
          const SizedBox(height: AppSpacing.xxxl),
          Text('缓存上限', style: context.text.subheading),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '超过上限时自动清理最久未读的正文，收藏的词条不会被清理。',
            style: context.text.caption.copyWith(
              color: context.colors.inkSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            children: <Widget>[
              for (final limit in const <int>[100, 200, 500])
                ChoiceChip(
                  label: Text('$limit 条'),
                  selected: settings.cacheLimit == limit,
                  onSelected: (_) => _applyLimit(context, ref, limit),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxxl),
          OutlinedButton(
            onPressed: () => _clearCache(context, ref),
            child: const Text('清理未收藏的正文缓存'),
          ),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton(
            onPressed: () => _clearTemporary(context, ref),
            child: const Text('清理一天前的临时文件'),
          ),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton(
            onPressed: () => _clearHistory(context, ref),
            child: const Text('清空阅读历史'),
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }

  /// 修改缓存上限后立即按新上限淘汰，避免设置看起来生效但占用不变。
  Future<void> _applyLimit(
    BuildContext context,
    WidgetRef ref,
    int limit,
  ) async {
    try {
      await ref.read(settingsProvider.notifier).setCacheLimit(limit);
      final repository = await ref.read(repositoryProvider.future);
      final removed = repository.evictCache(maxDocuments: limit);
      if (removed > 0) {
        ref.invalidate(cachedArticlesProvider);
        await ref.read(syncStatusProvider.notifier).refreshCounters();
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            removed == 0
                ? '缓存上限已设为 $limit 条'
                : '缓存上限已设为 $limit 条，清理了 $removed 条',
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(userMessageFor(error))));
    }
  }

  Future<void> _clearCache(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('清理缓存'),
        content: const Text('将删除未收藏词条的正文缓存，收藏不受影响。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.colors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清理'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final repository = await ref.read(repositoryProvider.future);
      final before = _asInt(repository.stats()['cacheBytes']);
      final removed = repository.evictCache(maxDocuments: 0);
      final after = repository.vacuum();
      final freed = before - after;
      ref.invalidate(cachedArticlesProvider);
      ref.invalidate(storageUsageProvider);
      await ref.read(syncStatusProvider.notifier).refreshCounters();
      if (!context.mounted) return;
      final message = removed == 0
          ? '没有需要清理的缓存'
          : freed > 0
          ? '已清理 $removed 条正文缓存，释放 ${_formatBytes(freed)}'
          : '已清理 $removed 条正文缓存';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(userMessageFor(error))));
    }
  }

  Future<void> _clearTemporary(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('清理临时文件'),
        content: const Text('只删除一天前的临时文件，不会清理收藏、历史、草稿、设置或网页登录状态。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清理'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final freed = await clearTemporaryFiles();
    ref.invalidate(storageUsageProvider);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          freed <= 0 ? '没有可清理的临时文件' : '已清理临时文件，释放 ${_formatBytes(freed)}',
        ),
      ),
    );
  }

  Future<void> _clearHistory(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('清空阅读历史'),
        content: const Text('清空后不可恢复。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.colors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final repository = await ref.read(repositoryProvider.future);
    repository.clearHistory();
    ref.invalidate(historyProvider);
    await ref.read(syncStatusProvider.notifier).refreshCounters();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已清空阅读历史')));
  }

  static int _asInt(Object? value) =>
      value is int ? value : (value is num ? value.toInt() : 0);

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '—';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: context.text.bodySmall.copyWith(
                color: context.colors.inkSecondary,
              ),
            ),
          ),
          Text(value, style: context.text.mono),
        ],
      ),
    );
  }
}
