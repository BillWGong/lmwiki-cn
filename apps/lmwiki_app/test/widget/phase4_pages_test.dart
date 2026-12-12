/// Phase 4 页面级回归：动态、收藏分段、设置新增项。
library;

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
import '../support/ui.dart';

AppEnvironment _env() => createTestEnvironment(
  index: <ArticleIndexEntry>[
    sampleEntry(slug: '/kang', title: 'KANG虚拟机'),
  ],
  documents: <ArticleDocument>[
    sampleDocument(slug: '/kang', title: 'KANG虚拟机'),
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

  testWidgets('动态页提供四类栏目', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await _pump(tester, _env());
    await tapNav(tester, '动态');
    expect(find.text('最近创建'), findsOneWidget);
    expect(find.text('最近编辑'), findsOneWidget);
    expect(find.text('最新发现'), findsOneWidget);
    expect(find.text('论坛动态'), findsOneWidget);
  });

  testWidgets('收藏页提供收藏/历史/已缓存三段', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await _pump(tester, _env());
    await tapNav(tester, '收藏');
    expect(find.text('收藏'), findsWidgets);
    expect(find.text('历史'), findsOneWidget);
    expect(find.text('已缓存'), findsOneWidget);
    await tester.tap(find.text('已缓存'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('KANG虚拟机'), findsWidgets);
  });

  testWidgets('设置页含行距、标签订阅与同步诊断', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await _pump(tester, _env());
    await tapNav(tester, '我的');
    await tester.dragUntilVisible(
      find.text('行距'),
      find.byType(ListView).last,
      const Offset(0, -160),
    );
    expect(find.text('行距'), findsOneWidget);
    await tester.dragUntilVisible(
      find.text('标签订阅'),
      find.byType(ListView).last,
      const Offset(0, -160),
    );
    expect(find.text('标签订阅'), findsOneWidget);
    await tester.dragUntilVisible(
      find.text('同步诊断'),
      find.byType(ListView).last,
      const Offset(0, -160),
    );
    expect(find.text('同步诊断'), findsOneWidget);
  });
}
