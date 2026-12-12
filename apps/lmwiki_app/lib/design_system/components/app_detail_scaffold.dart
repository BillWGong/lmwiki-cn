/// 二级页面外壳：自定义顶栏 + 内容区，隐藏一级导航。
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'app_top_bar.dart';

class AppDetailScaffold extends StatelessWidget {
  const AppDetailScaffold({
    super.key,
    required this.title,
    required this.child,
    this.actions = const <Widget>[],
    this.onBack,
    this.close = false,
    this.fallbackLocation = '/home',
    this.bottomBar,
  });

  final String title;
  final Widget child;
  final List<Widget> actions;
  final VoidCallback? onBack;
  final bool close;
  final String fallbackLocation;

  /// 固定在底部的操作区（如论坛的官方网页回复入口）。
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            AppTopBar(
              title: title,
              close: close,
              actions: actions,
              onBack:
                  onBack ??
                  () => context.canPop()
                      ? context.pop()
                      : context.go(fallbackLocation),
            ),
            Expanded(child: child),
          ],
        ),
      ),
      bottomNavigationBar: bottomBar,
    );
  }
}
