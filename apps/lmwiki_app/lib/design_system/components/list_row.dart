/// 内容优先的列表行：完整标题、次级元信息、可选前导与尾部。
///
/// 不以卡片包裹内容；标题不截断，长标题自然换行。
library;

import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../app_spacing.dart';
import '../app_typography.dart';

class AppListRow extends StatelessWidget {
  const AppListRow({
    super.key,
    required this.title,
    required this.onTap,
    this.meta,
    this.leading,
    this.trailing,
    this.titleStyle,
    this.semanticLabel,
    this.padding = const EdgeInsets.symmetric(
      horizontal: AppSpacing.page,
      vertical: AppSpacing.md,
    ),
    this.showDivider = false,
  });

  final String title;
  final VoidCallback onTap;
  final String? meta;
  final Widget? leading;
  final Widget? trailing;
  final TextStyle? titleStyle;
  final String? semanticLabel;
  final EdgeInsets padding;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel ?? title,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSpacing.listRowMin,
              ),
              child: Padding(
                padding: padding,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (leading != null) ...<Widget>[
                      leading!,
                      const SizedBox(width: AppSpacing.md),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            title,
                            style:
                                titleStyle ??
                                context.text.bodySmall.copyWith(
                                  fontWeight: FontWeight.w500,
                                  color: context.colors.ink,
                                ),
                          ),
                          if (meta != null &&
                              meta!.trim().isNotEmpty) ...<Widget>[
                            const SizedBox(height: AppSpacing.xxs),
                            Text(
                              meta!,
                              style: context.text.micro.copyWith(
                                color: context.colors.inkTertiary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (trailing != null) ...<Widget>[
                      const SizedBox(width: AppSpacing.sm),
                      trailing!,
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (showDivider)
            Divider(
              height: 1,
              indent: AppSpacing.page,
              endIndent: AppSpacing.page,
              color: context.colors.line,
            ),
        ],
      ),
    );
  }
}
