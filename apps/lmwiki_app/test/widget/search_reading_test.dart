/// 搜索、阅读、收藏与离线的真实链路（使用真实数据库，不联网）。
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
import 'package:lmwiki_app/core/app_settings.dart';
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

/// 索引刷新用的模拟上游：返回带「鲤鱼Ace」的 /all:all 与 sitemap。
class _RefreshingIndexTransport implements HttpTransport {
  final List<Uri> requests = <Uri>[];

  static const String _indexHtml = '''
<html><body><div id="page-content"><table class="wiki-content-table">
<tr><td><a href="/kang">KANG虚拟机</a></td><td><span class="article-link" style="/* 原创 应用 丢失 */"></span></td></tr>
<tr><td><a href="/liyuace-zao-qi-shi-pin">鲤鱼Ace早期视频（部分发现的游戏和生活系列视频；2015-2017年）</a></td><td><span class="article-link" style="/* cn 我的世界 血腥内容 视频 部分发现 */"></span></td></tr>
</table></div></body></html>
''';

  static const String _sitemapXml = '''
<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
<url><loc>https://lostmedia.wikidot.com/kang</loc><lastmod>2026-12-19T00:00:00Z</lastmod></url>
<url><loc>https://lostmedia.wikidot.com/liyuace-zao-qi-shi-pin</loc><lastmod>2026-12-19T00:00:00Z</lastmod></url>
</urlset>
''';

  @override
  Future<HttpResponseData> send(
    HttpRequestSpec spec, {
    CancelToken? cancelToken,
  }) async {
    requests.add(spec.url);
    final body = switch (spec.url.path) {
      '/all:all' => _indexHtml,
      '/sitemap.xml' => _sitemapXml,
      _ => null,
    };
    if (body == null) {
      return HttpResponseData(
        statusCode: 404,
        headers: const <String, String>{},
        bodyBytes: const <int>[],
        finalUrl: spec.url,
      );
    }
    return HttpResponseData(
      statusCode: 200,
      headers: const <String, String>{'content-type': 'text/html; charset=utf-8'},
      bodyBytes: utf8.encode(body),
      finalUrl: spec.url,
    );
  }

  @override
  void close() {}
}

Future<void> _pumpApp(
  WidgetTester tester,
  AppEnvironment environment, {
  AppSettings settings = AppSettings.defaults,
}) async {
  tester.view.physicalSize = const Size(1080, 1920);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(environment),
        settingsStoreProvider.overrideWithValue(MemorySettingsStore(settings)),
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

  testWidgets('探索页可按媒体类型、状态与订阅标签本地浏览', (WidgetTester tester) async {
    final environment = createTestEnvironment(
      index: <ArticleIndexEntry>[
        sampleEntry(
          slug: '/audio',
          title: '旧广播录音',
          tags: <String>['丢失', '音频', '1990年代'],
          status: MediaStatus.lost,
          type: MediaType.audio,
        ),
        sampleEntry(
          slug: '/game',
          title: '旧游戏录像',
          tags: <String>['发现', '游戏'],
          status: MediaStatus.found,
          type: MediaType.game,
        ),
        sampleEntry(
          slug: '/adult',
          title: '受限词条',
          tags: <String>['成人内容'],
          tier: ContentTier.restricted,
        ),
      ],
    );
    await _pumpApp(
      tester,
      environment,
      settings: const AppSettings(subscribedTags: <String>['丢失']),
    );

    await tapNav(tester, '探索');
    expect(find.text('随机档案'), findsOneWidget);
    expect(find.text('按媒体类型'), findsOneWidget);
    expect(find.text('已订阅标签'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('browse-media-audio')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('媒体 · 音频'), findsOneWidget);
    expect(find.text('旧广播录音'), findsOneWidget);
    expect(find.text('旧游戏录像'), findsNothing);

    await tester.tap(find.text('清除'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('按媒体类型'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey<String>('browse-subscribed-丢失')),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('标签 · 丢失'), findsOneWidget);
    expect(find.text('旧广播录音'), findsOneWidget);
    expect(find.text('受限词条'), findsNothing);

    await tester.tap(find.text('清除'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('按年代标签'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey<String>('browse-decade-1990年代')),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('标签 · 1990年代'), findsOneWidget);
    expect(find.text('旧广播录音'), findsOneWidget);
  });

  testWidgets('提交搜索后清空输入，最近搜索可再次点开', (WidgetTester tester) async {
    final environment = _seededEnvironment();
    await _pumpApp(tester, environment);

    await tapNav(tester, '探索');
    await tester.enterText(find.byType(TextField), '爱眼');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.byTooltip('清除'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('最近搜索'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('browse-recent-爱眼')));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('多维爱眼体操'), findsWidgets);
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
    expect(find.text('按媒体类型'), findsOneWidget);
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
    expect(find.text('按媒体类型'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '不存在的词条名');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('本地索引中没有匹配的词条'), findsOneWidget);
    expect(find.text('更新词条目录'), findsOneWidget);
  });

  testWidgets('搜索可命中的受限词条只显示标题与受限标记，点开为拦截页', (
    WidgetTester tester,
  ) async {
    final environment = _seededEnvironment();
    await _pumpApp(tester, environment);

    await tapNav(tester, '探索');
    await tester.enterText(find.byType(TextField), '受限');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();

    expect(find.text('受限词条'), findsOneWidget);
    expect(find.text('受限内容'), findsOneWidget);
    expect(find.textContaining('1 条为受限内容'), findsOneWidget);

    await tester.tap(find.text('受限词条'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('本词条含内容警告，应用内不提供正文。'), findsOneWidget);
    expect(find.textContaining('这是一段真实的正文'), findsNothing);
  });

  testWidgets('零结果可主动更新词条目录并自动重搜当前关键词', (
    WidgetTester tester,
  ) async {
    final transport = _RefreshingIndexTransport();
    final environment = createTestEnvironment(
      index: <ArticleIndexEntry>[sampleEntry(slug: '/kang', title: 'KANG虚拟机')],
      transportFactory: () => transport,
    );
    await _pumpApp(tester, environment);

    await tapNav(tester, '探索');
    await tester.enterText(find.byType(TextField), '鲤鱼');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('本地索引中没有匹配的词条'), findsOneWidget);
    expect(find.text('更新词条目录'), findsOneWidget);

    await tester.tap(find.text('更新词条目录'));
    // 调度器请求间隔 1.2s：推进时钟让 /all:all 与 sitemap 两次请求完成。
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 1300));
      await tester.pump();
    }
    expect(transport.requests.any((Uri uri) => uri.path == '/all:all'), isTrue);
    expect(find.textContaining('鲤鱼Ace早期视频'), findsOneWidget);
    expect(find.text('受限内容'), findsOneWidget);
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
