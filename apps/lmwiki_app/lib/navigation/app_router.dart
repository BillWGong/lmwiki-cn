/// GoRouter 装配：五个 Tab 各自独立导航栈，词条页为顶层路由。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/activity/activity_page.dart';
import '../features/article/article_page.dart';
import '../features/bookmarks/bookmarks_page.dart';
import '../features/community/forum_pages.dart';
import '../features/community/notice_page.dart';
import '../features/community/official_web_entry.dart';
import '../features/community/official_web_page.dart';
import '../features/editor/local_editor_page.dart';
import '../features/community/user_profile_page.dart';
import '../features/explore/explore_page.dart';
import '../features/home/home_page.dart';
import '../features/me/me_page.dart';
import '../features/settings/about_page.dart';
import '../features/update/update_page.dart';
import '../features/settings/diagnostics_page.dart';
import '../features/settings/legal_page.dart';
import '../features/settings/network_diagnostics_page.dart';
import '../features/settings/performance_page.dart';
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
        ) => AppShell(shell: navigationShell, location: state.uri.path),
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
                    ExplorePage(
                      initialQuery: state.uri.queryParameters['q'],
                      initialFocus: state.uri.queryParameters['focus'] == '1',
                    ),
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
                path: AppRoutes.me,
                builder: (BuildContext context, GoRouterState state) =>
                    const MePage(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.settings,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            AppTransitions.article(
              key: state.pageKey,
              child: const SettingsPage(),
            ),
        routes: <RouteBase>[
          GoRoute(
            path: 'about',
            pageBuilder: (BuildContext context, GoRouterState state) =>
                AppTransitions.article(
                  key: state.pageKey,
                  child: const AboutPage(),
                ),
          ),
          GoRoute(
            path: 'about-info',
            pageBuilder: (BuildContext context, GoRouterState state) =>
                AppTransitions.article(
                  key: state.pageKey,
                  child: const AboutInfoPage(),
                ),
          ),
          GoRoute(
            path: 'update',
            pageBuilder: (BuildContext context, GoRouterState state) =>
                AppTransitions.article(
                  key: state.pageKey,
                  child: const UpdatePage(),
                ),
          ),
          GoRoute(
            path: 'storage',
            pageBuilder: (BuildContext context, GoRouterState state) =>
                AppTransitions.article(
                  key: state.pageKey,
                  child: const StoragePage(),
                ),
          ),
          GoRoute(
            path: 'diagnostics',
            pageBuilder: (BuildContext context, GoRouterState state) =>
                AppTransitions.article(
                  key: state.pageKey,
                  child: const DiagnosticsPage(),
                ),
          ),
          GoRoute(
            path: 'network-diagnostics',
            pageBuilder: (BuildContext context, GoRouterState state) =>
                AppTransitions.article(
                  key: state.pageKey,
                  child: const NetworkDiagnosticsPage(),
                ),
          ),
          GoRoute(
            path: 'performance',
            pageBuilder: (BuildContext context, GoRouterState state) =>
                AppTransitions.article(
                  key: state.pageKey,
                  child: const PerformancePage(),
                ),
          ),
          GoRoute(
            path: 'appearance',
            pageBuilder: (BuildContext context, GoRouterState state) =>
                AppTransitions.article(
                  key: state.pageKey,
                  child: const AppearancePage(),
                ),
          ),
          GoRoute(
            path: 'reading',
            pageBuilder: (BuildContext context, GoRouterState state) =>
                AppTransitions.article(
                  key: state.pageKey,
                  child: const ReadingPage(),
                ),
          ),
          GoRoute(
            path: 'web',
            pageBuilder: (BuildContext context, GoRouterState state) =>
                AppTransitions.article(
                  key: state.pageKey,
                  child: const WebBrowsingPage(),
                ),
          ),
          GoRoute(
            path: 'network',
            pageBuilder: (BuildContext context, GoRouterState state) =>
                AppTransitions.article(
                  key: state.pageKey,
                  child: const NetworkSyncPage(),
                ),
          ),
          GoRoute(
            path: 'notifications',
            pageBuilder: (BuildContext context, GoRouterState state) =>
                AppTransitions.article(
                  key: state.pageKey,
                  child: const NotificationsPage(),
                ),
          ),
          GoRoute(
            path: 'community',
            pageBuilder: (BuildContext context, GoRouterState state) =>
                AppTransitions.article(
                  key: state.pageKey,
                  child: const CommunityHelpPage(),
                ),
          ),
          GoRoute(
            path: 'experimental',
            pageBuilder: (BuildContext context, GoRouterState state) =>
                AppTransitions.article(
                  key: state.pageKey,
                  child: const ExperimentalPage(),
                ),
          ),
          GoRoute(
            path: 'advanced',
            pageBuilder: (BuildContext context, GoRouterState state) =>
                AppTransitions.article(
                  key: state.pageKey,
                  child: const AdvancedPage(),
                ),
          ),
          GoRoute(
            path: 'privacy',
            pageBuilder: (BuildContext context, GoRouterState state) =>
                AppTransitions.article(
                  key: state.pageKey,
                  child: const PrivacyPage(),
                ),
          ),
          GoRoute(
            path: 'legal/:doc',
            pageBuilder: (BuildContext context, GoRouterState state) {
              final document = LegalDocument.fromId(
                state.pathParameters['doc'],
              );
              return AppTransitions.article(
                key: state.pageKey,
                child: document == null
                    ? NotFoundPage(location: state.uri.toString())
                    : LegalDocumentPage(document: document),
              );
            },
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
      GoRoute(
        path: AppRoutes.forum,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            AppTransitions.article(
              key: state.pageKey,
              child: const ForumHomePage(),
            ),
        routes: <RouteBase>[
          GoRoute(
            path: 'c/:id',
            pageBuilder: (BuildContext context, GoRouterState state) {
              final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
              final page =
                  int.tryParse(state.uri.queryParameters['page'] ?? '') ?? 1;
              return AppTransitions.article(
                key: state.pageKey,
                child: ForumCategoryPageView(
                  categoryId: id,
                  page: page < 1 ? 1 : page,
                ),
              );
            },
          ),
          GoRoute(
            path: 't/:id',
            pageBuilder: (BuildContext context, GoRouterState state) {
              final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
              final post = int.tryParse(
                state.uri.queryParameters['post'] ?? '',
              );
              return AppTransitions.article(
                key: state.pageKey,
                child: ForumThreadPageView(threadId: id, anchorPostId: post),
              );
            },
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.noticePattern,
        pageBuilder: (BuildContext context, GoRouterState state) {
          final id = state.pathParameters['id'] ?? '';
          if (!RegExp(r'^\d{1,12}$').hasMatch(id)) {
            return AppTransitions.article(
              key: state.pageKey,
              child: NotFoundPage(location: state.uri.toString()),
            );
          }
          return AppTransitions.article(
            key: state.pageKey,
            child: NoticePage(slug: '/notice:$id'),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.official,
        pageBuilder: (BuildContext context, GoRouterState state) {
          final rawUrl = state.uri.queryParameters['url'];
          final uri = rawUrl == null ? null : Uri.tryParse(rawUrl);
          final title = state.uri.queryParameters['title'] ?? '官方页面';
          if (uri == null || !isOfficialWebUri(uri)) {
            return AppTransitions.article(
              key: state.pageKey,
              child: NotFoundPage(location: state.uri.toString()),
            );
          }
          return AppTransitions.article(
            key: state.pageKey,
            child: OfficialWebPage(url: uri, title: title),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.editor,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            AppTransitions.article(
              key: state.pageKey,
              child: LocalEditorPage(
                slug: state.uri.queryParameters['slug'] ?? 'draft',
                title: state.uri.queryParameters['title'] ?? '',
              ),
            ),
      ),
      GoRoute(
        path: AppRoutes.userPattern,
        pageBuilder: (BuildContext context, GoRouterState state) {
          final name = state.pathParameters['name'] ?? '';
          return AppTransitions.article(
            key: state.pageKey,
            child: UserProfilePage(
              name: name,
              profileUrl: state.uri.queryParameters['url'],
              avatarUrl: state.uri.queryParameters['avatar'],
            ),
          );
        },
      ),
    ],
    errorBuilder: (BuildContext context, GoRouterState state) =>
        NotFoundPage(location: state.uri.toString()),
  );
}
