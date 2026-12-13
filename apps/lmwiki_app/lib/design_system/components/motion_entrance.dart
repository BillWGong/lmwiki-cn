/// 内容首次出现时的轻量淡入与位移（性能模式可关闭）。
library;

import 'package:flutter/widgets.dart';

import '../app_motion.dart';

class MotionEntrance extends StatelessWidget {
  const MotionEntrance({super.key, required this.child, this.offset = 8});

  final Widget child;

  /// 初始向下偏移的逻辑像素；0 表示只淡入。
  final double offset;

  @override
  Widget build(BuildContext context) {
    final config = AppMotion.configOf(context);
    if (!config.listFade || AppMotion.reduceMotion(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: AppMotion.resolve(context, AppMotion.normal),
      curve: config.springAnimations ? Curves.easeOutBack : AppMotion.expandCurve,
      builder: (BuildContext context, double value, Widget? child) {
        return Opacity(
          opacity: value.clamp(0, 1),
          child: Transform.translate(
            offset: Offset(0, offset * (1 - value)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}
