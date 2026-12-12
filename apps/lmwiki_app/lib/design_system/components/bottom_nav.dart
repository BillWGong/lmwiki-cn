/// 底部导航（`DESIGN_SYSTEM.md` 4.5）：56 高 + 安全区，5 个文字 + 图标项。
///
/// 选中态用实心图标 + accent 文字；不做悬浮按钮、不使用 Material 的胶囊指示器。
library;

import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../app_motion.dart';
import '../app_spacing.dart';
import '../app_typography.dart';

final class AppNavDestination {
  const AppNavDestination({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.destinations,
    required this.currentIndex,
    required this.onSelected,
  });

  final List<AppNavDestination> destinations;
  final int currentIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    // 系统字号放大时同步增高，避免图标 + 标签被裁切。
    final labelHeight = MediaQuery.textScalerOf(context).scale(18);
    final requiredHeight = 22 + AppSpacing.xxs + labelHeight + AppSpacing.xs;
    final navHeight = requiredHeight > AppSpacing.bottomNav
        ? requiredHeight
        : AppSpacing.bottomNav;
    return Container(
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border(top: BorderSide(color: context.colors.line)),
      ),
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SizedBox(
        height: navHeight,
        child: Row(
          children: <Widget>[
            for (var index = 0; index < destinations.length; index++)
              Expanded(
                child: _NavItem(
                  destination: destinations[index],
                  selected: index == currentIndex,
                  onTap: () => onSelected(index),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final AppNavDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? context.colors.accent
        : context.colors.inkSecondary;
    final duration = AppMotion.resolve(context, AppMotion.fast);
    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            AnimatedSwitcher(
              duration: duration,
              switchInCurve: AppMotion.statusCurve,
              switchOutCurve: AppMotion.statusCurve,
              transitionBuilder: (Widget child, Animation<double> animation) {
                return FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale: Tween<double>(
                      begin: 0.88,
                      end: 1,
                    ).animate(animation),
                    child: child,
                  ),
                );
              },
              child: Icon(
                selected ? destination.activeIcon : destination.icon,
                key: ValueKey<bool>(selected),
                size: 22,
                color: color,
              ),
            ),
            const SizedBox(height: AppSpacing.xxs),
            AnimatedDefaultTextStyle(
              duration: duration,
              style: context.text.micro.copyWith(color: color),
              child: Text(destination.label),
            ),
          ],
        ),
      ),
    );
  }
}
