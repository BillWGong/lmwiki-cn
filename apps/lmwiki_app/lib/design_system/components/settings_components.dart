/// 产品级设置组件：开放分组、细线分隔、克制图标与统一交互。
///
/// 延续 Direction C+ Token：纸面底色、墨色文字、青绿强调。
/// 个人中心与设置体系不再逐组套卡片；只有状态提示、预览与选项面板
/// 这类独立对象才拥有表面，其余内容直接落在纸面上，用字号、留白与细线分层。
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../app_colors.dart';
import '../app_spacing.dart';
import '../app_typography.dart';
import 'app_top_bar.dart';

/// 设置类二级页外壳：统一返回顶栏与安全区。
class SettingsScaffold extends StatelessWidget {
  const SettingsScaffold({
    super.key,
    required this.title,
    required this.child,
    this.fallbackLocation = '/settings',
    this.actions = const <Widget>[],
  });

  final String title;
  final Widget child;
  final String fallbackLocation;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            AppTopBar(
              title: title,
              actions: actions,
              emphasizeTitle: true,
              onBack: () => context.canPop()
                  ? context.pop()
                  : context.go(fallbackLocation),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

/// 分组：直接落在纸面上，靠留白与细线分区，不逐组包卡片。
class SettingsSection extends StatelessWidget {
  const SettingsSection({
    super.key,
    required this.children,
    this.title,
    this.footnote,
    this.dividerIndent = AppSpacing.page,
    this.topSpacing = AppSpacing.xxl,
    this.bare = false,
  });

  final String? title;
  final String? footnote;
  final List<Widget> children;
  final double dividerIndent;
  final double topSpacing;

  /// 为 true 时不插入行分隔线，用于提示条、预览等自由内容。
  final bool bare;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final visible = children
        .where((Widget child) => child is! SizedBox)
        .toList(growable: false);
    if (visible.isEmpty) return const SizedBox.shrink();
    final rows = <Widget>[];
    for (var i = 0; i < visible.length; i++) {
      rows.add(visible[i]);
      if (i != visible.length - 1) {
        rows.add(
          Divider(
            height: 1,
            thickness: 1,
            indent: dividerIndent,
            endIndent: dividerIndent,
            color: colors.line,
          ),
        );
      }
    }
    final body = bare
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: visible,
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rows,
          );
    return Padding(
      padding: EdgeInsets.only(top: topSpacing),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                0,
                AppSpacing.page,
                AppSpacing.xs,
              ),
              child: Text(
                title!,
                style: context.text.bodySmall.copyWith(
                  fontSize: 13.5,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.1,
                  color: colors.inkSecondary,
                ),
              ),
            ),
          body,
          if (footnote != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.sm,
                AppSpacing.page,
                0,
              ),
              child: Text(
                footnote!,
                style: context.text.bodySmall.copyWith(
                  fontSize: 13.5,
                  height: 1.55,
                  color: colors.inkSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 统一设置行：导航、当前值、外部链接或危险操作。
///
/// 图标只是 19px 线形语义提示，不再放进圆角底块，避免重复装饰。
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.title,
    this.subtitle,
    this.value,
    this.leading,
    this.trailing,
    this.onTap,
    this.destructive = false,
    this.showChevron = true,
    this.external = false,
    this.padding = const EdgeInsets.symmetric(
      horizontal: AppSpacing.page,
      vertical: AppSpacing.md,
    ),
  });

  final String title;
  final String? subtitle;
  final String? value;
  final IconData? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;

