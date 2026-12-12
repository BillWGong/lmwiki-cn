/// GoRouter 装配：五个 Tab 各自独立导航栈，词条页为顶层路由。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/activity/activity_page.dart';
import '../features/article/article_page.dart';
import '../features/bookmarks/bookmarks_page.dart';
import '../features/explore/explore_page.dart';
import '../features/home/home_page.dart';
import '../features/settings/about_page.dart';
import '../features/settings/diagnostics_page.dart';
import '../features/settings/settings_page.dart';
import '../features/settings/storage_page.dart';
import 'app_shell.dart';
import 'routes.dart';
import 'transitions.dart';

final routerProvider = Provider<GoRouter>((Ref ref) {
  final router = buildAppRouter();
  ref.onDispose(router.dispose);
  return router;
});

GoRouter buildAppRouter({String initialLocation = AppRoutes.home}) {
  final sanitized =
      sanitizeDeepLink(initialLocation)?.location ?? AppRoutes.home;
  return GoRouter(
    initialLocation: sanitized,
    debugLogDiagnostics: false,
    redirect: (BuildContext context, GoRouterState state) {
      final uri = state.uri;
      // 外部传入的绝对地址必须通过白名单校验。
      if (uri.hasScheme) {
        return sanitizeDeepLink(uri.toString())?.location ?? '/__invalid__';
      }
      if (uri.path == '/') return AppRoutes.home;
      if (uri.path == '/search') {
        final query = uri.queryParameters['q'];
        return query == null
            ? AppRoutes.explore
            : '${AppRoutes.explore}?q=${Uri.encodeQueryComponent(query)}';
      }
      return null;
    },
    routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
        builder: (
          BuildContext context,
          GoRouterState state,
          StatefulNavigationShell navigationShell,
        ) => AppShell(shell: navigationShell),
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.home,
                builder: (BuildContext context, GoRouterState state) =>
                    const HomePage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.explore,
                builder: (BuildContext context, GoRouterState state) =>
                    ExplorePage(initialQuery: state.uri.queryParameters['q']),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.activity,
                builder: (BuildContext context, GoRouterState state) =>
                    ActivityPage(
                      initialTab: ActivityPage.tabForCategory(
                        state.uri.queryParameters['category'],
                      ),
                    ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.bookmarks,
                builder: (BuildContext context, GoRouterState state) =>
                    BookmarksPage(
                      initialTab: BookmarksPage.tabForName(
                        state.uri.queryParameters['tab'],
                      ),
                    ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.settings,
                builder: (BuildContext context, GoRouterState state) =>
                    const SettingsPage(),
                routes: <RouteBase>[
                  GoRoute(
                    path: 'about',
                    builder: (BuildContext context, GoRouterState state) =>
                        const AboutPage(),
                  ),
                  GoRoute(
                    path: 'storage',
                    builder: (BuildContext context, GoRouterState state) =>
                        const StoragePage(),
                  ),
                  GoRoute(
                    path: 'diagnostics',
                    builder: (BuildContext context, GoRouterState state) =>
                        const DiagnosticsPage(),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.articlePattern,
        pageBuilder: (BuildContext context, GoRouterState state) {
          final slug = state.pathParameters['slug'] ?? '';
          return AppTransitions.article(
            key: state.pageKey,
            child: ArticlePage(slug: '/$slug'),
          );
        },
      ),
    ],
    errorBuilder: (BuildContext context, GoRouterState state) =>
        NotFoundPage(location: state.uri.toString()),
  );
}
