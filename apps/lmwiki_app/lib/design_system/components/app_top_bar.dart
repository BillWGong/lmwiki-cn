/// 自定义顶栏：替代默认 Material AppBar 的视觉与间距。
library;

import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../app_spacing.dart';
import '../app_typography.dart';

class AppTopBar extends StatelessWidget {
  const AppTopBar({
    super.key,
    this.title,
    this.leading,
    this.actions = const <Widget>[],
    this.onBack,
    this.close = false,
    this.showBorder = false,
    this.emphasizeTitle = false,
  });

  final String? title;
  final Widget? leading;
  final List<Widget> actions;
  final VoidCallback? onBack;

  /// 关闭图标（官方容器、全屏媒体）。
  final bool close;

  /// 仅在需要与滚动内容区分时显示细线。
  final bool showBorder;

  /// 设置类页面使用更清晰的字号与字重。
  final bool emphasizeTitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final back =
        leading ??
        (onBack == null
            ? null
            : IconButton(
                tooltip: close ? '关闭' : '返回',
                onPressed: onBack,
                icon: Icon(close ? Icons.close : Icons.arrow_back, size: 20),
              ));
    return SafeArea(
      bottom: false,
      child: Container(
        height: AppSpacing.topBar,
        decoration: showBorder
            ? BoxDecoration(
                border: Border(bottom: BorderSide(color: colors.line)),
              )
            : null,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
        child: Row(
          children: <Widget>[
            if (back != null) back else const SizedBox(width: AppSpacing.xs),
            if (title != null)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: AppSpacing.xs),
                  child: Text(
                    title!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: emphasizeTitle
                        ? context.text.subheading.copyWith(
                            fontWeight: FontWeight.w600,
                          )
                        : context.text.bodySmall.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                  ),
                ),
              )
            else
              const Spacer(),
            ...actions,
            const SizedBox(width: AppSpacing.xxs),
          ],
        ),
      ),
    );
  }
}
