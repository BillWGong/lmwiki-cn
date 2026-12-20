/// 性能与动效设置：模式选择、自定义开关、效果预览与恢复默认。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../bootstrap/app_providers.dart';
import '../../core/app_settings.dart';
import '../../core/motion_profile.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_motion.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/settings_components.dart';

class PerformancePage extends ConsumerStatefulWidget {
  const PerformancePage({super.key});

  @override
  ConsumerState<PerformancePage> createState() => _PerformancePageState();
}

class _PerformancePageState extends ConsumerState<PerformancePage> {
  bool _previewEnd = false;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final config = ref.watch(motionConfigProvider);
    final effective = ref.watch(effectivePerformanceModeProvider);
    final device = ref.watch(deviceProfileProvider);
    final systemReduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final colors = context.colors;
    return SettingsScaffold(
      title: '性能与动效',
      actions: <Widget>[
        IconButton(
          tooltip: '恢复默认',
          icon: const Icon(Icons.restart_alt, size: 20),
          onPressed: () async {
            await ref.read(settingsProvider.notifier).resetMotionSettings();
            if (!context.mounted) return;
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('已恢复智能匹配与均衡动效。')));
          },
        ),
      ],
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
            child: Text(
              '系统「减少动态效果」始终优先于应用内设置。',
              style: context.text.caption.copyWith(
                fontSize: 13.5,
                color: colors.inkSecondary,
                height: 1.55,
              ),
            ),
          ),
          if (systemReduce)
            const Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.md,
                AppSpacing.page,
                0,
              ),
              child: SettingsStatusBanner(
                tone: SettingsStatusTone.warning,
                message: '系统已开启减少动态效果，动画将直接完成。',
              ),
            ),
          SettingsSection(
            title: '模式',
            children: <Widget>[
              for (final mode in PerformanceMode.values)
                SettingsRadioRow(
                  title: mode.label,
                  badge: mode == PerformanceMode.smart
                      ? '当前：${effective.label}'
                      : null,
                  subtitle: mode == PerformanceMode.smart
                      ? device.when(
                          data: (DeviceProfile profile) =>
                              profile.available ? mode.description : '无法读取设备信息时按均衡模式运行',
                          loading: () => '正在适配本机…',
                          error: (Object error, StackTrace stack) =>
                              '无法读取设备信息时按均衡模式运行',
                        )
                      : mode.description,
                  selected: settings.performanceMode == mode,
                  onTap: () =>
                      ref.read(settingsProvider.notifier).setPerformanceMode(mode),
                ),
            ],
          ),
          if (settings.performanceMode == PerformanceMode.custom)
            SettingsSection(
              title: '自定义动效',
              children: <Widget>[
                SettingsSwitchRow(
                  title: '基础页面转场',
                  subtitle: '页面进入与返回的淡入和轻微位移。',
                  value: settings.customMotion.pageTransitions,
                  onChanged: (bool value) => _setCustom(
                    settings.customMotion.copyWith(pageTransitions: value),
                  ),
                ),
                SettingsSwitchRow(
                  title: '共享元素',
                  subtitle: '图片从缩略图位置放大到全屏，返回时缩回。',
                  value: settings.customMotion.sharedElements,
                  onChanged: (bool value) => _setCustom(
                    settings.customMotion.copyWith(sharedElements: value),
                  ),
                ),
                SettingsSwitchRow(
                  title: '物理弹性',
                  subtitle: '收藏与列表内容使用轻微回弹曲线。',
                  value: settings.customMotion.springAnimations,
                  onChanged: (bool value) => _setCustom(
                    settings.customMotion.copyWith(springAnimations: value),
                  ),
                ),
                SettingsSwitchRow(
                  title: '列表渐入',
                  subtitle: '切换动态分类时内容淡入出现。',
                  value: settings.customMotion.listFade,
                  onChanged: (bool value) => _setCustom(
                    settings.customMotion.copyWith(listFade: value),
                  ),
                ),
                SettingsSwitchRow(
                  title: '品牌刷新动画',
                  subtitle: '下拉刷新使用品牌色反馈。',
                  value: settings.customMotion.brandRefresh,
                  onChanged: (bool value) => _setCustom(
                    settings.customMotion.copyWith(brandRefresh: value),
                  ),
                ),
                SettingsSwitchRow(
                  title: '背景模糊',
                  subtitle: '底部导航使用半透明模糊背景。',
                  value: settings.customMotion.blurEffects,
                  onChanged: (bool value) => _setCustom(
                    settings.customMotion.copyWith(blurEffects: value),
                  ),
                ),
                SettingsSwitchRow(
                  title: '微交互',
                  subtitle: '按钮、选中态与加载骨架的轻量反馈。',
                  value: settings.customMotion.microInteractions,
                  onChanged: (bool value) => _setCustom(
                    settings.customMotion.copyWith(microInteractions: value),
                  ),
                ),
                SettingsSwitchRow(
                  title: '高刷新率适配',
                  subtitle: '允许应用使用设备支持的最高刷新率。',
                  value: settings.customMotion.highRefreshRate,
                  onChanged: (bool value) => _setCustom(
                    settings.customMotion.copyWith(highRefreshRate: value),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    AppSpacing.md,
                    AppSpacing.page,
                    AppSpacing.md,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      onPressed: () => _setCustom(MotionConfig.balanced),
                      child: const Text('恢复均衡默认'),
                    ),
                  ),
                ),
              ],
            ),
          SettingsSection(
            title: '预览',
            footnote: '预览使用当前模式的真实动效时长；系统减少动态效果时动画会直接完成。',
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.page,
                  vertical: AppSpacing.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Container(
                      height: 76,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceAlt,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colors.line),
                      ),
                      child: AnimatedAlign(
                        alignment: _previewEnd
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        duration: AppMotion.resolve(context, AppMotion.page),
                        curve: config.springAnimations
                            ? Curves.easeOutBack
                            : AppMotion.pageCurve,
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: colors.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            setState(() => _previewEnd = !_previewEnd),
                        icon: const Icon(Icons.play_arrow, size: 16),
                        label: const Text('播放预览'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _setCustom(MotionConfig config) =>
      ref.read(settingsProvider.notifier).setCustomMotion(config);
}
