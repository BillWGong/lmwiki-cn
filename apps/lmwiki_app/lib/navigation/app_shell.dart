/// 应用外壳：五个 Tab + 离线提示 + 底部导航。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../bootstrap/app_providers.dart';
import '../core/app_settings.dart';
import '../design_system/app_colors.dart';
import '../design_system/app_spacing.dart';
import '../design_system/app_typography.dart';
import '../design_system/components/app_detail_scaffold.dart';
import '../design_system/components/bottom_nav.dart';
import '../design_system/components/states.dart';
import 'routes.dart';

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell, required this.location});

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
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final atRoot = rootPaths.contains(location);
    final wide =
        settings.landscapeEnabled && MediaQuery.sizeOf(context).width >= 640;
    Widget content = Column(
      children: <Widget>[
        if (offline) const OfflineBanner(),
        Expanded(child: shell),
      ],
    );
    if (wide) {
      content = Row(
        children: <Widget>[
          _NavRail(
            destinations: destinations,
            currentIndex: shell.currentIndex,
            onSelected: (int index) => shell.goBranch(
              index,
              initialLocation: index == shell.currentIndex,
            ),
          ),
          Expanded(child: content),
        ],
      );
    }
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
        body: content,
        bottomNavigationBar: wide
            ? null
            : AppBottomNav(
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

/// 横屏/宽屏侧栏：与底部导航使用同一组入口与选中态语义。
class _NavRail extends StatelessWidget {
  const _NavRail({
    required this.destinations,
    required this.currentIndex,
    required this.onSelected,
  });

  final List<AppNavDestination> destinations;
  final int currentIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SafeArea(
      key: const ValueKey<String>('nav-rail'),
      right: false,
      child: Container(
        width: 88,
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(right: BorderSide(color: colors.line)),
        ),
        child: Column(
          children: <Widget>[
            const SizedBox(height: AppSpacing.sm),
            for (var index = 0; index < destinations.length; index++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: index == currentIndex,
                  label: destinations[index].label,
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: () => onSelected(index),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(
                          destinations[index].icon,
                          size: 21,
                          color: index == currentIndex
                              ? colors.accent
                              : colors.inkSecondary,
                        ),
                        const SizedBox(height: 5),
                        Text(
                          destinations[index].label,
                          style: context.text.micro.copyWith(
                            color: index == currentIndex
                                ? colors.accent
                                : colors.inkSecondary,
                            fontWeight: index == currentIndex
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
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
