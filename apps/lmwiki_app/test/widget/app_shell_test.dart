/// 外壳与导航：五个入口、状态保持、主题与大字号。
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

import 'dart:io';

import '../support/memory_settings_store.dart';
import '../support/test_env.dart';
import '../support/ui.dart';

AppEnvironment _seededEnvironment() => createTestEnvironment(
  index: <ArticleIndexEntry>[
    sampleEntry(slug: '/kang', title: 'KANG虚拟机', tags: <String>['原创', '应用']),
    sampleEntry(slug: '/duowei', title: '多维爱眼体操', tags: <String>['原创', '图像']),
  ],
);

Future<void> _pumpApp(WidgetTester tester, AppEnvironment environment) async {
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

  testWidgets('五个导航入口都可达', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final environment = _seededEnvironment();
    await _pumpApp(tester, environment);

    for (final label in <String>['首页', '探索', '社区', '收藏', '我的']) {
      expect(find.text(label), findsWidgets, reason: '缺少入口 $label');
    }

    await tapNav(tester, '社区');
    expect(find.text('最近创建'), findsOneWidget);
    expect(find.text('论坛动态'), findsOneWidget);

    await tapNav(tester, '探索');
    expect(find.text('随机档案'), findsOneWidget);
  });

  testWidgets('切换 Tab 保留探索页输入状态', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final environment = _seededEnvironment();
    await _pumpApp(tester, environment);

    await tapNav(tester, '探索');
    await tester.enterText(find.byType(TextField), 'KANG');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    await tapNav(tester, '收藏');
    await tapNav(tester, '探索');

    expect(find.text('KANG'), findsOneWidget);
  });

  testWidgets('一级页面返回弹出退出确认，取消后保留状态', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final environment = _seededEnvironment();
    await _pumpApp(tester, environment);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('退出应用？'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('退出应用？'), findsNothing);
    expect(find.text('首页'), findsWidgets);
  });

  testWidgets('深色主题生效', (WidgetTester tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    final environment = _seededEnvironment();
    await _pumpApp(tester, environment);

    final context = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(context).brightness, Brightness.dark);
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(
      scaffold.backgroundColor ?? Theme.of(context).scaffoldBackgroundColor,
      Theme.of(context).scaffoldBackgroundColor,
    );
  });

  testWidgets('系统字号 200% 不溢出', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final environment = _seededEnvironment();
    await _pumpApp(tester, environment);

    await tapNav(tester, '探索');
    expect(tester.takeException(), isNull);

    await tapNav(tester, '收藏');
    expect(tester.takeException(), isNull);
  });

  testWidgets('初始化失败展示重试入口，不显示开发者信息', (WidgetTester tester) async {
    // 用普通文件占住目录路径，使初始化必然失败。
    final blocker = File(
      '${Directory.systemTemp.createTempSync('lmwiki_blocked').path}/blocked',
    );
    blocker.writeAsStringSync('x');
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appEnvironmentProvider.overrideWithValue(
            AppEnvironment(
              dataDirectory: Directory('${blocker.path}/data'),
              transportFactory: FailingTransport.new,
            ),
          ),
          settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
        ],
        child: const LmWikiApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('重试'), findsWidgets);
    for (final term in <String>['SQLite', 'FTS5', 'Repository', 'Exception']) {
      expect(find.textContaining(term), findsNothing);
    }
  });
}
