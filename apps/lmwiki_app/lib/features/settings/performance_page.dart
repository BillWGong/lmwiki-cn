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
import '../../design_system/components/app_detail_scaffold.dart';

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
    return AppDetailScaffold(
      title: '性能与动效',
      fallbackLocation: '/settings',
      actions: <Widget>[
        IconButton(
          tooltip: '恢复默认',
          icon: const Icon(Icons.restart_alt, size: 20),
          onPressed: () async {
            await ref.read(settingsProvider.notifier).resetMotionSettings();
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('已恢复智能匹配与均衡动效。')),
            );
          },
        ),
      ],
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              14,
              AppSpacing.page,
              AppSpacing.sm,
            ),
            child: Text(
              '动效级别会影响页面转场、共享元素与微交互。系统「减少动态效果」'
              '始终优先，开启后应用内动效保持关闭。',
              style: context.text.caption.copyWith(
                color: colors.inkSecondary,
                height: 1.6,
              ),
            ),
          ),
          if (systemReduce)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                0,
                AppSpacing.page,
                AppSpacing.md,
              ),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: colors.surfaceAlt,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.line),
                ),
                child: Text(
                  '系统已开启减少动态效果，动画将直接完成。',
                  style: context.text.micro.copyWith(
                    color: colors.inkSecondary,
                  ),
                ),
              ),
            ),
          _Section(
            title: '模式',
            children: <Widget>[
              for (final mode in PerformanceMode.values)
                _ModeRow(
                  mode: mode,
                  selected: settings.performanceMode == mode,
                  currentLabel: mode == PerformanceMode.smart
                      ? '当前：${effective.label}'
                      : null,
                  deviceHint: mode == PerformanceMode.smart
                      ? device.when(
                          data: (DeviceProfile profile) => profile.available
                              ? null
                              : '无法读取设备信息时按均衡模式运行',
                          loading: () => '正在适配本机…',
                          error: (Object error, StackTrace stack) =>
                              '无法读取设备信息时按均衡模式运行',
                        )
                      : null,
                  onTap: () => ref
                      .read(settingsProvider.notifier)
                      .setPerformanceMode(mode),
                ),
            ],
          ),
          if (settings.performanceMode == PerformanceMode.custom)
            _Section(
              title: '自定义动效',
              children: <Widget>[
                _MotionSwitch(
                  label: '基础页面转场',
                  description: '页面进入与返回的淡入和轻微位移。',
                  value: settings.customMotion.pageTransitions,
                  onChanged: (bool value) => _setCustom(
                    settings.customMotion.copyWith(pageTransitions: value),
                  ),
                ),
                _MotionSwitch(
                  label: '共享元素',
                  description: '图片从缩略图位置放大到全屏，返回时缩回。',
                  value: settings.customMotion.sharedElements,
                  onChanged: (bool value) => _setCustom(
                    settings.customMotion.copyWith(sharedElements: value),
                  ),
                ),
                _MotionSwitch(
                  label: '物理弹性',
                  description: '收藏与列表内容使用轻微回弹曲线。',
                  value: settings.customMotion.springAnimations,
                  onChanged: (bool value) => _setCustom(
                    settings.customMotion.copyWith(springAnimations: value),
                  ),
                ),
                _MotionSwitch(
                  label: '列表渐入',
                  description: '切换动态分类时内容淡入出现。',
                  value: settings.customMotion.listFade,
                  onChanged: (bool value) => _setCustom(
                    settings.customMotion.copyWith(listFade: value),
                  ),
                ),
                _MotionSwitch(
                  label: '品牌刷新动画',
                  description: '下拉刷新使用品牌色反馈。',
                  value: settings.customMotion.brandRefresh,
                  onChanged: (bool value) => _setCustom(
                    settings.customMotion.copyWith(brandRefresh: value),
                  ),
                ),
                _MotionSwitch(
                  label: '背景模糊',
                  description: '底部导航使用半透明模糊背景。',
                  value: settings.customMotion.blurEffects,
                  onChanged: (bool value) => _setCustom(
                    settings.customMotion.copyWith(blurEffects: value),
                  ),
                ),
                _MotionSwitch(
                  label: '微交互',
                  description: '按钮、选中态与加载骨架的轻量反馈。',
                  value: settings.customMotion.microInteractions,
                  onChanged: (bool value) => _setCustom(
                    settings.customMotion.copyWith(microInteractions: value),
                  ),
                ),
                _MotionSwitch(
                  label: '高刷新率适配',
                  description: '允许应用使用设备支持的最高刷新率。',
                  value: settings.customMotion.highRefreshRate,
                  onChanged: (bool value) => _setCustom(
                    settings.customMotion.copyWith(highRefreshRate: value),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    AppSpacing.sm,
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
          _Section(
            title: '预览',
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.sm,
                  AppSpacing.page,
                  AppSpacing.md,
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
                    const SizedBox(height: AppSpacing.sm),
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

class _ModeRow extends StatelessWidget {
  const _ModeRow({
    required this.mode,
    required this.selected,
    required this.onTap,
    this.currentLabel,
    this.deviceHint,
  });

  final PerformanceMode mode;
  final bool selected;
  final VoidCallback onTap;
  final String? currentLabel;
  final String? deviceHint;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: mode.label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.line)),
          ),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            12,
            AppSpacing.page,
            12,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text(
                          mode.label,
                          style: context.text.caption.copyWith(
                            fontSize: 13.5,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                        if (currentLabel != null) ...<Widget>[
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            currentLabel!,
                            style: context.text.micro.copyWith(
                              color: colors.inkTertiary,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      deviceHint ?? mode.description,
                      style: context.text.micro.copyWith(
                        color: colors.inkTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                Icon(Icons.check, size: 17, color: colors.accent)
              else
                const SizedBox(width: 17),
            ],
          ),
        ),
      ),
    );
  }
}

class _MotionSwitch extends StatelessWidget {
  const _MotionSwitch({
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
            AppSpacing.lg,
            AppSpacing.page,
            AppSpacing.xs,
          ),
          child: Text(
            title,
            style: context.text.micro.copyWith(
              color: context.colors.inkTertiary,
              letterSpacing: 0.4,
            ),
          ),
        ),
        ...children,
      ],
    );
  }
}