  /// 仅在有 `onTap` 时生效；外部链接用右上箭头，普通跳转用右尖括号。
  final bool showChevron;
  final bool external;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final foreground = destructive ? colors.danger : colors.ink;
    final hasValue = value != null && value!.isNotEmpty;
    final showArrow = onTap != null && showChevron && trailing == null;
    final hasRight = hasValue || trailing != null || showArrow;
    final row = LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // 右侧状态最多占可用宽度的 42%，长文本省略而不挤压标题。
        final statusMaxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth * 0.42
            : 160.0;
        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: padding,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                if (leading != null) ...<Widget>[
                  Icon(
                    leading,
                    size: 20,
                    color: destructive ? colors.danger : colors.inkSecondary,
                  ),
                  const SizedBox(width: AppSpacing.md),
                ],
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        style: context.text.bodySmall.copyWith(
                          fontSize: 16,
                          height: 1.35,
                          fontWeight: FontWeight.w500,
                          color: foreground,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
                        const SizedBox(height: AppSpacing.xxs),
                        Text(
                          subtitle!,
                          style: context.text.bodySmall.copyWith(
                            fontSize: 13.5,
                            height: 1.45,
                            color: colors.inkSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (hasRight) ...<Widget>[
                  const SizedBox(width: AppSpacing.md),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: statusMaxWidth),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        if (hasValue)
                          Flexible(
                            child: Text(
                              value!,
                              textAlign: TextAlign.end,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall.copyWith(
                                fontSize: 14.5,
                                height: 1.35,
                                color: colors.inkSecondary,
                              ),
                            ),
                          ),
                        if (hasValue && trailing != null)
                          const SizedBox(width: AppSpacing.xs),
                        ?trailing,
                        if (hasValue && showArrow)
                          const SizedBox(width: AppSpacing.xs),
                        if (showArrow)
                          Icon(
                            external ? Icons.north_east : Icons.chevron_right,
                            size: external ? 16 : 20,
                            color: colors.inkTertiary,
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
    final label = subtitle == null || subtitle!.isEmpty
        ? title
        : '$title，$subtitle';
    if (onTap == null) {
      return Semantics(
        label: label,
        value: value,
        child: ExcludeSemantics(child: row),
      );
    }
    return Semantics(
      button: true,
      label: label,
      value: value,
      child: InkWell(onTap: onTap, child: ExcludeSemantics(child: row)),
    );
  }
}

/// 开关行：整行可点，文案可换行，适配大字号与窄屏。
class SettingsSwitchRow extends StatelessWidget {
  const SettingsSwitchRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.leading,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final IconData? leading;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final enabled = onChanged != null;
    return Semantics(
      toggled: value,
      enabled: enabled,
      label: subtitle == null || subtitle!.isEmpty ? title : '$title，$subtitle',
      child: InkWell(
        onTap: enabled ? () => onChanged!(!value) : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 62),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.page,
              vertical: AppSpacing.md,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                if (leading != null) ...<Widget>[
                  Icon(leading, size: 20, color: colors.inkSecondary),
                  const SizedBox(width: AppSpacing.md),
                ],
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        style: context.text.bodySmall.copyWith(
                          fontSize: 16,
                          height: 1.35,
                          fontWeight: FontWeight.w500,
                          color: enabled ? colors.ink : colors.inkTertiary,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
                        const SizedBox(height: AppSpacing.xxs),
                        Text(
                          subtitle!,
                          style: context.text.bodySmall.copyWith(
                            fontSize: 13.5,
                            height: 1.45,
                            color: colors.inkSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                SettingsSwitch(value: value, onChanged: onChanged),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 统一外观的开关：品牌强调色轨道，圆点保留足够对比。
class SettingsSwitch extends StatelessWidget {
  const SettingsSwitch({super.key, required this.value, this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Transform.scale(
      scale: 0.9,
      child: Switch(
        value: value,
        onChanged: onChanged,
        thumbColor: WidgetStateProperty.resolveWith<Color?>((
          Set<WidgetState> states,
        ) {
          if (states.contains(WidgetState.selected)) {
            return dark ? colors.mediaBackdrop : colors.surface;
          }
          return colors.inkTertiary;
        }),
        trackColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.selected)) return colors.accent;
            return colors.surfaceAlt;
          },
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.selected)) return colors.accent;
            return colors.line;
          },
        ),
      ),
    );
  }
}

/// 内联单选行：用于外观、字体、字号、行距等少量固定选项。
class SettingsRadioRow extends StatelessWidget {
  const SettingsRadioRow({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle,
    this.leading,
    this.badge,
  });

  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading;

  /// 标题旁的状态说明（如「当前：均衡模式」）。
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      label: subtitle == null || subtitle!.isEmpty ? title : '$title，$subtitle',
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 58),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.page,
              vertical: AppSpacing.md,
            ),
            child: Row(
              children: <Widget>[
                if (leading != null) ...<Widget>[
                  leading!,
                  const SizedBox(width: AppSpacing.md),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xxs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          Text(
                            title,
                            style: context.text.bodySmall.copyWith(
                              fontSize: 16,
                              height: 1.35,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: colors.ink,
                            ),
                          ),
                          if (badge != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colors.accentSoft,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                badge!,
                                style: context.text.caption.copyWith(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: colors.ink,
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
                        const SizedBox(height: AppSpacing.xxs),
                        Text(
                          subtitle!,
                          style: context.text.bodySmall.copyWith(
                            fontSize: 13.5,
                            height: 1.45,
                            color: colors.inkSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? colors.accent : Colors.transparent,
                    border: Border.all(
                      color: selected ? colors.accent : colors.inkTertiary,
                      width: 1.5,
                    ),
                  ),
                  child: selected
                      ? Icon(
                          Icons.check,
                          size: 14,
                          color: dark ? colors.mediaBackdrop : colors.surface,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 分段选择器：替代原生 ChoiceChip，用于少量互斥数值。
class SettingsSegmented<T> extends StatelessWidget {
  const SettingsSegmented({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    required this.labelOf,
  });

  final List<T> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final String Function(T value) labelOf;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: AppRadius.borderInput,
      ),
      child: Row(
        children: <Widget>[
          for (final option in options)
            Expanded(
              child: Semantics(
                button: true,
                selected: option == selected,
                label: labelOf(option),
                child: InkWell(
                  borderRadius: BorderRadius.circular(7),
                  onTap: () => onSelected(option),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: option == selected
                          ? colors.ink
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      labelOf(option),
                      style: context.text.bodySmall.copyWith(
                        fontSize: 14.5,
                        fontWeight: option == selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: option == selected
                            ? colors.paper
                            : colors.inkSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 内联提示 / 状态条：信息、成功、警告、错误统一形态。
enum SettingsStatusTone { info, success, warning, error }

class SettingsStatusBanner extends StatelessWidget {
  const SettingsStatusBanner({
    super.key,
    required this.message,
    this.tone = SettingsStatusTone.info,
    this.title,
    this.actionLabel,
    this.onAction,
    this.leading,
  });

  final String? title;
  final String message;
  final SettingsStatusTone tone;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final toneColor = switch (tone) {
      SettingsStatusTone.info => colors.info,
      SettingsStatusTone.success => colors.success,
      SettingsStatusTone.warning => colors.warning,
      SettingsStatusTone.error => colors.danger,
    };
    final icon = switch (tone) {
      SettingsStatusTone.info => Icons.info_outline,
      SettingsStatusTone.success => Icons.check_circle_outline,
      SettingsStatusTone.warning => Icons.warning_amber_rounded,
      SettingsStatusTone.error => Icons.error_outline,
    };
    return ClipRRect(
      borderRadius: AppRadius.borderL,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(width: 3, color: toneColor),
            Expanded(
              child: Container(
                color: colors.surfaceAlt,
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    leading ??
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Icon(icon, size: 19, color: toneColor),
                        ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          if (title != null) ...<Widget>[
                            Text(
                              title!,
                              style: context.text.bodySmall.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: colors.ink,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xxs),
                          ],
                          Text(
                            message,
                            style: context.text.bodySmall.copyWith(
                              fontSize: 14,
                              height: 1.55,
                              color: colors.inkSecondary,
                            ),
                          ),
                          if (actionLabel != null && onAction != null) ...<Widget>[
                            const SizedBox(height: AppSpacing.xs),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                onPressed: onAction,
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  minimumSize: const Size(0, 40),
                                  tapTargetSize: MaterialTapTargetSize.padded,
                                ),
                                child: Text(actionLabel!),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 分组说明文字（默认随 SettingsSection 的 footnote 一起使用）。
class SettingsFootnote extends StatelessWidget {
  const SettingsFootnote(this.text, {super.key, this.top = AppSpacing.sm});

  final String text;
  final double top;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.page,
        top,
        AppSpacing.page,
        0,
      ),
      child: Text(
        text,
        style: context.text.bodySmall.copyWith(
          fontSize: 13.5,
          height: 1.55,
          color: context.colors.inkSecondary,
        ),
      ),
    );
  }
}

/// 紧凑空状态：用于列表底部或面板内，不占用整屏。
class SettingsEmptyHint extends StatelessWidget {
  const SettingsEmptyHint({
    super.key,
    required this.icon,
    required this.title,
    this.hint,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? hint;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.page,
        vertical: AppSpacing.xl,
      ),
      child: Column(
        children: <Widget>[
          Icon(icon, size: 28, color: colors.inkTertiary),
          const SizedBox(height: AppSpacing.md),
          Text(
            title,
            textAlign: TextAlign.center,
            style: context.text.bodySmall.copyWith(
              fontSize: 15.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (hint != null) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            Text(
              hint!,
              textAlign: TextAlign.center,
              style: context.text.bodySmall.copyWith(
                fontSize: 13.5,
                height: 1.5,
                color: colors.inkSecondary,
              ),
            ),
          ],
          if (actionLabel != null && onAction != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

/// 底部面板统一容器：标题、说明与安全区/输入法留白。
class SettingsSheet extends StatelessWidget {
  const SettingsSheet({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.scrollable = false,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.xs,
            AppSpacing.page,
            AppSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: context.text.heading.copyWith(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (subtitle != null) ...<Widget>[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  subtitle!,
                  style: context.text.bodySmall.copyWith(
                    fontSize: 14,
                    height: 1.5,
                    color: colors.inkSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
        Flexible(child: child),
      ],
    );
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: scrollable
            ? SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                child: body,
              )
            : Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                child: body,
              ),
      ),
    );
  }
}

/// 底部单选/列表面板的一项。
class SettingsSheetOption<T> {
  const SettingsSheetOption({
    required this.value,
    required this.label,
    this.subtitle,
    this.leading,
  });

  final T value;
  final String label;
  final String? subtitle;
  final Widget? leading;
}

/// 通用选项底部面板：单选、浏览器选择等。
Future<T?> showSettingsOptionSheet<T>({
  required BuildContext context,
  required String title,
  String? subtitle,
  required List<SettingsSheetOption<T>> options,
  required T? selected,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) {
      return SettingsSheet(
        title: title,
        subtitle: subtitle,
        scrollable: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final option in options)
              _SheetOptionRow<T>(
                option: option,
                selected: option.value == selected,
                onTap: () => Navigator.of(sheetContext).pop(option.value),
              ),
          ],
        ),
      );
    },
  );
}

class _SheetOptionRow<T> extends StatelessWidget {
  const _SheetOptionRow({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final SettingsSheetOption<T> option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: true,
      selected: selected,
      label: option.subtitle == null
          ? option.label
          : '${option.label}，${option.subtitle}',
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 58),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.page,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              children: <Widget>[
                if (option.leading != null) ...<Widget>[
                  option.leading!,
                  const SizedBox(width: AppSpacing.md),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        option.label,
                        style: context.text.bodySmall.copyWith(
                          fontSize: 16,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: colors.ink,
                        ),
                      ),
                      if (option.subtitle != null &&
                          option.subtitle!.isNotEmpty) ...<Widget>[
                        const SizedBox(height: AppSpacing.xxs),
                        Text(
                          option.subtitle!,
                          style: context.text.bodySmall.copyWith(
                            fontSize: 13.5,
                            height: 1.45,
                            color: colors.inkSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (selected) ...<Widget>[
                  const SizedBox(width: AppSpacing.sm),
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.accent,
                    ),
                    child: Icon(
                      Icons.check,
                      size: 14,
                      color: dark ? colors.mediaBackdrop : colors.surface,
                    ),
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

/// 危险操作确认：统一文案层级与按钮对比度。
Future<bool> showSettingsConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = '确定',
  String cancelLabel = '取消',
  bool destructive = false,
}) async {
  final colors = context.colors;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      titlePadding: const EdgeInsets.fromLTRB(
        AppSpacing.xxl,
        AppSpacing.xxl,
        AppSpacing.xxl,
        AppSpacing.sm,
      ),
      contentPadding: const EdgeInsets.fromLTRB(
        AppSpacing.xxl,
        0,
        AppSpacing.xxl,
        AppSpacing.lg,
      ),
      actionsPadding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      title: Text(
        title,
        style: dialogContext.text.heading.copyWith(
          fontSize: 19,
          fontWeight: FontWeight.w600,
        ),
      ),
      content: Text(
        message,
        style: dialogContext.text.bodySmall.copyWith(
          fontSize: 14.5,
          height: 1.6,
          color: colors.inkSecondary,
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(cancelLabel),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: colors.danger,
                  foregroundColor: colors.paper,
                )
              : null,
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// 单按钮提示对话框（无破坏性操作）。
Future<void> showSettingsMessage(
  BuildContext context, {
  required String title,
  required String message,
  String buttonLabel = '知道了',
}) {
  final colors = context.colors;
  return showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(
        title,
        style: dialogContext.text.heading.copyWith(
          fontSize: 19,
          fontWeight: FontWeight.w600,
        ),
      ),
      content: Text(
        message,
        style: dialogContext.text.bodySmall.copyWith(
          fontSize: 14.5,
          height: 1.6,
          color: colors.inkSecondary,
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(buttonLabel),
        ),
      ],
    ),
  );
}
