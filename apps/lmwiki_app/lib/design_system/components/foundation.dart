/// 基础排版组件：分隔线、元信息行、区块标题。
library;

import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../app_spacing.dart';
import '../app_typography.dart';

/// 1px 分隔线。默认用线分隔，不用阴影（`DESIGN_SYSTEM.md` 2.7）。
class Hairline extends StatelessWidget {
  const Hairline({super.key, this.indent = 0});

  final double indent;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      margin: EdgeInsets.only(left: indent),
      color: context.colors.line,
    );
  }
}

/// 元信息行：`发现 · 应用`，用间隔点连接，不换行时自动省略。
class MetaLine extends StatelessWidget {
  const MetaLine({super.key, required this.parts, this.style});

  final List<String> parts;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final text = style ?? context.text.caption;
    final visible = parts
        .where((String part) => part.trim().isNotEmpty)
        .toList();
    return Text(
      visible.join(' · '),
      style: text.copyWith(color: context.colors.inkSecondary),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// 页面主标题：不使用副标题填充空白。
class AppPageTitle extends StatelessWidget {
  const AppPageTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.page,
        AppSpacing.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(
            child: Text(
              title,
              style: context.text.title.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// 区块标题：标题 + 右侧「更多 ›」。
///
/// C+ 不靠分隔线划分每个区块，主要用字号、字重与留白。
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.trailingLabel,
    this.onTrailingTap,
    this.trailingSemanticLabel,
    this.trailingChevron = true,
  });

  final String title;
  final String? trailingLabel;
  final VoidCallback? onTrailingTap;
  final String? trailingSemanticLabel;

  /// 展开/收起类操作不显示「›」，避免看起来像跳转。
  final bool trailingChevron;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                title,
                style: context.text.micro.copyWith(
                  color: context.colors.inkSecondary,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.8,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (trailingLabel != null)
              Semantics(
                button: onTrailingTap != null,
                label: trailingSemanticLabel ?? trailingLabel,
                child: InkWell(
                  onTap: onTrailingTap,
                  borderRadius: AppRadius.borderS,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                      vertical: AppSpacing.xxs,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          trailingLabel!,
                          style: context.text.micro.copyWith(
                            color: context.colors.accent,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (trailingChevron)
                          Icon(
                            Icons.chevron_right,
                            size: 14,
                            color: context.colors.accent,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
      ],
    );
  }
}
