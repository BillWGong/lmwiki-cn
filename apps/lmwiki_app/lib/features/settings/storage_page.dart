/// 存储与缓存：路径、容量上限、清理与阅读历史。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_errors.dart';
import '../../bootstrap/app_providers.dart';
import '../../core/app_settings.dart';
import '../../core/sync_status.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../bookmarks/library_controller.dart';

class StoragePage extends ConsumerWidget {
  const StoragePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final environment = ref.watch(appEnvironmentProvider);
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final repository = ref.watch(repositoryProvider).value;
    final stats = repository?.stats();
    final documents = _asInt(stats?['documents']);
    final bookmarks = _asInt(stats?['bookmarks']);
    final history = _asInt(stats?['history']);
    final bytes = _asInt(stats?['cacheBytes']);

    return Scaffold(
      appBar: AppBar(title: const Text('存储与缓存')),
      body: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.xl,
        ),
        children: <Widget>[
          Text('本地数据', style: context.text.subheading),
          const SizedBox(height: AppSpacing.sm),
          _InfoRow(label: '已缓存正文', value: '$documents 条'),
          _InfoRow(label: '收藏', value: '$bookmarks 条'),
          _InfoRow(label: '阅读历史', value: '$history 条'),
          _InfoRow(label: '占用空间', value: _formatBytes(bytes)),
          const SizedBox(height: AppSpacing.lg),
          Text(
            '存储位置',
            style: context.text.caption.copyWith(
              color: context.colors.inkTertiary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          SelectableText(
            environment.dataDirectory.path,
            style: context.text.caption,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '该目录由系统分配给本应用，卸载应用会一并删除。',
            style: context.text.micro.copyWith(
              color: context.colors.inkTertiary,
            ),
          ),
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
        content: const Text('将删除未收藏词条的正文缓存，索引与收藏不受影响。'),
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
    try {
      final repository = await ref.read(repositoryProvider.future);
      final before = _asInt(repository.stats()['cacheBytes']);
      final removed = repository.evictCache(maxDocuments: 0);
      final after = repository.vacuum();
      final freed = before - after;
      ref.invalidate(cachedArticlesProvider);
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

  Future<void> _clearHistory(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('清空阅读历史'),
        content: const Text('阅读历史会用于「我的」页展示，清空后不可恢复。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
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
