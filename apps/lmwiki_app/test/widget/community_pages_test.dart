/// Phase 5 社区只读页面：论坛、用户资料与词条讨论入口。
///
/// 断言使用真实页面夹具（`research/fixtures/community/`）与模拟传输，
/// 不联网；同时验证「不显示本地发帖按钮」「用户主页不泄露真实姓名」。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_app/app/app.dart';
import 'package:lmwiki_app/bootstrap/app_bootstrap.dart';
import 'package:lmwiki_app/bootstrap/app_environment.dart';
import 'package:lmwiki_app/bootstrap/app_providers.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/features/article/article_page.dart';
import 'package:lmwiki_app/navigation/app_router.dart';
import 'package:lmwiki_app/navigation/routes.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../support/fake_media_loader.dart';
import '../support/memory_settings_store.dart';
import '../support/test_env.dart';
import '../support/ui.dart';

const String _fixtureDir = '../../research/fixtures/community';

class _FixtureTransport implements HttpTransport {
  final List<Uri> requests = <Uri>[];

  @override
  Future<HttpResponseData> send(
    HttpRequestSpec spec, {
    CancelToken? cancelToken,
  }) async {
    requests.add(spec.url);
    final path = spec.url.path;
    final String? file;
    if (path == '/forum/start') {
      file = 'forum_start.html';
    } else if (path.startsWith('/forum/c-')) {
      file = 'forum_category.html';
    } else if (path.startsWith('/forum/t-')) {
      file = 'forum_thread.html';
    } else if (path == '/system:members') {
      file = 'members.html';
    } else if (path.startsWith('/user:info/')) {
      file = 'user_info.html';
    } else {
      file = null;
    }
    if (file == null) {
      return HttpResponseData(
        statusCode: 404,
        headers: const <String, String>{},
        bodyBytes: const <int>[],
        finalUrl: spec.url,
      );
    }
    return HttpResponseData(
      statusCode: 200,
      headers: const <String, String>{
        'content-type': 'text/html; charset=utf-8',
      },
      bodyBytes: utf8.encode(File('$_fixtureDir/$file').readAsStringSync()),
      finalUrl: spec.url,
    );
  }

  @override
  void close() {}
}

AppEnvironment _environment(HttpTransport transport) => createTestEnvironment(
  index: <ArticleIndexEntry>[sampleEntry(slug: '/kang', title: 'KANG虚拟机')],
  documents: <ArticleDocument>[
    sampleDocument(
      slug: '/kang',
      title: 'KANG虚拟机',
      discussionUrl: 'https://lostmedia.wikidot.com/forum/t-18342767/wikit',
      discussionCount: 3,
    ),
  ],
  enableHomeModules: false,
  transportFactory: () => transport,
);

Future<ProviderContainer> _pump(
  WidgetTester tester,
  AppEnvironment environment,
) async {
  final container = ProviderContainer(
    overrides: <Override>[
      appEnvironmentProvider.overrideWithValue(environment),
      settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const LmWikiApp()),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(seconds: 2));
  return container;
}

Future<void> _settleRequests(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 2));
  await tester.pump(const Duration(seconds: 2));
  await tester.pump(const Duration(seconds: 2));
  await tester.pumpAndSettle();
}

/// 走真实路由进入论坛，避免设置页长列表的滚动位置影响测试。
Future<void> _openForum(
  WidgetTester tester,
  ProviderContainer container,
) async {
  container.read(routerProvider).push(AppRoutes.forum);
  await _settleRequests(tester);
}

