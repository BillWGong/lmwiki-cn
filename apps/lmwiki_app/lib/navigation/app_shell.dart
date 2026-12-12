/// 应用外壳：五个 Tab + 离线提示 + 底部导航。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../bootstrap/app_providers.dart';
import '../design_system/components/bottom_nav.dart';
import '../design_system/components/states.dart';
import 'routes.dart';

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const List<AppNavDestination> destinations = <AppNavDestination>[
    AppNavDestination(
      label: '首页',
      icon: Icons.home_outlined,
      activeIcon: Icons.home,
    ),
    AppNavDestination(
      label: '探索',
      icon: Icons.explore_outlined,
      activeIcon: Icons.explore,
    ),
    AppNavDestination(
      label: '动态',
      icon: Icons.dynamic_feed_outlined,
      activeIcon: Icons.dynamic_feed,
    ),
    AppNavDestination(
      label: '收藏',
      icon: Icons.star_border,
      activeIcon: Icons.star,
    ),
    AppNavDestination(
      label: '我的',
      icon: Icons.person_outline,
      activeIcon: Icons.person,
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offline = ref.watch(networkStatusProvider);
    return Scaffold(
      body: Column(
        children: <Widget>[
          if (offline)
            OfflineBanner(
              onTap: () => shell.goBranch(4, initialLocation: true),
            ),
          Expanded(child: shell),
        ],
      ),
      bottomNavigationBar: AppBottomNav(
        destinations: destinations,
        currentIndex: shell.currentIndex,
        onSelected: (int index) =>
            shell.goBranch(index, initialLocation: index == shell.currentIndex),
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
    return Scaffold(
      appBar: AppBar(title: const Text('页面不存在')),
      body: EmptyState(
        icon: Icons.link_off,
        title: '没有找到这个页面',
        hint: '链接可能已经失效，或指向了站外地址。',
        actionLabel: '回到首页',
        onAction: () => context.go(AppRoutes.home),
      ),
    );
  }
}
