/// Karma 等级的统一展示。
///
/// 原站的等级图像由 `userkarma.php` 动态生成，项目规则禁止请求该地址；
/// 因此这里使用中性等级图标 + 官方原文对应的中文名称，不伪造分格或百分比。
library;

import 'package:flutter/material.dart';

import '../../../design_system/app_colors.dart';
import '../../../design_system/app_typography.dart';

class KarmaBadge extends StatelessWidget {
  const KarmaBadge({
    super.key,
    required this.level,
    this.compact = false,
    this.showTitle = true,
  });

  /// 官方原文：none / low / medium / high / very high / guru。
  final String level;
  final bool compact;

  /// 独立使用时显示「Karma · 等级」；已在「Karma 等级」行内时关闭，避免重复。
  final bool showTitle;

  static String labelOf(String raw) {
    final value = raw.trim().toLowerCase();
    return switch (value) {
      'none' => '无',
      'low' => '低',
      'medium' => '中',
      'high' => '高',
      'very high' => '很高',
      // 原站对最高等级只显示 guru，没有中文名，这里保留原词。
      'guru' => 'guru',
      _ => raw.trim(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final label = labelOf(level);
    return Semantics(
      label: 'Karma 等级：$label',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.workspace_premium_outlined,
            size: compact ? 13 : 15,
            color: context.colors.accent,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              showTitle ? 'Karma · $label' : label,
              style: (compact ? context.text.micro : context.text.caption)
                  .copyWith(color: context.colors.inkSecondary),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