void main() {
  setUp(() async => AppBootstrap.shutdown());
  tearDown(() async => AppBootstrap.shutdown());

  testWidgets('设置页提供社区与官方账号入口，不显示本地登录状态', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final transport = _FixtureTransport();
    await _pump(tester, _environment(transport));
    await tapNav(tester, '我的');

    await tester.dragUntilVisible(
      find.text('社区'),
      find.byType(ListView).last,
      const Offset(0, -200),
    );
    expect(find.text('社区'), findsOneWidget);
    expect(find.text('浏览论坛'), findsOneWidget);
    expect(find.text('站规'), findsOneWidget);
    expect(find.text('联系站务'), findsOneWidget);

    await tester.dragUntilVisible(
      find.text('账号'),
      find.byType(ListView).last,
      const Offset(0, -200),
    );
    expect(find.text('在 Wikidot 官方网页登录或管理账号'), findsOneWidget);
    expect(find.textContaining('浏览器中的登录状态不会同步到应用'), findsOneWidget);
    expect(find.textContaining('已登录'), findsNothing);
  });

  testWidgets('论坛板块、主题列表与主题正文可逐级阅读', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final transport = _FixtureTransport();
    final container = await _pump(tester, _environment(transport));
    await _openForum(tester, container);

    expect(find.text('论坛'), findsOneWidget);
    expect(find.text('代码及维基使用求助'), findsOneWidget);
    expect(find.text('失传媒体'), findsOneWidget);

    await tester.tap(find.text('代码及维基使用求助'));
    await _settleRequests(tester);
    expect(find.text('Wikit搜索的问题'), findsOneWidget);

    await tester.tap(find.text('Wikit搜索的问题'));
    await _settleRequests(tester);
    expect(find.text('讨论'), findsOneWidget);
    expect(find.text('Wikit搜索的问题'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('在浏览器中回复'), 400);
    expect(find.text('在浏览器中回复'), findsWidgets);
    // 应用内不得出现伪造的本地回复按钮。
    expect(find.text('回复'), findsNothing);
  });

  testWidgets('论坛作者可进入公开资料页，且不展示真实姓名与网站', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final transport = _FixtureTransport();
    final container = await _pump(tester, _environment(transport));
    await _openForum(tester, container);
    await tester.tap(find.text('代码及维基使用求助'));
    await _settleRequests(tester);
    await tester.tap(find.text('Wikit搜索的问题'));
    await _settleRequests(tester);

    await tester.scrollUntilVisible(find.text('H_W').first, 400);
    await tester.tap(find.text('H_W').first);
    await _settleRequests(tester);

    expect(find.text('用户'), findsOneWidget);
    expect(find.text('H_W'), findsWidgets);
    expect(find.textContaining('Wikidot 注册于 2022-06-28'), findsOneWidget);
    expect(find.textContaining('本站成员'), findsOneWidget);
    // 用户主页原 HTML 含 Real name / Website，客户端必须忽略。
    expect(find.textContaining('叫我HW'), findsNothing);
    expect(find.textContaining('hw233.cn'), findsNothing);
  });

  testWidgets('用户名含空格时资料路由可正确解码，无主页地址不发起请求', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final transport = _FixtureTransport();
    final container = await _pump(tester, _environment(transport));
    container
        .read(routerProvider)
        .push(AppRoutes.user(name: 'sodium candle 450'));
    await tester.pumpAndSettle();

    expect(find.text('sodium candle 450'), findsOneWidget);
    expect(find.text('查看 Wikidot 主页'), findsNothing);
    expect(transport.requests, isEmpty);
  });

  testWidgets('词条页提供讨论入口与官方网页编辑，不显示本地编辑按钮', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final environment = _environment(_FixtureTransport());
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appEnvironmentProvider.overrideWithValue(environment),
          settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
          mediaLoaderProvider.overrideWithValue(FakeMediaLoader()),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: GoRouter(
            initialLocation: '/article/kang',
            routes: <RouteBase>[
              GoRoute(
                path: '/article/:slug',
                builder: (BuildContext context, GoRouterState state) =>
                    ArticlePage(slug: '/${state.pathParameters['slug']}'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('KANG虚拟机'), findsWidgets);
    expect(find.byType(Scrollable), findsWidgets);

    expect(find.text('讨论（3）'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('编辑这个词条'), 200);
    expect(find.text('讨论（3）'), findsOneWidget);
    expect(find.text('编辑这个词条'), findsOneWidget);
    expect(find.textContaining('编辑与源码保存在 Wikidot 官方页面完成'), findsOneWidget);
    // 没有本地编辑器，不显示「保存」「发布」等无效按钮。
    expect(find.text('保存'), findsNothing);
    expect(find.text('发布'), findsNothing);

    await tester.tap(find.text('编辑这个词条'));
    await tester.pumpAndSettle();
    expect(find.text('将离开应用'), findsOneWidget);
    expect(find.textContaining('/edit/true'), findsNothing);
    expect(find.text('取消'), findsOneWidget);
  });
}
