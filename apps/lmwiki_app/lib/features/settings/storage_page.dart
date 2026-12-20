/// 存储与缓存：空间概览、缓存上限与清理操作。
///
/// 面向用户展示可理解的分类与后果，不展示数据库路径或缓存实现细节。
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
import '../../design_system/components/settings_components.dart';
import '../bookmarks/library_controller.dart';

class StoragePage extends ConsumerWidget {
  const StoragePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final repository = ref.watch(repositoryProvider).value;
    final stats = repository?.stats();
    final documents = _asInt(stats?['documents']);
    final bookmarks = _asInt(stats?['bookmarks']);
    final history = _asInt(stats?['history']);
    final usage = ref.watch(storageUsageProvider).value ?? StorageUsage.empty;
    final usageLoading = ref.watch(storageUsageProvider).isLoading;

    return SettingsScaffold(
      title: '存储与缓存',
      actions: <Widget>[
        IconButton(
          tooltip: '重新统计',
          icon: const Icon(Icons.refresh, size: 20),
          onPressed: () => ref.invalidate(storageUsageProvider),
        ),
      ],
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.lg,
              AppSpacing.page,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '应用占用空间',
                  style: context.text.bodySmall.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: colors.inkSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                if (usageLoading)
                  Text(
                    '正在统计…',
                    style: context.text.heading.copyWith(
                      fontSize: 26,
                      color: colors.inkSecondary,
                    ),
                  )
                else
                  Text(
                    _formatBytes(usage.totalBytes),
                    style: context.text.heading.copyWith(
                      fontSize: 38,
                      height: 1.15,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.6,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                const SizedBox(height: AppSpacing.lg),
                Divider(height: 1, color: colors.line),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _HeroStat(label: '收藏', value: '$bookmarks 条'),
                    ),
                    Expanded(
                      child: _HeroStat(label: '阅读历史', value: '$history 条'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  '只统计应用内可测量的数据；系统设置中的占用可能略有不同。',
                  style: context.text.bodySmall.copyWith(
                    fontSize: 13.5,
                    height: 1.55,
                    color: colors.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
          SettingsSection(
            title: '空间明细',
            children: <Widget>[
              _UsageRow(
                label: '应用数据',
                value: _formatBytes(usage.databaseBytes),
              ),
              _UsageRow(
                label: '正文缓存（$documents 条）',
                value: _formatBytes(usage.articleCacheBytes),
              ),
              _UsageRow(label: '本地草稿', value: _formatBytes(usage.draftBytes)),
              _UsageRow(
                label: '设置与诊断',
                value: _formatBytes(usage.settingsBytes),
              ),
              _UsageRow(label: '网页数据', value: _formatBytes(usage.webViewBytes)),
              _UsageRow(
                label: '临时文件',
                value: _formatBytes(usage.temporaryBytes),
              ),
              _UsageRow(label: '其他', value: _formatBytes(usage.otherBytes)),
            ],
          ),
          SettingsSection(
            title: '缓存上限',
            bare: true,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.page,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      '超过上限时自动清理最久未读的正文，收藏的词条不会被清理。',
                      style: context.text.bodySmall.copyWith(
                        fontSize: 14,
                        height: 1.55,
                        color: colors.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    SettingsSegmented<int>(
                      options: const <int>[100, 200, 500],
                      selected: settings.cacheLimit,
                      labelOf: (int limit) => '$limit 条',
                      onSelected: (int limit) =>
                          _applyLimit(context, ref, limit),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SettingsSection(
            title: '清理与重置',
            children: <Widget>[
              SettingsRow(
                title: '清理未收藏的正文缓存',
                subtitle: '保留收藏词条，下次打开时重新获取',
                showChevron: false,
                onTap: () => _clearCache(context, ref),
              ),
              SettingsRow(
                title: '清理一天前的临时文件',
                subtitle: '不影响收藏、历史、草稿、设置与登录状态',
                showChevron: false,
                onTap: () => _clearTemporary(context, ref),
              ),
              SettingsRow(
                title: '清空阅读历史',
                subtitle: '清空后不可恢复',
                destructive: true,
                showChevron: false,
                onTap: () => _clearHistory(context, ref),
              ),
            ],
          ),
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userMessageFor(error))));
    }
  }

  Future<void> _clearCache(BuildContext context, WidgetRef ref) async {
    final confirmed = await showSettingsConfirm(
      context,
      title: '清理缓存',
      message: '将删除未收藏词条的正文缓存，收藏不受影响。',
      confirmLabel: '清理',
      destructive: true,
    );
    if (!confirmed) return;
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userMessageFor(error))));
    }
  }

  Future<void> _clearTemporary(BuildContext context, WidgetRef ref) async {
    final confirmed = await showSettingsConfirm(
      context,
      title: '清理临时文件',
      message: '只删除一天前的临时文件，不会清理收藏、历史、草稿、设置或网页登录状态。',
      confirmLabel: '清理',
    );
    if (!confirmed) return;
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
    final confirmed = await showSettingsConfirm(
      context,
      title: '清空阅读历史',
      message: '清空后不可恢复。',
      confirmLabel: '清空',
      destructive: true,
    );
    if (!confirmed) return;
    final repository = await ref.read(repositoryProvider.future);
    repository.clearHistory();
    ref.invalidate(historyProvider);
    await ref.read(syncStatusProvider.notifier).refreshCounters();
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('已清空阅读历史')));
  }

  static int _asInt(Object? value) =>
      value is int ? value : (value is num ? value.toInt() : 0);

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 KB';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: context.text.bodySmall.copyWith(
            fontSize: 13.5,
            color: colors.inkSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          value,
          style: context.text.bodySmall.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: colors.ink,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _UsageRow extends StatelessWidget {
  const _UsageRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                label,
                style: context.text.bodySmall.copyWith(
                  fontSize: 15,
                  color: colors.ink,
                ),
              ),
            ),
            Text(
              value,
              style: context.text.bodySmall.copyWith(
                fontSize: 14.5,
                color: colors.inkSecondary,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
