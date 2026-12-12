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

    expect(find.text('站点概览'), findsOneWidget);
    expect(find.text('1315'), findsOneWidget);
    expect(find.text('最新发现'), findsOneWidget);
    expect(find.text('最近创建'), findsOneWidget);
    expect(find.text('最近编辑'), findsOneWidget);
    expect(find.text('全站通告'), findsOneWidget);
    expect(find.text('随机看看'), findsOneWidget);

    // HO-5：受限词条不出现在首页任何模块。
    expect(find.textContaining('KANG虚拟机'), findsNothing);
    // 正常词条正常展示。
    expect(find.textContaining('美美'), findsWidgets);
  });

  testWidgets('更多入口进入对应动态分类，并保留原模块内容', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final transport = _FixtureTransport(_homeHtml());
    await _pump(tester, _environment(homeModules: true, transport: transport));

    final more = find.text('更多');
    expect(find.text('最近创建'), findsOneWidget);
    expect(find.text('最近编辑'), findsOneWidget);
    expect(more, findsWidgets);
    await tester.ensureVisible(more.first);
    await tester.pump();
    await tester.tap(more.first);
    await tester.pumpAndSettle();

    // 跳转到动态页，而不是原地展开。
    expect(find.text('动态'), findsWidgets);
    expect(find.text('最近创建'), findsWidgets);
    expect(find.text('最近编辑'), findsOneWidget);
    expect(find.text('最新发现'), findsOneWidget);
    expect(find.text('论坛动态'), findsOneWidget);
  });

  testWidgets('离线时首页给出恢复提示，仍可随机阅读本地词条', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await _pump(tester, _environment(homeModules: true));

    expect(find.text('暂时没有可显示的站点动态'), findsOneWidget);
    expect(find.text('站点概览'), findsNothing);
    expect(find.text('最新发现'), findsNothing);
    expect(find.text('随机看看'), findsOneWidget);
  });
}
