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

  testWidgets('普通站内路径仍按词条打开', (WidgetTester tester) async {
    await pump(tester, '/notice:56');
    expect(find.text('ARTICLE notice:56'), findsOneWidget);
  });
}
