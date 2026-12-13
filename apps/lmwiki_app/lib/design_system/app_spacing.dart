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
  static const double page = 18;

  /// 区块垂直间距。
  static const double section = 20;

  /// 紧凑列表行的上下内边距（C+ 原生密度）。
  static const double row = 10;

  /// 自定义顶栏高度（不含状态栏安全区）。
  static const double topBar = 48;

  /// 浮动底部导航的胶囊高度。
  static const double navPill = 58;

  /// 底部一级页面给悬浮导航预留的滚动空间。
  ///
  /// 导航作为 Scaffold.bottomNavigationBar 已占据布局空间，这里只留少量呼吸位。
  static const double bottomContent = 24;

  /// 列表行内边距：16 垂直 / 20 水平。
  static const EdgeInsets listRow = EdgeInsets.symmetric(
    vertical: lg,
    horizontal: page,
  );

  /// 卡片内边距。
  static const double card = lg;

  /// 正文段落间距（= 1em）。
  static const double paragraph = 16;

  /// 正文最大宽度（平板居中）。
  static const double readingWidth = 680;

  /// 底部导航高度（兼容旧引用）。
  static const double bottomNav = navPill;

  /// 列表行最小高度。
  static const double listRowMin = 52;
  static const double listRowTwoLine = 72;

  /// 离线横幅高度。
  static const double offlineBar = 32;

  /// 最小触摸目标。
  static const double touchTarget = 48;
}

/// 圆角 Token（`docs/DESIGN_SYSTEM.md` 2.6）。
abstract final class AppRadius {
  /// 标签、徽标。
  static const double s = 2;

  /// 输入框、按钮、图片。
  static const double m = 6;

  /// 搜索框与输入框统一圆角。
  static const double input = 10;

  /// 底部弹层。
  static const double l = 12;

  /// 浮动导航胶囊。
  static const double nav = 16;

  /// 仅用于头像、圆形图标按钮。
  static const double full = 999;

  static const BorderRadius borderS = BorderRadius.all(Radius.circular(s));
  static const BorderRadius borderM = BorderRadius.all(Radius.circular(m));
  static const BorderRadius borderInput = BorderRadius.all(
    Radius.circular(input),
  );
  static const BorderRadius borderL = BorderRadius.all(Radius.circular(l));
  static const BorderRadius borderNav = BorderRadius.all(Radius.circular(nav));
  static const BorderRadius borderFull = BorderRadius.all(
    Radius.circular(full),
  );
}
