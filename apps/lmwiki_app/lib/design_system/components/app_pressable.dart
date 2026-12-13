/// 项目内的统一按压表面。
///
/// Direction C+ 的 InkWell 使用 `NoSplash`，点击没有可见反馈；这里提供
/// 轻微下沉/缩放与语义，替代各页面自行拼 InkWell。Material 仍负责命中测试、
/// 焦点与无障碍行为，但不出现水波纹。
library;

import 'package:flutter/material.dart';

class AppPressable extends StatefulWidget {
  const AppPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.semanticLabel,
    this.borderRadius,
    this.pressScale = 0.988,
    this.pressSink = 1,
    this.excludeSemantics = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? semanticLabel;
  final BorderRadius? borderRadius;
  final double pressScale;
  final double pressSink;

  /// 子内容已有完整语义时设为 true，避免重复朗读。
  final bool excludeSemantics;

  @override
  State<AppPressable> createState() => _AppPressableState();
}

class _AppPressableState extends State<AppPressable> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final interactive = widget.onTap != null || widget.onLongPress != null;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final duration = reduce ? Duration.zero : const Duration(milliseconds: 90);
    final pressed = _pressed && interactive;

    Widget content = AnimatedContainer(
      duration: duration,
      curve: Curves.easeOutCubic,
      transformAlignment: Alignment.center,
      transform: Matrix4.identity()
        ..translateByDouble(0, pressed ? widget.pressSink : 0, 0, 1)
        ..scaleByDouble(
          pressed ? widget.pressScale : 1,
          pressed ? widget.pressScale : 1,
          1,
          1,
        ),
      child: widget.child,
    );

    if (widget.borderRadius != null) {
      content = ClipRRect(borderRadius: widget.borderRadius!, child: content);
    }

    return Semantics(
      button: interactive,
      enabled: interactive,
      label: widget.semanticLabel,
      excludeSemantics: widget.excludeSemantics,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: interactive
            ? (TapDownDetails _) => setState(() => _pressed = true)
            : null,
        onTapUp: interactive
            ? (TapUpDetails _) => setState(() => _pressed = false)
            : null,
        onTapCancel: interactive
            ? () => setState(() => _pressed = false)
            : null,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: content,
      ),
    );
  }
}
