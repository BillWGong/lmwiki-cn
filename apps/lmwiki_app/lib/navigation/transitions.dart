/// 页面级转场（`docs/DESIGN_SYSTEM.md` 2.9）。
///
/// 只统一「从列表进入内容」这类主路径：淡入 + 轻微右移。
/// 系统开启「减少动态效果」时只保留静态淡入，不做位移。
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../design_system/app_motion.dart';

abstract final class AppTransitions {
  /// 词条详情：从右侧进入，返回时轻微右移退出。
  static CustomTransitionPage<void> article({
    required LocalKey key,
    required Widget child,
  }) {
    return CustomTransitionPage<void>(
      key: key,
      transitionDuration: AppMotion.page,
      reverseTransitionDuration: AppMotion.normal,
      child: child,
      transitionsBuilder:
          (
            BuildContext context,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
            Widget child,
          ) {
            if (AppMotion.reduceMotion(context)) {
              return FadeTransition(
                opacity: const AlwaysStoppedAnimation<double>(1),
                child: child,
              );
            }
            final curved = CurvedAnimation(
              parent: animation,
              curve: AppMotion.pageCurve,
              reverseCurve: AppMotion.exit,
            );
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0.045, 0),
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
            );
          },
    );
  }
}
