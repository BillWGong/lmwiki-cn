/// 全局状态保持（STATE-01）：切 Tab、主题切换、尺寸变化不丢输入与结果，
/// 也不重复请求首页。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/app/app.dart';
import 'package:lmwiki_app/bootstrap/app_bootstrap.dart';
import 'package:lmwiki_app/bootstrap/app_providers.dart';
import 'package:lmwiki_app/core/app_settings.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../support/memory_settings_store.dart';
import '../support/test_env.dart';
import '../support/ui.dart';

class _CountingTransport implements HttpTransport {
  _CountingTransport(this.body);

  final String body;
  final Map<String, int> paths = <String, int>{};

  int get homeRequests => paths['/'] ?? 0;
  int get requests => paths.values.fold(0, (int sum, int value) => sum + value);

  @override
  Future<HttpResponseData> send(
    HttpRequestSpec spec, {
    CancelToken? cancelToken,
  }) async {
    paths.update(spec.url.path, (int value) => value + 1, ifAbsent: () => 1);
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

void main() {
  setUp(() async => AppBootstrap.shutdown());
  tearDown(() async => AppBootstrap.shutdown());

  testWidgets('切 Tab、主题与尺寸变化保留搜索输入，首页不重复请求', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final transport = _CountingTransport(_homeHtml());
    final environment = createTestEnvironment(
      enableHomeModules: true,
      transportFactory: () => transport,
      index: <ArticleIndexEntry>[
        sampleEntry(slug: '/kang', title: 'KANG虚拟机'),
        sampleEntry(slug: '/duowei', title: '多维爱眼体操'),
      ],
      documents: <ArticleDocument>[
        sampleDocument(slug: '/duowei', title: '多维爱眼体操'),
      ],
    );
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
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    final baseline = transport.homeRequests;
    expect(baseline, 1);

    // 首页滚动位置在切换后保持。
    final homeList = find.byKey(const PageStorageKey<String>('home'));
    await tester.drag(homeList, const Offset(0, -320));
    await tester.pump();
    final homeScroll = tester
        .state<ScrollableState>(
          find.descendant(of: homeList, matching: find.byType(Scrollable)),
        )
        .position
        .pixels;
    expect(homeScroll, greaterThan(0));

    // 搜索输入与结果。
    await tapNav(tester, '探索');
    await tester.enterText(find.byType(TextField), '爱眼');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(find.text('多维爱眼体操'), findsWidgets);

    // 切到其他 Tab 再回来：首页滚动、输入与结果保持，且不新增首页请求。
    await tapNav(tester, '首页');
    expect(
      tester
          .state<ScrollableState>(
            find.descendant(of: homeList, matching: find.byType(Scrollable)),
          )
          .position
          .pixels,
      homeScroll,
    );
    await tapNav(tester, '社区');
    await tapNav(tester, '探索');
    expect(find.text('爱眼'), findsOneWidget);
    expect(find.text('多维爱眼体操'), findsWidgets);
    expect(transport.homeRequests, baseline);

    // 切换深色主题：页面状态保持，不重新请求首页。
    await container.read(settingsProvider.notifier).setTheme(
      ThemePreference.dark,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('爱眼'), findsOneWidget);
    expect(
      Theme.of(tester.element(find.text('探索').first)).brightness,
      Brightness.dark,
    );
    expect(transport.homeRequests, baseline);

    // 主题切换后首页滚动位置仍在。
    await tapNav(tester, '首页');
    expect(
      tester
          .state<ScrollableState>(
            find.descendant(of: homeList, matching: find.byType(Scrollable)),
          )
          .position
          .pixels,
      homeScroll,
    );
    await tapNav(tester, '探索');

    // 横竖屏尺寸变化（Activity 不重建）：输入仍保留。
    tester.view.physicalSize = const Size(1920, 1080);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('爱眼'), findsOneWidget);
    expect(transport.homeRequests, baseline);
  });
}
