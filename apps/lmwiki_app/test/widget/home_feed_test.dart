/// 首页模块 Widget 测试（P4-01）：真实首页夹具 + 内容过滤 + 更多 + 随机入口。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/app/app.dart';
import 'package:lmwiki_app/bootstrap/app_bootstrap.dart';
import 'package:lmwiki_app/bootstrap/app_environment.dart';
import 'package:lmwiki_app/bootstrap/app_providers.dart';
import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import '../support/fake_webview_platform.dart';
import '../support/memory_settings_store.dart';
import '../support/test_env.dart';

class _FixtureTransport implements HttpTransport {
  _FixtureTransport(this.body);

  final String body;
  int requests = 0;

  @override
  Future<HttpResponseData> send(
    HttpRequestSpec spec, {
    CancelToken? cancelToken,
  }) async {
    requests += 1;
    return HttpResponseData(
      statusCode: 200,
      headers: const <String, String>{
        'content-type': 'text/html; charset=utf-8',
      },
      bodyBytes: utf8.encode(body),
      finalUrl: spec.url,
    );
  }

  @override
  void close() {}
}

String _homeHtml() =>
    File('../../packages/lmwiki_core/test/fixtures/home_start.html')
        .readAsStringSync();

AppEnvironment _environment({
  required bool homeModules,
  HttpTransport? transport,
}) => createTestEnvironment(
  enableHomeModules: homeModules,
  offline: transport == null,
  transportFactory: transport == null ? null : () => transport,
  index: <ArticleIndexEntry>[
    sampleEntry(
      slug: '/kang-xu-ni-ji',
      title: 'KANG虚拟机（受限）',
      tier: ContentTier.restricted,
    ),
    sampleEntry(slug: '/mei-mei', title: '美美'),
  ],
);

Future<void> _pump(WidgetTester tester, AppEnvironment environment) async {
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
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUp(() async => AppBootstrap.shutdown());
  tearDown(() async => AppBootstrap.shutdown());

  testWidgets('首页展示真实模块并过滤受限词条', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final transport = _FixtureTransport(_homeHtml());
    await _pump(tester, _environment(homeModules: true, transport: transport));

    expect(find.textContaining('1315'), findsWidgets);
    expect(find.text('最新发现'), findsOneWidget);
    expect(find.text('最近创建'), findsOneWidget);
    expect(find.text('最近编辑'), findsOneWidget);
    expect(find.text('全站通告'), findsOneWidget);
    expect(find.text('随机档案'), findsOneWidget);

    // HO-5：受限词条不出现在首页任何模块。
    expect(find.textContaining('KANG虚拟机'), findsNothing);
    // 正常词条正常展示。
    expect(find.textContaining('多维爱眼体操'), findsWidgets);
  });

  testWidgets('更多入口打开原站完整列表，而不是社区默认页', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final platform = FakeWebViewPlatform();
    WebViewPlatform.instance = platform;

    final transport = _FixtureTransport(_homeHtml());
    await _pump(tester, _environment(homeModules: true, transport: transport));

    final more = find.text('更多');
    expect(find.text('最近创建'), findsOneWidget);
    expect(find.text('最近编辑'), findsOneWidget);
    expect(more, findsWidgets);
    await tester.ensureVisible(more.at(1));
    await tester.pump();
    await tester.tap(more.at(1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // 官方网页容器加载的是 /system:recent-changes，而不是社区默认动态页。
    expect(find.text('最近编辑'), findsWidgets);
    expect(
      platform.lastController?.loadedRequest?.uri.path,
      '/system:recent-changes',
    );
  });

  testWidgets('离线时首页给出恢复提示，仍可随机阅读本地词条', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await _pump(tester, _environment(homeModules: true));

    expect(find.text('暂时没有可显示的站点动态'), findsOneWidget);
    expect(find.text('站点概览'), findsNothing);
    expect(find.text('最新发现'), findsNothing);
    expect(find.text('随机档案'), findsOneWidget);
  });

  testWidgets('预算耗尽时继续展示持久化快照，且不显示无效重试', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final transport = _FixtureTransport(_homeHtml());
    final environment = _environment(homeModules: true, transport: transport);
    final services = await AppBootstrap.ensureStarted(environment);
    final snapshot = const HomeAdapter().parse(
      _homeHtml(),
      baseUrl: Uri.parse('https://lostmedia.wikidot.com/'),
      fetchedAt: DateTime.utc(2026, 12, 12, 4),
    );
    services.repository.saveHome(snapshot);
    while (services.budget.remaining > 0) {
      services.budget.consume();
    }
    await AppBootstrap.shutdown();

    await _pump(tester, environment);
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('最新发现'), findsOneWidget);
    expect(find.textContaining('今日请求已达上限'), findsOneWidget);
    expect(find.text('重试'), findsNothing);
    // 预算耗尽后不再向上游发请求。
    expect(transport.requests, 0);
  });

  testWidgets('没有缓存且预算耗尽时给出本地内容入口，而不是整页错误', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final transport = _FixtureTransport(_homeHtml());
    final environment = _environment(homeModules: true, transport: transport);
    final services = await AppBootstrap.ensureStarted(environment);
    while (services.budget.remaining > 0) {
      services.budget.consume();
    }
    await AppBootstrap.shutdown();

    await _pump(tester, environment);
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('今日请求已达上限'), findsOneWidget);
    expect(find.text('重试'), findsNothing);
    expect(find.text('查看已缓存词条'), findsOneWidget);
    expect(transport.requests, 0);
  });
}
