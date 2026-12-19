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
import '../../core/web_browser.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/app_detail_scaffold.dart';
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
                    title: '通用',
                    children: <Widget>[
                      _SettingRow(
                        label: '外观',
                        value: settings.theme.label,
                        onTap: () => context.push(AppRoutes.settingsAppearance),
                      ),
                      _SettingRow(
                        label: '阅读',
                        value:
                            '${settings.readingFont.label} · ${settings.readingScale.label}',
                        onTap: () => context.push(AppRoutes.settingsReading),
                      ),
                      _SettingRow(
                        label: '性能与动效',
                        value: settings.performanceMode.label,
                        onTap: () =>
                            context.push(AppRoutes.settingsPerformance),
                      ),
                    ],
                  ),
                  _Section(
                    title: '连接与存储',
                    children: <Widget>[
                      _SettingRow(
                        label: '网页浏览',
                        value: settings.webOpenMode.label,
                        onTap: () => context.push(AppRoutes.settingsWeb),
                      ),
                      _SettingRow(
                        label: '网络与同步',
                        value: status?.lastSyncedAt == null
                            ? '尚未同步'
                            : _formatTime(status!.lastSyncedAt!),
                        onTap: () => context.push(AppRoutes.settingsNetwork),
                      ),
                      _SettingRow(
                        label: '存储与缓存',
                        value: '',
                        onTap: () => context.push(AppRoutes.settingsStorage),
                      ),
                      _SettingRow(
                        label: '通知与订阅',
                        value: settings.subscribedTags.isEmpty
                            ? '未订阅'
                            : '${settings.subscribedTags.length} 个',
                        onTap: () =>
                            context.push(AppRoutes.settingsNotifications),
                      ),
                    ],
                  ),
                  _Section(
                    title: '实验与高级',
                    children: <Widget>[
                      _SettingRow(
                        label: '社区与帮助',
                        value: '',
                        onTap: () => context.push(AppRoutes.settingsCommunity),
                      ),
                      _SettingRow(
                        label: '实验性功能',
                        value: '',
                        onTap: () =>
                            context.push(AppRoutes.settingsExperimental),
                      ),
                      _SettingRow(
                        label: '高级设置',
                        value: '',
                        onTap: () => context.push(AppRoutes.settingsAdvanced),
                      ),
                    ],
                  ),
                  _Section(
                    title: '关于',
                    children: <Widget>[
                      _SettingRow(
                        label: '检查更新',
                        value: '版本 ${AppInfo.version}',
                        onTap: () => context.push(AppRoutes.settingsUpdate),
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
                      _SettingRow(
                        label: '隐私与统计',
                        value: settings.analyticsActive ? '已参与' : '未参与',
                        onTap: () => context.push(AppRoutes.settingsPrivacy),
                      ),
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

  static Future<void> _pickTheme(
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

  static Future<void> _pickFont(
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

  static Future<void> _pickScale(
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

  static Future<void> _pickLineHeight(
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

  static Future<WebOpenMode?> _pickWebOpenMode(
    BuildContext context,
    WebOpenMode current,
  ) => _showChoices<WebOpenMode>(
    context,
    title: '网页打开方式',
    options: WebOpenMode.values,
    current: current,
    labelOf: (WebOpenMode value) => value.label,
  );

  static Future<void> _pickBrowser(
    BuildContext context,
    WidgetRef ref,
    WebOpenMode mode,
  ) async {
    final service = ref.read(webBrowserServiceProvider);
    final options = mode == WebOpenMode.customTabs
        ? await service.customTabsBrowsers()
        : await service.browsers();
    if (!context.mounted) return;
    if (options.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          title: const Text('没有检测到浏览器'),
          content: Text(
            mode == WebOpenMode.customTabs
                ? '手机上暂时没有支持内嵌窗口（Custom Tabs）的浏览器，将使用系统默认方式。'
                : '手机上暂时没有可处理网页的浏览器。',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
      return;
    }
    final selected = await showModalBottomSheet<String>(
      context: context,
      builder: (BuildContext sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('选择浏览器', style: sheetContext.text.heading),
              ),
            ),
            ListTile(
              title: const Text('系统默认'),
              trailing:
                  ref.read(settingsProvider).value?.webBrowserPackage == null
                  ? Icon(Icons.check, color: sheetContext.colors.accent)
                  : null,
              onTap: () => Navigator.of(sheetContext).pop(''),
            ),
            for (final option in options)
              ListTile(
                title: Text(option.label),
                subtitle: option.isDefault
                    ? const Text('系统默认浏览器')
                    : Text(option.package),
                trailing:
                    ref.read(settingsProvider).value?.webBrowserPackage ==
                        option.package
                    ? Icon(Icons.check, color: sheetContext.colors.accent)
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(option.package),
              ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
    if (selected == null) return;
    await ref
        .read(settingsProvider.notifier)
        .setWebBrowserPackage(selected.isEmpty ? null : selected);
  }

  static String _shortPackage(String package) {
    final index = package.lastIndexOf('.');
    return index < 0 ? package : package.substring(index + 1);
  }

  static Future<void> _editSubscriptions(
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

  static Future<T?> _showChoices<T>(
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

class AppearancePage extends ConsumerWidget {
  const AppearancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    return AppDetailScaffold(
      title: '外观',
      fallbackLocation: '/settings',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          _Section(
            title: '外观主题',
            children: <Widget>[
              _SettingRow(
                label: '主题',
                value: settings.theme.label,
                onTap: () =>
                    SettingsPage._pickTheme(context, ref, settings.theme),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ReadingPage extends ConsumerWidget {
  const ReadingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    return AppDetailScaffold(
      title: '阅读',
      fallbackLocation: '/settings',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          _Section(
            title: '正文排版',
            children: <Widget>[
              _SettingRow(
                label: '正文字体',
                value: settings.readingFont.label,
                onTap: () =>
                    SettingsPage._pickFont(context, ref, settings.readingFont),
              ),
              _SettingRow(
                label: '正文字号',
                value: settings.readingScale.label,
                onTap: () => SettingsPage._pickScale(
                  context,
                  ref,
                  settings.readingScale,
                ),
              ),
              _SettingRow(
                label: '行距',
                value: settings.readingLineHeight.label,
                onTap: () => SettingsPage._pickLineHeight(
                  context,
                  ref,
                  settings.readingLineHeight,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.sm,
                  AppSpacing.page,
                  AppSpacing.lg,
                ),
                child: Text(
                  '字体与字号只影响正文；标题、界面与系统字号仍按各自设置显示。',
                  style: context.text.caption.copyWith(
                    color: context.colors.inkTertiary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class WebBrowsingPage extends ConsumerWidget {
  const WebBrowsingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    return AppDetailScaffold(
      title: '网页浏览',
      fallbackLocation: '/settings',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          _Section(
            title: '打开方式',
            children: <Widget>[
              _SettingRow(
                label: '网页打开方式',
                value: settings.webOpenMode.label,
                onTap: () async {
                  final picked = await SettingsPage._pickWebOpenMode(
                    context,
                    settings.webOpenMode,
                  );
                  if (picked == null) return;
                  await ref
                      .read(settingsProvider.notifier)
                      .setWebOpenMode(picked);
                  if (!context.mounted) return;
                  if (picked != WebOpenMode.inApp) {
                    await SettingsPage._pickBrowser(context, ref, picked);
                  }
                },
              ),
              _SettingRow(
                label: '浏览器',
                value: settings.webBrowserPackage == null
                    ? '系统默认'
                    : SettingsPage._shortPackage(settings.webBrowserPackage!),
                onTap: () => SettingsPage._pickBrowser(
                  context,
                  ref,
                  settings.webOpenMode,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.sm,
                  AppSpacing.page,
                  AppSpacing.lg,
                ),
                child: Text(
                  '官方页面可以在应用内打开，也可以交给浏览器。浏览器里的登录状态'
                  '不会同步到应用，应用也不会读取其中的内容。',
                  style: context.text.caption.copyWith(
                    color: context.colors.inkTertiary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class NetworkSyncPage extends ConsumerWidget {
  const NetworkSyncPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncStatusProvider).value;
    return AppDetailScaffold(
      title: '网络与同步',
      fallbackLocation: '/settings',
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
                    : SettingsPage._formatTime(status!.lastSyncedAt!),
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
                        : () => _syncNow(context, ref, status),
                    child: Text(status?.busy ?? false ? '同步中…' : '立即同步'),
                  ),
                ),
              ),
            ],
          ),
          _Section(
            title: '网络',
            children: <Widget>[
              _SettingRow(
                label: '网络诊断',
                value: 'DNS · 连接 · 延迟',
                onTap: () => context.push(AppRoutes.settingsNetworkDiagnostics),
              ),
              _SettingRow(
                label: '高级设置',
                value: '请求上限与诊断信息',
                onTap: () => context.push(AppRoutes.settingsAdvanced),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.sm,
                  AppSpacing.page,
                  AppSpacing.lg,
                ),
                child: Text(
                  '诊断只检测应用实际依赖的站点，不读取账号、Cookie 或正文。',
                  style: context.text.caption.copyWith(
                    color: context.colors.inkTertiary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _syncNow(
    BuildContext context,
    WidgetRef ref,
    SyncStatus? status,
  ) async {
    try {
      await ref
          .read(syncStatusProvider.notifier)
          .syncNow(incremental: status?.hasIndex ?? false);
      if (!context.mounted) return;
      final latest = ref.read(syncStatusProvider).value;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            latest?.error == null ? '同步完成' : userMessageFor(latest!.error!),
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(userMessageFor(error))));
    }
  }
}

class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    return AppDetailScaffold(
      title: '通知与订阅',
      fallbackLocation: '/settings',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          _Section(
            title: '标签订阅',
            children: <Widget>[
              _SettingRow(
                label: '订阅标签',
                value: settings.subscribedTags.isEmpty
                    ? '未订阅'
                    : '${settings.subscribedTags.length} 个',
                onTap: () =>
                    SettingsPage._editSubscriptions(context, ref, settings),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.sm,
                  AppSpacing.page,
                  AppSpacing.lg,
                ),
                child: Text(
                  '订阅标签只用于筛选社区动态；本版本不发送系统推送。',
                  style: context.text.caption.copyWith(
                    color: context.colors.inkTertiary,
                  ),
                ),
              ),
            ],
          ),
          _Section(
            title: '论坛提醒',
            children: <Widget>[
              _SettingRow(
                label: '官方提醒设置',
                value: '',
                onTap: () => openExternalLink(
                  context,
                  CommunityLinks.forumNotifications(),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.sm,
                  AppSpacing.page,
                  AppSpacing.lg,
                ),
                child: Text(
                  '提醒由 Wikidot 官方页面管理，应用不读取或代为提交。',
                  style: context.text.caption.copyWith(
                    color: context.colors.inkTertiary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class CommunityHelpPage extends StatelessWidget {
  const CommunityHelpPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AppDetailScaffold(
      title: '社区与帮助',
      fallbackLocation: '/settings',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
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
            ],
          ),
          _Section(
            title: '帮助',
            children: <Widget>[
              _SettingRow(
                label: '站规',
                value: '',
                onTap: () =>
                    openExternalLink(context, CommunityLinks.siteRules()),
              ),
              _SettingRow(
                label: '联系站务',
                value: '',
                onTap: () => openExternalLink(context, CommunityLinks.staff()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ExperimentalPage extends ConsumerWidget {
  const ExperimentalPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    return AppDetailScaffold(
      title: '实验性功能',
      fallbackLocation: '/settings',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          _Section(
            title: '显示',
            children: <Widget>[
              _SwitchRow(
                label: '横屏体验',
                description:
                    '允许应用根据设备方向进入横屏布局，一级导航会移到侧边。'
                    '关闭后保持竖屏。',
                value: settings.landscapeEnabled,
                onChanged: (bool value) async {
                  try {
                    await ref
                        .read(settingsProvider.notifier)
                        .setLandscapeEnabled(value);
                  } catch (error) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(userMessageFor(error))),
                    );
                  }
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.sm,
                  AppSpacing.page,
                  AppSpacing.lg,
                ),
                child: Text(
                  '这是实验性功能。部分页面在宽屏下仍按单栏展示，旋转时会保留阅读位置。',
                  style: context.text.caption.copyWith(
                    color: context.colors.inkTertiary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class AdvancedPage extends ConsumerWidget {
  const AdvancedPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    return AppDetailScaffold(
      title: '高级设置',
      fallbackLocation: '/settings',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          _Section(
            title: '请求',
            children: <Widget>[
              _SwitchRow(
                label: '每日请求限制',
                description:
                    '默认每天 120 次。关闭后仍保留请求间隔、并发、'
                    '失败退避与 429 处理；今日计数继续记录。',
                value: settings.dailyBudgetEnabled,
                onChanged: (bool value) async {
                  try {
                    await ref
                        .read(settingsProvider.notifier)
                        .setDailyBudgetEnabled(value);
                  } catch (error) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(userMessageFor(error))),
                    );
                  }
                },
              ),
            ],
          ),
          _Section(
            title: '诊断',
            children: <Widget>[
              _SettingRow(
                label: '诊断信息',
                value: '',
                onTap: () => context.push(AppRoutes.settingsDiagnostics),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.sm,
                  AppSpacing.page,
                  AppSpacing.lg,
                ),
                child: Text(
                  '诊断信息只在本机生成与查看，不包含账号、Cookie 或正文。',
                  style: context.text.caption.copyWith(
                    color: context.colors.inkTertiary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class PrivacyPage extends ConsumerWidget {
  const PrivacyPage({super.key});

  static String _shortId(String id) =>
      id.length <= 8 ? id : '${id.substring(0, 8)}…';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    return AppDetailScaffold(
      title: '隐私与统计',
      fallbackLocation: '/settings',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          _Section(
            title: '使用统计',
            children: <Widget>[
              _SwitchRow(
                label: '参与使用统计',
                description:
                    '上报启动与前台次数、打开的词条标识、应用版本与系统平台；'
                    '在应用内登录后同时记录公开用户名。',
                value: settings.analyticsActive,
                onChanged: (bool value) => _toggle(context, ref, value),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.sm,
                  AppSpacing.page,
                  AppSpacing.lg,
                ),
                child: Text(
                  '关闭后立即停止上报。不会上传正文、搜索词、Cookie 或凭据；'
                  '已上报的原始事件会在 90 天内自动删除。',
                  style: context.text.caption.copyWith(
                    color: context.colors.inkTertiary,
                  ),
                ),
              ),
            ],
          ),
          _Section(
            title: '匿名标识',
            children: <Widget>[
              _SettingRow(
                label: '统计标识',
                value: settings.analyticsDeviceId == null
                    ? '尚未生成'
                    : _shortId(settings.analyticsDeviceId!),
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
                    onPressed: settings.analyticsDeviceId == null
                        ? null
                        : () => _reset(context, ref),
                    child: const Text('重置统计标识'),
                  ),
                ),
              ),
            ],
          ),
          _Section(
            title: '说明',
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
        ],
      ),
    );
  }

  Future<void> _toggle(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    try {
      await ref.read(settingsProvider.notifier).setAnalyticsEnabled(value);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userMessageFor(error))));
    }
  }

  Future<void> _reset(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('重置统计标识'),
        content: const Text(
          '重置后将以新的匿名标识上报，历史数据不会与之后的记录关联。',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('重置'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(settingsProvider.notifier).resetAnalyticsDeviceId();
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('统计标识已重置')));
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userMessageFor(error))));
    }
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

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.description,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String description;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.colors.line)),
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.sm,
        AppSpacing.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: context.text.caption.copyWith(fontSize: 13.5),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  description,
                  style: context.text.micro.copyWith(
                    color: context.colors.inkTertiary,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: context.colors.accent,
          ),
        ],
      ),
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
