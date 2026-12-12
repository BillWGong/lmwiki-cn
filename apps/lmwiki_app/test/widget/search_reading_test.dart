/// 搜索、阅读、收藏与离线的真实链路（使用真实数据库，不联网）。
library;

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
import 'package:lmwiki_core/lmwiki_core.dart';

import '../support/memory_settings_store.dart';
import '../support/test_env.dart';
import '../support/ui.dart';

AppEnvironment _seededEnvironment({bool withDocument = true}) {
  return createTestEnvironment(
    index: <ArticleIndexEntry>[
      sampleEntry(
        slug: '/kang',
        title: 'KANG虚拟机',
        tags: <String>['原创', '应用', '丢失'],
      ),
      sampleEntry(slug: '/duowei', title: '多维爱眼体操', tags: <String>['原创', '图像']),
      sampleEntry(
        slug: '/adult-entry',
        title: '受限词条',
        tags: <String>['成人内容'],
        tier: ContentTier.restricted,
      ),
    ],
    documents: withDocument
        ? <ArticleDocument>[sampleDocument(slug: '/duowei', title: '多维爱眼体操')]
        : const <ArticleDocument>[],
  );
}

Future<void> _pumpApp(WidgetTester tester, AppEnvironment environment) async {
  tester.view.physicalSize = const Size(1080, 1920);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(environment),
        settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
      ],
      child: const LmWikiApp(),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  setUp(() async {
    await AppBootstrap.shutdown();
  });

  tearDown(() async {
    await AppBootstrap.shutdown();
  });

  testWidgets('搜索真实词条并打开原生阅读页', (WidgetTester tester) async {
    final environment = _seededEnvironment();
    await _pumpApp(tester, environment);

    await tapNav(tester, '探索');
    await tester.enterText(find.byType(TextField), '爱眼');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();

    expect(find.text('多维爱眼体操'), findsOneWidget);
    expect(find.text('找到 1 条'), findsOneWidget);

    await tester.tap(find.text('多维爱眼体操'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // 标题、正文段落、未支持块降级、来源与授权都应出现。
    expect(find.text('多维爱眼体操'), findsWidgets);
    expect(find.textContaining('这是一段真实的正文'), findsOneWidget);
    expect(find.text('这部分内容暂时无法显示'), findsOneWidget);
    expect(find.text('来源与授权'), findsOneWidget);
    expect(find.text('查看原文'), findsOneWidget);
  });

  testWidgets('不输入关键词也能按标签浏览，取消标签后回到起点', (WidgetTester tester) async {
    final environment = _seededEnvironment();
    await _pumpApp(tester, environment);

    await tapNav(tester, '探索');
    await tester.tap(find.text('丢失').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();

    expect(find.text('清除筛选'), findsOneWidget);
    expect(find.textContaining('KANG虚拟机'), findsWidgets);
    expect(find.textContaining('多维爱眼体操'), findsNothing);

    await tester.tap(find.text('清除筛选'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('搜索词条'), findsOneWidget);
  });

  testWidgets('筛选面板可多选并一次应用', (WidgetTester tester) async {
    final environment = _seededEnvironment();
    await _pumpApp(tester, environment);

    await tapNav(tester, '探索');
    await tester.tap(find.text('更多筛选'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('丢失').last);
    await tester.pump();
    await tester.tap(find.text('部分发现').last);
    await tester.pump();
    await tester.tap(find.text('完成'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('清除筛选'), findsOneWidget);
    expect(find.textContaining('KANG虚拟机'), findsWidgets);
  });

  testWidgets('空查询与无结果都有明确文案', (WidgetTester tester) async {
    final environment = _seededEnvironment();
    await _pumpApp(tester, environment);

    await tapNav(tester, '探索');
    expect(find.text('搜索词条'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '不存在的词条名');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('没有匹配的词条'), findsOneWidget);
  });

  testWidgets('收藏后可跨重启保留，受限词条只显示标题与受限标记', (WidgetTester tester) async {
    final environment = _seededEnvironment();
    await _pumpApp(tester, environment);

    // 直接经仓库收藏一条真实词条与一条受限词条。
    final services = await AppBootstrap.ensureStarted(environment);
    services.repository.toggleBookmark('/kang');
    services.repository.toggleBookmark('/adult-entry');
    expect(services.repository.listBookmarks(), hasLength(2));

    // 模拟进程重启：释放全局实例，重新挂载界面。
    await tester.pumpWidget(const SizedBox.shrink());
    await AppBootstrap.shutdown();
    await _pumpApp(tester, environment);

    await tapNav(tester, '收藏');
    expect(find.text('KANG虚拟机'), findsOneWidget);
    expect(find.text('受限词条'), findsOneWidget);
    expect(find.text('受限内容'), findsOneWidget);
    expect(find.textContaining('这是一段真实的正文'), findsNothing);
  });

  testWidgets('未缓存词条在离线时给出明确提示', (WidgetTester tester) async {
    final environment = _seededEnvironment(withDocument: false);
    final container = ProviderContainer(
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(environment),
        settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
      ],
    );
    addTearDown(container.dispose);
    // 先让仓库就绪，再标记离线。
    final repository = await container.read(repositoryProvider.future);
    container.read(networkStatusProvider.notifier).markOffline();

    final view = await repository.openArticle('/kang', offline: true);
    expect(view, isA<MissingArticleView>());
    expect((view as MissingArticleView).degraded, isTrue);
  });

  testWidgets('受限词条不渲染正文，只给原文入口', (WidgetTester tester) async {
    final environment = _seededEnvironment();
    final container = ProviderContainer(
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(environment),
        settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
      ],
    );
    addTearDown(container.dispose);
    final repository = await container.read(repositoryProvider.future);
    final view = await repository.openArticle('/adult-entry', offline: true);
    expect(view, isA<RestrictedArticleView>());
    final restricted = view as RestrictedArticleView;
    expect(restricted.reasons, isNotEmpty);

    final router = GoRouter(
      initialLocation: '/article/adult-entry',
      routes: <RouteBase>[
        GoRoute(
          path: '/article/:slug',
          builder: (BuildContext context, GoRouterState state) =>
              ArticlePage(slug: '/${state.pathParameters['slug']}'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();

    expect(find.text('本词条含内容警告，应用内不提供正文。'), findsOneWidget);
    expect(find.text('前往原文'), findsOneWidget);
    expect(find.text('未支持区块的可见文本'), findsNothing);
  });

  testWidgets('离线时顶部展示离线条', (WidgetTester tester) async {
    final environment = _seededEnvironment();
    final container = ProviderContainer(
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(environment),
        settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
      ],
    );
    addTearDown(container.dispose);
    await container.read(repositoryProvider.future);
    container.read(networkStatusProvider.notifier).markOffline();
    expect(container.read(networkStatusProvider), isTrue);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const LmWikiApp()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('离线 · 显示已缓存内容'), findsOneWidget);
  });

  testWidgets('数据库文件位于应用私有目录并可重开', (WidgetTester tester) async {
    final environment = _seededEnvironment();
    final services = await AppBootstrap.ensureStarted(environment);
    expect(File(environment.databasePath).existsSync(), isTrue);
    expect(services.repository.stats()['articles'], 3);
    await AppBootstrap.shutdown();

    final reopened = await AppBootstrap.ensureStarted(environment);
    expect(reopened.repository.stats()['articles'], 3);
  });
}
