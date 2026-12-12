/// 我的（设置）：外观、阅读、数据、同步与关于入口。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_errors.dart';
import '../../app/app_info.dart';
import '../../bootstrap/app_providers.dart';
import '../../core/app_settings.dart';
import '../../core/link_launcher.dart';
import '../../core/sync_status.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/app_top_bar.dart';
import '../../navigation/routes.dart';
import '../community/official_web_entry.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final status = ref.watch(syncStatusProvider).value;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            AppTopBar(
              title: '设置',
              onBack: () =>
                  context.canPop() ? context.pop() : context.go(AppRoutes.me),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
                children: <Widget>[
                  _Section(
                    title: '同步',
                    children: <Widget>[
                      _SettingRow(
                        label: '上次同步',
                        value: status?.lastSyncedAt == null
                            ? '尚未同步'
                            : _formatTime(status!.lastSyncedAt!),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.page,
                          AppSpacing.sm,
                          AppSpacing.page,
                          AppSpacing.lg,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton(
                            onPressed: status?.busy ?? false
                                ? null
                                : () async {
                                    try {
                                      await ref
                                          .read(syncStatusProvider.notifier)
                                          .syncNow(
                                            incremental:
                                                status?.hasIndex ?? false,
                                          );
                                      if (!context.mounted) return;
                                      final latest = ref
                                          .read(syncStatusProvider)
                                          .value;
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                latest?.error == null
                                                    ? '同步完成'
                                                    : userMessageFor(
                                                        latest!.error!,
                                                      ),
                                              ),
                                            ),
                                          );
                                    } catch (error) {
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(userMessageFor(error)),
                                        ),
                                      );
                                    }
                                  },
                            child: Text(
                              status?.busy ?? false ? '同步中…' : '立即同步',
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  _Section(
                    title: '外观',
                    children: <Widget>[
                      _SettingRow(
                        label: '主题',
                        value: settings.theme.label,
                        onTap: () => _pickTheme(context, ref, settings.theme),
                      ),
                    ],
                  ),
                  _Section(
                    title: '阅读',
                    children: <Widget>[
                      _SettingRow(
                        label: '正文字体',
                        value: settings.readingFont.label,
                        onTap: () =>
                            _pickFont(context, ref, settings.readingFont),
                      ),
                      _SettingRow(
                        label: '正文字号',
                        value: settings.readingScale.label,
                        onTap: () =>
                            _pickScale(context, ref, settings.readingScale),
                      ),
                      _SettingRow(
                        label: '行距',
                        value: settings.readingLineHeight.label,
                        onTap: () => _pickLineHeight(
                          context,
                          ref,
                          settings.readingLineHeight,
                        ),
                      ),
                    ],
                  ),
                  _Section(
                    title: '动态',
                    children: <Widget>[
                      _SettingRow(
                        label: '标签订阅',
                        value: settings.subscribedTags.isEmpty
                            ? '未订阅'
                            : '${settings.subscribedTags.length} 个',
                        onTap: () => _editSubscriptions(context, ref, settings),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.page,
                          0,
                          AppSpacing.page,
                          AppSpacing.lg,
                        ),
                        child: Text(
                          '订阅标签只用于筛选动态，不会发送通知。',
                          style: context.text.caption.copyWith(
                            color: context.colors.inkTertiary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  _Section(
                    title: '社区',
                    children: <Widget>[
                      _SettingRow(
                        label: '浏览论坛',
                        value: '',
                        onTap: () => context.push(AppRoutes.forum),
                      ),
                      _SettingRow(
                        label: '本地草稿编辑器',
                        value: '',
                        onTap: () => context.push(AppRoutes.editorPage()),
                      ),
                      _SettingRow(
                        label: '站规',
                        value: '',
                        onTap: () => openExternalLink(
                          context,
                          CommunityLinks.siteRules(),
                        ),
                      ),
                      _SettingRow(
                        label: '联系站务',
                        value: '',
                        onTap: () =>
                            openExternalLink(context, CommunityLinks.staff()),
                      ),
                      _SettingRow(
                        label: '论坛回复提醒',
                        value: '',
                        onTap: () => openExternalLink(
                          context,
                          CommunityLinks.forumNotifications(),
                        ),
                      ),
                    ],
                  ),
                  _Section(
                    title: '数据',
                    children: <Widget>[
                      _SettingRow(
                        label: '存储与缓存',
                        value: '',
                        onTap: () => context.push(AppRoutes.settingsStorage),
                      ),
                      _SettingRow(
                        label: '诊断信息',
                        value: '',
                        onTap: () =>
                            context.push(AppRoutes.settingsDiagnostics),
                      ),
                      _SettingRow(
                        label: '关于与授权',
                        value: '',
                        onTap: () => context.push(AppRoutes.settingsAbout),
                      ),
                    ],
                  ),
                  _Section(
                    title: '隐私',
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.page,
                          AppSpacing.sm,
                          AppSpacing.page,
                          AppSpacing.lg,
                        ),
                        child: Text(
                          AppInfo.privacyNote,
                          style: context.text.caption.copyWith(
                            color: context.colors.inkSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.page,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const SizedBox(height: AppSpacing.xl),
                        Text(
                          '${AppInfo.name} ${AppInfo.version} · ${AppInfo.buildLabel}',
                          style: context.text.caption.copyWith(
                            color: context.colors.inkTertiary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          AppInfo.tagline,
                          style: context.text.caption.copyWith(
                            color: context.colors.inkTertiary,
                          ),
                        ),
                      ],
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

  static String _formatTime(DateTime time) {
    final local = time.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.year}-$month-$day $hour:$minute';
  }

  Future<void> _pickTheme(
    BuildContext context,
    WidgetRef ref,
    ThemePreference current,
  ) async {
    final picked = await _showChoices<ThemePreference>(
      context,
      title: '主题',
      options: ThemePreference.values,
      current: current,
      labelOf: (ThemePreference value) => value.label,
    );
    if (picked != null) {
      await ref.read(settingsProvider.notifier).setTheme(picked);
    }
  }

  Future<void> _pickFont(
    BuildContext context,
    WidgetRef ref,
    ReadingFont current,
  ) async {
    final picked = await _showChoices<ReadingFont>(
      context,
      title: '正文字体',
      options: ReadingFont.values,
      current: current,
      labelOf: (ReadingFont value) => value.label,
    );
    if (picked != null) {
      await ref.read(settingsProvider.notifier).setReadingFont(picked);
    }
  }

  Future<void> _pickScale(
    BuildContext context,
    WidgetRef ref,
    ReadingScale current,
  ) async {
    final picked = await _showChoices<ReadingScale>(
      context,
      title: '正文字号',
      options: ReadingScale.values,
      current: current,
      labelOf: (ReadingScale value) => value.label,
    );
    if (picked != null) {
      await ref.read(settingsProvider.notifier).setReadingScale(picked);
    }
  }

  Future<void> _pickLineHeight(
    BuildContext context,
    WidgetRef ref,
    ReadingLineHeight current,
  ) async {
    final picked = await _showChoices<ReadingLineHeight>(
      context,
      title: '行距',
      options: ReadingLineHeight.values,
      current: current,
      labelOf: (ReadingLineHeight value) => value.label,
    );
    if (picked != null) {
      await ref.read(settingsProvider.notifier).setReadingLineHeight(picked);
    }
  }

  Future<void> _editSubscriptions(
    BuildContext context,
    WidgetRef ref,
    AppSettings settings,
  ) async {
    final controller = TextEditingController();
    final result = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        var tags = <String>[...settings.subscribedTags];
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  left: AppSpacing.page,
                  right: AppSpacing.page,
                  top: AppSpacing.page,
                  bottom:
                      MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('标签订阅', style: context.text.heading),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      '输入站内使用的标签（如「丢失」「音频」）。',
                      style: context.text.caption.copyWith(
                        color: context.colors.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: <Widget>[
                        for (final tag in tags)
                          InputChip(
                            label: Text(tag),
                            onDeleted: () => setState(() => tags.remove(tag)),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: controller,
                      decoration: InputDecoration(
                        labelText: '添加标签',
                        hintText: '例如：部分发现',
                        suffixIcon: IconButton(
                          tooltip: '添加',
                          icon: const Icon(Icons.add, size: 20),
                          onPressed: () {
                            final tag = controller.text.trim();
                            if (tag.isEmpty || tags.contains(tag)) return;
                            setState(() => tags.add(tag));
                            controller.clear();
                          },
                        ),
                      ),
                      onSubmitted: (String value) {
                        final tag = value.trim();
                        if (tag.isEmpty || tags.contains(tag)) return;
                        setState(() => tags.add(tag));
                        controller.clear();
                      },
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: <Widget>[
                        TextButton(
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          child: const Text('取消'),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        FilledButton(
                          onPressed: () => Navigator.of(sheetContext).pop(tags),
                          child: const Text('保存'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    controller.dispose();
    if (result == null) return;
    await ref.read(settingsProvider.notifier).setSubscribedTags(result);
  }

  Future<T?> _showChoices<T>(
    BuildContext context, {
    required String title,
    required List<T> options,
    required T current,
    required String Function(T value) labelOf,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      builder: (BuildContext sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(title, style: sheetContext.text.heading),
              ),
            ),
            for (final option in options)
              ListTile(
                title: Text(labelOf(option)),
                trailing: option == current
                    ? Icon(Icons.check, color: sheetContext.colors.accent)
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(option),
              ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.section,
            AppSpacing.page,
            AppSpacing.xs,
          ),
          child: Text(
            title,
            style: context.text.micro.copyWith(
              color: context.colors.inkSecondary,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.8,
            ),
          ),
        ),
        ...children,
      ],
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({required this.label, required this.value, this.onTap});

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: context.colors.line)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 46),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.page,
              vertical: 11,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    label,
                    style: context.text.caption.copyWith(fontSize: 13.5),
                  ),
                ),
                if (value.isNotEmpty)
                  Text(
                    value,
                    style: context.text.micro.copyWith(
                      color: context.colors.inkTertiary,
                    ),
                  ),
                if (onTap != null) ...<Widget>[
                  const SizedBox(width: AppSpacing.xs),
                  Icon(
                    Icons.chevron_right,
                    size: 15,
                    color: context.colors.inkTertiary,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
