/// 悬浮底部导航（Direction C+ 正式基线）。
///
/// 视觉上是轻量胶囊：58 高、19px 图标、10px 标签、无选中底色，
/// 仅用强调色与 3px 圆点标记当前项；触控区域仍是整个胶囊高度。
/// 作为 `Scaffold.bottomNavigationBar` 预留空间，不遮挡列表底部内容。
library;

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../app_motion.dart';
import '../app_typography.dart';

final class AppNavDestination {
  const AppNavDestination({required this.label, required this.icon});

  final String label;
  final IconData icon;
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
    final labelHeight = MediaQuery.textScalerOf(context).scale(14);
    final pillHeight = <double>[
      58,
      19 + 3 + labelHeight + 18,
    ].reduce((double a, double b) => a > b ? a : b);
    return SafeArea(
      top: false,
      minimum: EdgeInsets.only(
        left: 14,
        right: 14,
        bottom: bottomInset > 0 ? 8 : 12,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            height: pillHeight,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: colors.surface.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.line),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: colors.shadow,
                  blurRadius: 24,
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
                      onTap: () => onSelected(index),
                    ),
                  ),
              ],
            ),
          ),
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
    final colors = context.colors;
    final color = selected ? colors.accent : colors.inkTertiary;
    final duration = AppMotion.resolve(context, AppMotion.fast);
    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(destination.icon, size: 19, color: color),
                const SizedBox(height: 3),
                AnimatedDefaultTextStyle(
                  duration: duration,
                  style: context.text.micro.copyWith(
                    fontSize: 10,
                    color: color,
                    fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                    letterSpacing: 0.2,
                  ),
                  child: Text(destination.label),
                ),
              ],
            ),
            if (selected)
              Positioned(
                bottom: 5,
                child: Container(
                  width: 3,
                  height: 3,
                  decoration: BoxDecoration(
                    color: colors.accent,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
