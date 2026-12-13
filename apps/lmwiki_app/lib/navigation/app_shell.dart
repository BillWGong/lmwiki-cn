/// 应用外壳：五个 Tab + 离线提示 + 底部导航。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../bootstrap/app_providers.dart';
import '../design_system/components/app_detail_scaffold.dart';
import '../design_system/components/bottom_nav.dart';
import '../design_system/components/states.dart';
import 'routes.dart';

class AppShell extends ConsumerWidget {
  const AppShell({
    super.key,
    required this.shell,
    required this.location,
  });

  final StatefulNavigationShell shell;

  /// 当前完整路径，用于判断是否在一级页面根层级。
  final String location;

  static const Set<String> rootPaths = <String>{
    AppRoutes.home,
    AppRoutes.explore,
    AppRoutes.activity,
    AppRoutes.bookmarks,
    AppRoutes.me,
  };

  static const List<AppNavDestination> destinations = <AppNavDestination>[
    AppNavDestination(label: '首页', icon: Icons.home_outlined),
    AppNavDestination(label: '探索', icon: Icons.explore_outlined),
    AppNavDestination(label: '社区', icon: Icons.forum_outlined),
    AppNavDestination(label: '收藏', icon: Icons.bookmark_border),
    AppNavDestination(label: '我的', icon: Icons.person_outline),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offline = ref.watch(networkStatusProvider);
    final atRoot = rootPaths.contains(location);
    return PopScope(
      canPop: !atRoot,
      onPopInvokedWithResult: (bool didPop, Object? result) async {
        if (didPop || !atRoot) return;
        final exit = await showDialog<bool>(
          context: context,
          builder: (BuildContext dialogContext) => AlertDialog(
            title: const Text('退出应用？'),
            content: const Text('当前页面的滚动位置与内容会保留，下次打开可继续阅读。'),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('退出'),
              ),
            ],
          ),
        );
        if (exit != true) return;
        // 结束 Activity，不强杀进程、不清理数据或会话。
        await SystemNavigator.pop();
      },
      child: Scaffold(
        body: Column(
          children: <Widget>[
            if (offline) const OfflineBanner(),
            Expanded(child: shell),
          ],
        ),
        bottomNavigationBar: AppBottomNav(
          destinations: destinations,
          currentIndex: shell.currentIndex,
          onSelected: (int index) => shell.goBranch(
            index,
            initialLocation: index == shell.currentIndex,
          ),
        ),
      ),
    );
  }
}

/// 无效路由 / 非法深链接。
class NotFoundPage extends StatelessWidget {
  const NotFoundPage({super.key, this.location});

  final String? location;

  @override
  Widget build(BuildContext context) {
    return AppDetailScaffold(
      title: '页面不存在',
      fallbackLocation: AppRoutes.home,
      child: EmptyState(
        icon: Icons.link_off,
        title: '没有找到这个页面',
        hint: '链接可能已经失效，或指向了站外地址。',
        actionLabel: '回到首页',
        onAction: () => context.go(AppRoutes.home),
      ),
    );
  }
}
