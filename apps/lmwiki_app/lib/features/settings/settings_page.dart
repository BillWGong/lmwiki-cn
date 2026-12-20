/// 设置：完整的配置入口，按使用体验、通知、网络、数据与隐私、应用、高级组织。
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
import '../../design_system/components/archive_mark.dart';
import '../../design_system/components/settings_components.dart';
import '../../navigation/routes.dart';
import '../community/official_web_entry.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final status = ref.watch(syncStatusProvider).value;
    return SettingsScaffold(
      title: '设置',
      fallbackLocation: AppRoutes.me,
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          SettingsSection(
            title: '使用体验',
            topSpacing: AppSpacing.md,
            children: <Widget>[
              SettingsRow(
                leading: Icons.palette_outlined,
                title: '外观',
                value: settings.theme.label,
                onTap: () => context.push(AppRoutes.settingsAppearance),
              ),
              SettingsRow(
                leading: Icons.format_size,
                title: '阅读',
                value:
                    '${settings.readingFont.label}·${settings.readingScale.label}',
                onTap: () => context.push(AppRoutes.settingsReading),
              ),
              SettingsRow(
                leading: Icons.speed,
                title: '性能与动效',
                value: settings.performanceMode.label,
                onTap: () => context.push(AppRoutes.settingsPerformance),
              ),
            ],
          ),
          SettingsSection(
            title: '通知',
            children: <Widget>[
              SettingsRow(
                leading: Icons.notifications_none,
                title: '通知与订阅',
                value: settings.subscribedTags.isEmpty
                    ? '未订阅'
                    : '${settings.subscribedTags.length} 个',
                onTap: () => context.push(AppRoutes.settingsNotifications),
              ),
            ],
          ),
          SettingsSection(
            title: '网络',
            children: <Widget>[
              SettingsRow(
                leading: Icons.public,
                title: '网页浏览',
                value: settings.webOpenMode.label,
                onTap: () => context.push(AppRoutes.settingsWeb),
              ),
              SettingsRow(
                leading: Icons.sync,
                title: '网络与同步',
                value: status?.lastSyncedAt == null
                    ? '尚未同步'
                    : SettingsPage.formatTime(status!.lastSyncedAt!),
                onTap: () => context.push(AppRoutes.settingsNetwork),
              ),
            ],
          ),
          SettingsSection(
            title: '数据与隐私',
            children: <Widget>[
              SettingsRow(
                leading: Icons.folder_outlined,
                title: '存储与缓存',
                onTap: () => context.push(AppRoutes.settingsStorage),
              ),
              SettingsRow(
                leading: Icons.shield_outlined,
                title: '隐私与统计',
                value: settings.analyticsActive ? '统计已开启' : '统计未开启',
                onTap: () => context.push(AppRoutes.settingsPrivacy),
              ),
            ],
          ),
          SettingsSection(
            title: '应用',
            children: <Widget>[
              SettingsRow(
                leading: Icons.system_update_alt_outlined,
                title: '检查更新',
                value: '版本 ${AppInfo.version}',
                onTap: () => context.push(AppRoutes.settingsUpdate),
              ),
            ],
          ),
          SettingsSection(
            title: '高级',
            children: <Widget>[
              SettingsRow(
                leading: Icons.tune,
                title: '高级设置',
                onTap: () => context.push(AppRoutes.settingsAdvanced),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String formatTime(DateTime time) {
    final local = time.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.year}-$month-$day $hour:$minute';
  }

  static Future<WebOpenMode?> pickWebOpenMode(
    BuildContext context,
    WebOpenMode current,
  ) {
    return showSettingsOptionSheet<WebOpenMode>(
      context: context,
      title: '网页打开方式',
      subtitle: '视频播放器始终保持内置播放。',
      selected: current,
      options: <SettingsSheetOption<WebOpenMode>>[
        for (final mode in WebOpenMode.values)
          SettingsSheetOption<WebOpenMode>(
            value: mode,
            label: mode.label,
            subtitle: switch (mode) {
              WebOpenMode.inApp => '在应用内打开，可直接验证官方登录状态',
              WebOpenMode.customTabs => '调用支持内嵌窗口的浏览器，保留浏览器地址栏',
              WebOpenMode.external => '交给系统默认浏览器打开',
            },
          ),
      ],
    );
  }

  static Future<void> pickBrowser(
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
      await showSettingsMessage(
        context,
        title: '没有检测到浏览器',
        message: mode == WebOpenMode.customTabs
            ? '手机上暂时没有支持内嵌窗口的浏览器，将使用系统默认方式。'
            : '手机上暂时没有可处理网页的浏览器。',
      );
      return;
    }
    final currentPackage =
        ref.read(settingsProvider).value?.webBrowserPackage ?? '';
    final selected = await showSettingsOptionSheet<String>(
      context: context,
      title: '选择浏览器',
      selected: currentPackage,
      options: <SettingsSheetOption<String>>[
        const SettingsSheetOption<String>(
          value: '',
          label: '系统默认',
          subtitle: '始终跟随系统当前设置',
        ),
        for (final option in options)
          SettingsSheetOption<String>(
            value: option.package,
            label: option.label,
            subtitle: option.isDefault ? '系统默认浏览器' : null,
          ),
      ],
    );
    if (selected == null) return;
    await ref
        .read(settingsProvider.notifier)
        .setWebBrowserPackage(selected.isEmpty ? null : selected);
  }

  static Future<void> editSubscriptions(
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
            void addTag(String raw) {
              final tag = raw.trim();
              if (tag.isEmpty || tags.contains(tag)) return;
              setState(() => tags = <String>[...tags, tag]);
              controller.clear();
            }

            return SettingsSheet(
              title: '标签订阅',
              subtitle: '输入站内标签，用于筛选社区动态。',
              scrollable: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (tags.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: Text(
                          '还没有订阅标签，在下方添加。',
                          style: context.text.bodySmall.copyWith(
                            fontSize: 14,
                            color: context.colors.inkSecondary,
                          ),
                        ),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: <Widget>[
                            for (final tag in tags)
                              _TagPill(
                                label: tag,
                                onRemove: () => setState(
                                  () => tags = <String>[
                                    ...tags.where((String item) => item != tag),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    TextField(
                      controller: controller,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        labelText: '添加标签',
                        hintText: '例如：部分发现',
                        suffixIcon: IconButton(
                          tooltip: '添加',
                          icon: const Icon(Icons.add, size: 20),
                          onPressed: () => addTag(controller.text),
                        ),
                      ),
                      onSubmitted: addTag,
                    ),
                    const SizedBox(height: AppSpacing.xl),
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
}

class _TagPill extends StatelessWidget {
  const _TagPill({required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.only(left: AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            label,
            style: context.text.bodySmall.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: colors.ink,
            ),
          ),
          Semantics(
            button: true,
            label: '移除 $label',
            child: InkWell(
              borderRadius: BorderRadius.circular(9),
              onTap: onRemove,
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.close,
                  size: 15,
                  color: colors.inkSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AppearancePage extends ConsumerWidget {
  const AppearancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    Future<void> setTheme(ThemePreference value) async {
      try {
        await ref.read(settingsProvider.notifier).setTheme(value);
      } catch (error) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(userMessageFor(error))));
      }
    }

    return SettingsScaffold(
      title: '外观',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          SettingsSection(
            title: '主题',
            topSpacing: AppSpacing.md,
            children: <Widget>[
              for (final option in ThemePreference.values)
                SettingsRadioRow(
                  leading: _ThemeSwatch(option: option),
                  title: option.label,
                  selected: settings.theme == option,
                  onTap: () => setTheme(option),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 主题示意：用真实的明暗纸面与墨色画一个 24px 小样，帮助快速识别。
class _ThemeSwatch extends StatelessWidget {
  const _ThemeSwatch({required this.option});

  final ThemePreference option;

  @override
  Widget build(BuildContext context) {
    final border = context.colors.inkTertiary.withValues(alpha: 0.55);
    Widget face(AppColors colors) => ColoredBox(
      color: colors.paper,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final width = constraints.maxWidth;
          return Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Container(
                width: width * 0.55,
                height: 2,
                decoration: BoxDecoration(
                  color: colors.ink,
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
              const SizedBox(height: 3),
              Container(
                width: width * 0.34,
                height: 2,
                decoration: BoxDecoration(
                  color: colors.inkSecondary,
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
            ],
          );
        },
      ),
    );
    return ExcludeSemantics(
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: border, width: 1),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: switch (option) {
            ThemePreference.light => face(AppColors.light),
            ThemePreference.dark => face(AppColors.dark),
            ThemePreference.system => Row(
              children: <Widget>[
                Expanded(child: face(AppColors.light)),
                Expanded(child: face(AppColors.dark)),
              ],
            ),
          },
        ),
      ),
    );
  }
}

class ReadingPage extends ConsumerWidget {
  const ReadingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final notifier = ref.read(settingsProvider.notifier);
    return SettingsScaffold(
      title: '阅读',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.md,
              AppSpacing.page,
              0,
            ),
            child: _ReadingPreview(settings: settings),
          ),
          SettingsSection(
            title: '正文字体',
            children: <Widget>[
              for (final font in ReadingFont.values)
                SettingsRadioRow(
                  title: font.label,
                  selected: settings.readingFont == font,
                  onTap: () => notifier.setReadingFont(font),
                ),
            ],
          ),
          SettingsSection(
            title: '正文字号',
            bare: true,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.page,
                ),
                child: SettingsSegmented<ReadingScale>(
                  options: ReadingScale.values,
                  selected: settings.readingScale,
                  labelOf: (ReadingScale value) => value.label,
                  onSelected: notifier.setReadingScale,
                ),
              ),
            ],
          ),
          SettingsSection(
            title: '行距',
            bare: true,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.page,
                ),
                child: SettingsSegmented<ReadingLineHeight>(
                  options: ReadingLineHeight.values,
                  selected: settings.readingLineHeight,
                  labelOf: (ReadingLineHeight value) => value.label,
                  onSelected: notifier.setReadingLineHeight,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 阅读预览：用当前字体、字号与行距实时渲染一小段正文。
class _ReadingPreview extends StatelessWidget {
  const _ReadingPreview({required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final family = settings.readingFont == ReadingFont.serif
        ? AppFontFamilies.serif
        : AppFontFamilies.ui;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadius.borderL,
        border: Border.all(color: colors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const ArchiveMark(size: 15),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  '阅读预览',
                  style: context.text.bodySmall.copyWith(
                    fontSize: 13,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
                    color: colors.inkSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            '失传媒体档案馆记录那些曾经存在、如今却难以找到的影像与声音。',
            style: TextStyle(
              fontFamily: family.first,
              fontFamilyFallback: family,
              fontSize: 16 * settings.readingScale.factor,
              height: settings.readingLineHeight.factor,
              fontWeight: FontWeight.w400,
              color: colors.ink,
            ),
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
    return SettingsScaffold(
      title: '网页浏览',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          SettingsSection(
            title: '打开方式',
            topSpacing: AppSpacing.lg,
            children: <Widget>[
              for (final mode in WebOpenMode.values)
                SettingsRadioRow(
                  title: mode.label,
                  subtitle: switch (mode) {
                    WebOpenMode.inApp => '在应用内打开官方页面，可验证登录状态',
                    WebOpenMode.customTabs => '调用支持内嵌窗口的浏览器',
                    WebOpenMode.external => '交给系统默认浏览器打开',
                  },
                  selected: settings.webOpenMode == mode,
                  onTap: () async {
                    await ref
                        .read(settingsProvider.notifier)
                        .setWebOpenMode(mode);
                    if (!context.mounted) return;
                    if (mode != WebOpenMode.inApp) {
                      await SettingsPage.pickBrowser(context, ref, mode);
                    }
                  },
                ),
            ],
          ),
          SettingsSection(
            title: '浏览器',
            footnote: '浏览器中的登录状态不会同步到应用，应用也不会读取其中的内容。',
            children: <Widget>[
              SettingsRow(
                leading: Icons.language_outlined,
                title: '使用的浏览器',
                value: settings.webBrowserPackage == null
                    ? '系统默认'
                    : '已指定',
                onTap: () => SettingsPage.pickBrowser(
                  context,
                  ref,
                  settings.webOpenMode,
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
    final busy = status?.busy ?? false;
    return SettingsScaffold(
      title: '网络与同步',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          SettingsSection(
            title: '词条目录',
            topSpacing: AppSpacing.lg,
            children: <Widget>[
              SettingsRow(
                leading: Icons.schedule,
                title: '上次同步',
                value: status?.lastSyncedAt == null
                    ? '尚未同步'
                    : SettingsPage.formatTime(status!.lastSyncedAt!),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.xs,
                  AppSpacing.page,
                  AppSpacing.md,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : () => _syncNow(context, ref, status),
                    icon: busy
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 1.6),
                          )
                        : const Icon(Icons.refresh, size: 17),
                    label: Text(busy ? '同步中…' : '立即同步'),
                  ),
                ),
              ),
            ],
          ),
          SettingsSection(
            title: '诊断',
            footnote: '诊断不读取账号、登录凭据或正文。',
            children: <Widget>[
              SettingsRow(
                leading: Icons.network_check,
                title: '网络诊断',
                onTap: () =>
                    context.push(AppRoutes.settingsNetworkDiagnostics),
              ),
              SettingsRow(
                leading: Icons.tune,
                title: '高级设置',
                onTap: () => context.push(AppRoutes.settingsAdvanced),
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userMessageFor(error))));
    }
  }
}

class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    return SettingsScaffold(
      title: '通知与订阅',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          SettingsSection(
            title: '标签订阅',
            topSpacing: AppSpacing.lg,
            footnote: '本版本不发送系统推送。',
            children: <Widget>[
              SettingsRow(
                leading: Icons.tag,
                title: '订阅标签',
                value: settings.subscribedTags.isEmpty
                    ? '未订阅'
                    : '${settings.subscribedTags.length} 个',
                onTap: () => SettingsPage.editSubscriptions(
                  context,
                  ref,
                  settings,
                ),
              ),
            ],
          ),
          SettingsSection(
            title: '论坛提醒',
            footnote: '提醒由 Wikidot 官方页面管理，应用不读取或代为提交。',
            children: <Widget>[
              SettingsRow(
                leading: Icons.notifications_outlined,
                title: '官方提醒设置',
                external: true,
                onTap: () => openExternalLink(
                  context,
                  CommunityLinks.forumNotifications(),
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
    return SettingsScaffold(
      title: '帮助与反馈',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          SettingsSection(
            title: '社区',
            topSpacing: AppSpacing.lg,
            children: <Widget>[
              SettingsRow(
                leading: Icons.forum_outlined,
                title: '论坛与讨论',
                onTap: () => context.push(AppRoutes.forum),
              ),
              SettingsRow(
                leading: Icons.edit_note,
                title: '本地草稿编辑器',
                onTap: () => context.push(AppRoutes.editorPage()),
              ),
            ],
          ),
          SettingsSection(
            title: '站务与规则',
            children: <Widget>[
              SettingsRow(
                leading: Icons.policy_outlined,
                title: '站规与联系站务',
                external: true,
                onTap: () => openExternalLink(context, CommunityLinks.siteRules()),
              ),
              SettingsRow(
                leading: Icons.support_agent_outlined,
                title: '联系站务',
                external: true,
                onTap: () => openExternalLink(context, CommunityLinks.staff()),
              ),
            ],
          ),
          SettingsSection(
            title: '应用反馈',
            footnote: '请勿在公开 Issue 中附带账号密码、登录凭据或 API Key。',
            children: <Widget>[
              SettingsRow(
                leading: Icons.bug_report_outlined,
                title: 'GitHub Issues',
                external: true,
                onTap: () =>
                    openExternalLink(context, Uri.parse(AppInfo.issuesUrl)),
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
    return SettingsScaffold(
      title: '实验性功能',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          SettingsSection(
            title: '显示',
            topSpacing: AppSpacing.lg,
            children: <Widget>[
              SettingsSwitchRow(
                leading: Icons.screen_rotation_outlined,
                title: '横屏体验',
                subtitle: '允许应用根据设备方向进入横屏布局，一级导航会移到侧边。关闭后保持竖屏。',
                value: settings.landscapeEnabled,
                onChanged: (bool value) async {
                  try {
                    await ref
                        .read(settingsProvider.notifier)
                        .setLandscapeEnabled(value);
                  } catch (error) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text(userMessageFor(error))));
                  }
                },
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
    return SettingsScaffold(
      title: '高级设置',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          SettingsSection(
            title: '请求限制',
            topSpacing: AppSpacing.lg,
            children: <Widget>[
              SettingsSwitchRow(
                leading: Icons.speed,
                title: '每日请求限制',
                subtitle: '默认每天 120 次。关闭后仍保留请求间隔与失败重试。',
                value: settings.dailyBudgetEnabled,
                onChanged: (bool value) async {
                  try {
                    await ref
                        .read(settingsProvider.notifier)
                        .setDailyBudgetEnabled(value);
                  } catch (error) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text(userMessageFor(error))));
                  }
                },
              ),
            ],
          ),
          SettingsSection(
            title: '实验性功能',
            children: <Widget>[
              SettingsRow(
                leading: Icons.screen_rotation_outlined,
                title: '横屏体验',
                value: settings.landscapeEnabled ? '已开启' : '已关闭',
                onTap: () => context.push(AppRoutes.settingsExperimental),
              ),
            ],
          ),
          SettingsSection(
            title: '诊断',
            footnote: '诊断信息只在本机生成，不包含账号、登录凭据或正文。',
            children: <Widget>[
              SettingsRow(
                leading: Icons.monitor_heart_outlined,
                title: '诊断信息',
                onTap: () => context.push(AppRoutes.settingsDiagnostics),
              ),
              SettingsRow(
                leading: Icons.network_check,
                title: '网络诊断',
                onTap: () =>
                    context.push(AppRoutes.settingsNetworkDiagnostics),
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
    final colors = context.colors;
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final active = settings.analyticsActive;
    final deviceId = settings.analyticsDeviceId;
    return SettingsScaffold(
      title: '隐私与统计',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.md,
              AppSpacing.page,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  active ? '使用情况统计已开启' : '使用情况统计未开启',
                  style: context.text.heading.copyWith(
                    fontSize: 20,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  active
                      ? '仅在首次启动明确同意后上报；可随时关闭，关闭后立即停止上报。'
                      : '未同意或已关闭，不会上报任何使用事件。',
                  style: context.text.bodySmall.copyWith(
                    fontSize: 14,
                    height: 1.5,
                    color: colors.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
          SettingsSection(
            topSpacing: AppSpacing.xl,
            bare: true,
            children: <Widget>[
              SettingsSwitchRow(
                title: '参与使用情况统计',
                subtitle: '关闭后立即停止上报并清空待发队列。',
                value: active,
                onChanged: (bool value) => _toggle(context, ref, value),
              ),
            ],
          ),
          SettingsSection(
            title: '上报内容',
            footnote:
                '登录后的公开用户名会与统计标识同时记录，因此登录用户的数据并非完全匿名。'
                '不会上传正文、搜索词、密码、登录凭据或 Cookie；原始事件保留 90 天后自动删除。',
            children: const <Widget>[
              SettingsRow(
                title: '使用事件',
                subtitle: '应用启动、回到前台、打开词条',
                showChevron: false,
              ),
              SettingsRow(
                title: '设备与版本',
                subtitle: '应用版本、系统平台、统计标识',
                showChevron: false,
              ),
              SettingsRow(
                title: '公开账号',
                subtitle: '应用内确认登录后记录公开用户名',
                showChevron: false,
              ),
            ],
          ),
          SettingsSection(
            topSpacing: AppSpacing.xl,
            bare: true,
            children: <Widget>[
              SettingsRow(
                title: '统计标识',
                subtitle: '随机生成；重置后新事件使用新标识，旧事件仍保留至 90 天期满。',
                value: deviceId == null ? '尚未生成' : _shortId(deviceId),
                showChevron: false,
              ),
              if (deviceId != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    AppSpacing.xs,
                    AppSpacing.page,
                    AppSpacing.md,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      onPressed: () => _reset(context, ref),
                      child: const Text('重置统计标识'),
                    ),
                  ),
                ),
            ],
          ),
          SettingsSection(
            topSpacing: AppSpacing.xl,
            children: <Widget>[
              SettingsRow(
                leading: Icons.privacy_tip_outlined,
                title: '隐私政策',
                onTap: () => context.push(AppRoutes.legalDocument('privacy')),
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
    final confirmed = await showSettingsConfirm(
      context,
      title: '重置统计标识',
      message: '重置后新事件将使用新的统计标识，旧事件仍保留至 90 天期满。',
      confirmLabel: '重置',
    );
    if (!confirmed) return;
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
