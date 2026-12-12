/// 徽标：状态徽标与标签徽标（`DESIGN_SYSTEM.md` 3）。
///
/// 只用 `radiusS` + 1px 边框 + 透明底，不做满屏彩色胶囊。
library;

import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../app_spacing.dart';
import '../app_typography.dart';
import '../status_visual.dart';

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.visual});

  final StatusVisual visual;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '状态：${visual.label}',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: visual.color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(
            visual.label,
            style: context.text.micro.copyWith(
              color: visual.color,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class TagBadge extends StatelessWidget {
  const TagBadge({super.key, required this.label, this.color, this.onTap});

  final String label;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textColor = color ?? context.colors.inkSecondary;
    final content = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        borderRadius: AppRadius.borderS,
        border: Border.all(color: context.colors.line),
      ),
      child: Text(label, style: context.text.micro.copyWith(color: textColor)),
    );
    if (onTap == null) return content;
    return Semantics(
      button: true,
      label: '标签 $label',
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.borderS,
        child: content,
      ),
    );
  }
}

/// 徽标行：最多 3 个（状态、类型、维护标记）。
class BadgeRow extends StatelessWidget {
  const BadgeRow({super.key, required this.badges});

  final List<StatusVisual> badges;

  @override
  Widget build(BuildContext context) {
    if (badges.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.xs,
      children: <Widget>[
        for (final badge in badges) StatusBadge(visual: badge),
      ],
    );
  }
}
