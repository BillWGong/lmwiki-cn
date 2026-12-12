/// 动效 Token（`docs/DESIGN_SYSTEM.md` 2.9）。
library;

import 'package:flutter/widgets.dart';

abstract final class AppMotion {
  static const Duration pageSwitch = Duration(milliseconds: 220);
  static const Duration expand = Duration(milliseconds: 180);
  static const Duration status = Duration(milliseconds: 150);
  static const Duration skeleton = Duration(milliseconds: 1200);
  static const Duration drawer = Duration(milliseconds: 240);

  static const Curve pageCurve = Curves.easeOutCubic;
  static const Curve expandCurve = Curves.easeInOut;
  static const Curve statusCurve = Curves.easeOut;

  /// 遵循系统「减少动态效果」：时长减半，且调用方只做透明度过渡。
  static Duration resolve(BuildContext context, Duration base) {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (!reduce) return base;
    return Duration(milliseconds: base.inMilliseconds ~/ 2);
  }

  static bool reduceMotion(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}
