/// 站内链接分发：通告/正文中的论坛链接不能被当作词条打开（Phase 5.1）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_app/features/community/site_link.dart';

void main() {
  Future<void> pump(WidgetTester tester, String href) async {
    final router = GoRouter(
      initialLocation: '/',
      routes: <RouteBase>[
        GoRoute(
          path: '/',
          builder: (BuildContext context, GoRouterState state) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => openSitePath(context, href),
                child: const Text('OPEN'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/article/:slug',
          builder: (BuildContext context, GoRouterState state) =>
              Scaffold(body: Text('ARTICLE ${state.pathParameters['slug']}')),
        ),
        GoRoute(
          path: '/forum/t/:id',
          builder: (BuildContext context, GoRouterState state) =>
              Scaffold(body: Text('THREAD ${state.pathParameters['id']}')),
        ),
        GoRoute(
          path: '/forum/c/:id',
          builder: (BuildContext context, GoRouterState state) =>
              Scaffold(body: Text('CATEGORY ${state.pathParameters['id']}')),
        ),
        GoRoute(
          path: '/notice/:id',
          builder: (BuildContext context, GoRouterState state) =>
              Scaffold(body: Text('NOTICE ${state.pathParameters['id']}')),
        ),
        GoRoute(
          path: '/official',
          builder: (BuildContext context, GoRouterState state) =>
              const Scaffold(body: Text('OFFICIAL')),
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();
  }

  testWidgets('论坛主题链接进入主题而不是词条', (WidgetTester tester) async {
    await pump(tester, 'https://lostmedia.wikidot.com/forum/t-18342767/wikit');
    expect(find.text('THREAD 18342767'), findsOneWidget);
  });

  testWidgets('论坛板块链接进入板块', (WidgetTester tester) async {
    await pump(tester, '/forum/c-8005749');
    expect(find.text('CATEGORY 8005749'), findsOneWidget);
  });

  testWidgets('全站通告按通告页打开，而不是词条', (WidgetTester tester) async {
    await pump(tester, '/notice:56');
    expect(find.text('NOTICE 56'), findsOneWidget);
    expect(find.text('ARTICLE notice:56'), findsNothing);
  });

  testWidgets('未索引的站内页面交给官方网页，不误报词条不存在', (WidgetTester tester) async {
    await pump(tester, '/some-new-page');
    expect(find.text('OFFICIAL'), findsOneWidget);
  });

  group('链接分类', () {
    test('通告、特殊页面、用户主页与论坛分别识别', () {
      expect(SiteLink.parse('/notice:56').kind, SiteLinkKind.notice);
      expect(SiteLink.parse('/notice').kind, SiteLinkKind.official);
      expect(SiteLink.parse('/system:random').kind, SiteLinkKind.official);
      expect(SiteLink.parse('/guide:tags').kind, SiteLinkKind.official);
      expect(
        SiteLink.parse('https://www.wikidot.com/user:info/h-w').kind,
        SiteLinkKind.user,
      );
      expect(
        SiteLink.parse('/forum/t-123#post-456').kind,
        SiteLinkKind.thread,
      );
      expect(SiteLink.parse('/forum/t-123#post-456').postId, 456);
      expect(
        SiteLink.parse('https://evil.example/x').kind,
        SiteLinkKind.external,
      );
      expect(SiteLink.parse('javascript:alert(1)').kind,
          SiteLinkKind.unsupported);
      expect(SiteLink.parse('/phigros').kind, SiteLinkKind.article);
      // 归档记录不是正常词条：不进入文章路由，交给官方网页查看。
      expect(
        SiteLink.parse('/deleted-info:liyuace-zao-qi-shi-pin').kind,
        SiteLinkKind.official,
      );
      expect(
        SiteLink.parse('/deleted:liyuace-zao-qi-shi-pin').kind,
        SiteLinkKind.official,
      );
    });
  });
}
