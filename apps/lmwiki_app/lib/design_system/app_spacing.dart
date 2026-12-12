/// 间距 Token（`docs/DESIGN_SYSTEM.md` 2.5）。
///
/// 一律使用 4 的倍数，禁止在 widget 里写裸数字。
library;

import 'package:flutter/widgets.dart';

abstract final class AppSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double huge = 40;
  static const double giant = 56;

  /// 页面左右边距。
  static const double page = 20;

  /// 区块垂直间距。
  static const double section = 32;

  /// 列表行内边距：16 垂直 / 20 水平。
  static const EdgeInsets listRow = EdgeInsets.symmetric(
    vertical: lg,
    horizontal: page,
  );

  /// 卡片内边距。
  static const double card = lg;

  /// 正文段落间距（= 1em）。
  static const double paragraph = 17;

  /// 正文最大宽度（平板居中）。
  static const double readingWidth = 680;

  /// 底部导航高度。
  static const double bottomNav = 56;

  /// 列表行最小高度。
  static const double listRowMin = 72;
  static const double listRowTwoLine = 88;

  /// 离线横幅高度。
  static const double offlineBar = 32;

  /// 最小触摸目标。
  static const double touchTarget = 44;
}

/// 圆角 Token（`docs/DESIGN_SYSTEM.md` 2.6）。
abstract final class AppRadius {
  /// 标签、徽标。
  static const double s = 2;

  /// 输入框、按钮、图片。
  static const double m = 4;

  /// 底部弹层。
  static const double l = 8;

  /// 仅用于头像、圆形图标按钮。
  static const double full = 999;

  static const BorderRadius borderS = BorderRadius.all(Radius.circular(s));
  static const BorderRadius borderM = BorderRadius.all(Radius.circular(m));
  static const BorderRadius borderL = BorderRadius.all(Radius.circular(l));
}
