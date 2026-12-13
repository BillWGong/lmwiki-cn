/// 动效 Token（`docs/DESIGN_SYSTEM.md` 2.9、`docs/MOTION_SYSTEM.md`）。
///
/// 统一三档：
/// - [fast] 100–150ms：按钮、图标、选中态反馈；
/// - [normal] 180–250ms：展开、切换、状态过渡；
/// - [page] 250–320ms：页面与全屏过渡。
///
/// 一律经 [resolve] 取实际时长：系统「减少动态效果」或性能配置关闭对应开关时
/// 返回零时长，动画直接完成，不做视觉表演。
library;

import 'package:flutter/widgets.dart';

import '../../core/motion_profile.dart';

/// 将全局动效配置注入子树；由 `LmWikiApp` 统一提供。
class AppMotionScope extends InheritedWidget {
  const AppMotionScope({
    super.key,
    required this.config,
    required super.child,
  });

  final MotionConfig config;

  @override
  bool updateShouldNotify(AppMotionScope oldWidget) =>
      oldWidget.config != config;
}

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

  /// 当前动效配置；没有 Scope 时按均衡档处理。
  static MotionConfig configOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<AppMotionScope>()
          ?.config ??
      MotionConfig.balanced;

  static bool pageTransitionsEnabled(BuildContext context) =>
      configOf(context).pageTransitions;

  static bool sharedElementsEnabled(BuildContext context) =>
      pageTransitionsEnabled(context) &&
      configOf(context).sharedElements;

  static bool microInteractionsEnabled(BuildContext context) =>
      configOf(context).microInteractions;

  /// 骨架等持续动画是否运行。
  static bool continuousAnimationsEnabled(BuildContext context) =>
      !reduceMotion(context) && microInteractionsEnabled(context);

  /// 遵循系统「减少动态效果」与性能配置：关闭时直接返回零时长。
  static Duration resolve(BuildContext context, Duration base) {
    if (reduceMotion(context)) return Duration.zero;
    final config = configOf(context);
    if (base == page || base == pageSwitch || base == drawer) {
      return config.pageTransitions ? base : Duration.zero;
    }
    if (base == normal) {
      return config.pageTransitions ? base : Duration.zero;
    }
    return config.microInteractions ? base : Duration.zero;
  }

  static bool reduceMotion(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return true;
    final config = configOf(context);
    return !config.pageTransitions && !config.microInteractions;
  }
}
