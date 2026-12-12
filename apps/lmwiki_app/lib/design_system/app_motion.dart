/// 动效 Token（`docs/DESIGN_SYSTEM.md` 2.9）。
///
/// 统一三档：
/// - [fast] 100–150ms：按钮、图标、选中态反馈；
/// - [normal] 180–250ms：展开、切换、状态过渡；
/// - [page] 250–320ms：页面与全屏过渡。
///
/// 一律经 [resolve] 取实际时长：系统开启「减少动态效果」时返回零时长，
/// 动画直接完成，不做视觉表演。
library;

import 'package:flutter/widgets.dart';

abstract final class AppMotion {
  /// 快速反馈（按钮、收藏、选中态）。
  static const Duration fast = Duration(milliseconds: 130);

  /// 普通组件过渡（展开、筛选、状态切换）。
  static const Duration normal = Duration(milliseconds: 220);

  /// 页面与全屏过渡。
  static const Duration page = Duration(milliseconds: 290);

  /// 抽屉 / 底部面板。
  static const Duration drawer = Duration(milliseconds: 240);

  /// 骨架屏呼吸周期。
  static const Duration skeleton = Duration(milliseconds: 1200);

  /// 兼容既有命名。
  static const Duration pageSwitch = page;
  static const Duration expand = normal;
  static const Duration status = fast;

  static const Curve pageCurve = Curves.easeOutCubic;
  static const Curve expandCurve = Curves.easeInOut;
  static const Curve statusCurve = Curves.easeOut;
  static const Curve exit = Curves.easeInCubic;

  /// 遵循系统「减少动态效果」：直接返回零时长。
  static Duration resolve(BuildContext context, Duration base) {
    if (reduceMotion(context)) return Duration.zero;
    return base;
  }

  static bool reduceMotion(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}
