/// 悬浮底部导航（Direction C+ 正式基线）。
///
/// 视觉上是悬浮胶囊，但作为 `Scaffold.bottomNavigationBar` 预留空间，
/// 不遮挡列表底部内容；尊重 Android 手势/三键导航安全区。
library;

import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../app_motion.dart';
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
    final colors = context.colors;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final labelHeight = MediaQuery.textScalerOf(context).scale(17);
    final itemHeight = <double>[
      48,
      23 + labelHeight + 8,
    ].reduce((double a, double b) => a > b ? a : b);
    final pillHeight = <double>[
      68,
      itemHeight + 10,
    ].reduce((double a, double b) => a > b ? a : b);
    return SafeArea(
      top: false,
      minimum: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: bottomInset > 0 ? 8 : 12,
      ),
      child: Container(
        height: pillHeight,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colors.line.withValues(alpha: 0.9)),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: colors.shadow,
              blurRadius: 26,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          children: <Widget>[
            for (var index = 0; index < destinations.length; index++)
              Expanded(
                child: _NavItem(
                  destination: destinations[index],
                  selected: index == currentIndex,
                  height: itemHeight,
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
    required this.height,
    required this.onTap,
  });

  final AppNavDestination destination;
  final bool selected;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = selected ? colors.accent : colors.inkSecondary;
    final duration = AppMotion.resolve(context, AppMotion.fast);
    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: duration,
          height: height,
          decoration: BoxDecoration(
            color: selected ? colors.accentSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(
                selected ? destination.activeIcon : destination.icon,
                size: 21,
                color: color,
              ),
              const SizedBox(height: 2),
              AnimatedDefaultTextStyle(
                duration: duration,
                style: context.text.micro.copyWith(
                  fontSize: 11.5,
                  color: selected ? colors.ink : colors.inkSecondary,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
                child: Text(destination.label),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
