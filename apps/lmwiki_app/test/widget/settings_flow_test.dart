/// 设置：主题切换、持久化、设置子页与授权声明。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/app/app.dart';
import 'package:lmwiki_app/app/app_info.dart';
import 'package:lmwiki_app/bootstrap/app_bootstrap.dart';
import 'package:lmwiki_app/bootstrap/app_environment.dart';
import 'package:lmwiki_app/bootstrap/app_providers.dart';
import 'package:lmwiki_app/core/app_settings.dart';
import 'package:lmwiki_app/core/motion_profile.dart';
import 'package:lmwiki_app/core/perf_trace.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../support/memory_settings_store.dart';
import '../support/test_env.dart';
import '../support/ui.dart';

Future<void> _pumpApp(
  WidgetTester tester, {
  required ProviderContainer container,
}) async {
  tester.view.physicalSize = const Size(1080, 1920);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const LmWikiApp()),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 200));
}

ProviderContainer _container(
  AppEnvironment environment,
  MemorySettingsStore store,
) {
  return ProviderContainer(
    overrides: <Override>[
      appEnvironmentProvider.overrideWithValue(environment),
      settingsStoreProvider.overrideWithValue(store),
      perfTraceProvider.overrideWithValue(PerfTrace.disabled()),
    ],
  );
}

void main() {
  setUp(() async {
    await AppBootstrap.shutdown();
  });

  tearDown(() async {
    await AppBootstrap.shutdown();
  });

  testWidgets('切换深色主题并在重启后保持', (WidgetTester tester) async {
    final environment = createTestEnvironment(
      index: <ArticleIndexEntry>[sampleEntry(slug: '/kang', title: 'KANG虚拟机')],
    );
    final store = MemorySettingsStore();
    final container = _container(environment, store);
    addTearDown(container.dispose);
    await _pumpApp(tester, container: container);

    await openSettings(tester);
    await tester.tap(find.text('外观'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('深色'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      Theme.of(tester.element(find.byType(Scaffold).last)).brightness,
      Brightness.dark,
    );
    expect((await store.load()).theme, ThemePreference.dark);

    // 模拟进程重启：同一份设置重新加载后仍是深色。
    await tester.pumpWidget(const SizedBox.shrink());
    await AppBootstrap.shutdown();
    final restarted = _container(environment, store);
    addTearDown(restarted.dispose);
    await _pumpApp(tester, container: restarted);
    expect(
      Theme.of(tester.element(find.byType(Scaffold).last)).brightness,
      Brightness.dark,
    );
  });

  testWidgets('存储页与关于页可到达且文案合规', (WidgetTester tester) async {
    final environment = createTestEnvironment(
      index: <ArticleIndexEntry>[sampleEntry(slug: '/kang', title: 'KANG虚拟机')],
      documents: <ArticleDocument>[
        sampleDocument(slug: '/kang', title: 'KANG虚拟机'),
      ],
    );
    final container = _container(environment, MemorySettingsStore());
    addTearDown(container.dispose);
    await _pumpApp(tester, container: container);

    await openSettings(tester);
    await tester.dragUntilVisible(
      find.text('存储与缓存'),
      find.byType(ListView).last,
      const Offset(0, -160),
    );
    await tester.pump();
    await tester.tap(find.text('存储与缓存'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('应用占用空间'), findsOneWidget);
    await tester.dragUntilVisible(
      find.text('缓存上限'),
      find.byType(ListView).last,
      const Offset(0, -160),
    );
    await tester.pump();
    expect(find.text('缓存上限'), findsOneWidget);
    await tester.dragUntilVisible(
      find.text('清理未收藏的正文缓存'),
      find.byType(ListView).last,
      const Offset(0, -160),
    );
    expect(find.text('清理未收藏的正文缓存'), findsOneWidget);
    expect(find.text('清空阅读历史'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.dragUntilVisible(
      find.text('关于应用'),
      find.byType(ListView).last,
      const Offset(0, -160),
    );
    await tester.pump();
    await tester.tap(find.text('关于应用'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(AppInfo.tagline), findsOneWidget);
    await tester.dragUntilVisible(
      find.textContaining('BillWGong'),
      find.byType(ListView).last,
      const Offset(0, -160),
    );
    expect(find.textContaining('BillWGong'), findsOneWidget);
    await tester.dragUntilVisible(
      find.text('内容授权'),
      find.byType(ListView).last,
      const Offset(0, -160),
    );
    expect(find.text('内容授权'), findsOneWidget);
    expect(find.text('CC BY-SA 4.0'), findsOneWidget);
    expect(find.textContaining('BillW Public License 1.0'), findsWidgets);
    await tester.dragUntilVisible(
      find.text('非官方声明与内容来源'),
      find.byType(ListView).last,
      const Offset(0, -160),
    );
    await tester.pump();
    await tester.tap(find.text('非官方声明与内容来源'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('非官方声明'), findsOneWidget);
    expect(find.text('内容来源'), findsOneWidget);
    // 普通界面不出现实现细节。
    for (final term in <String>['SQLite', 'FTS5', 'Repository', 'HTTP']) {
      expect(find.textContaining(term), findsNothing, reason: term);
    }
  });

  testWidgets('性能与动效设置可到达并切换档位', (WidgetTester tester) async {
    final environment = createTestEnvironment(
      index: <ArticleIndexEntry>[sampleEntry(slug: '/kang', title: 'KANG虚拟机')],
    );
    final store = MemorySettingsStore();
    final container = _container(environment, store);
    addTearDown(container.dispose);
    await _pumpApp(tester, container: container);

    await openSettings(tester);
    await tester.tap(find.text('性能与动效'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('智能匹配'), findsOneWidget);
    await tester.tap(find.text('省电模式'));
    await tester.pump();
    expect((await store.load()).performanceMode, PerformanceMode.battery);
  });

  testWidgets('统计标识尚未生成时隐藏重置按钮，生成后出现', (WidgetTester tester) async {
    final environment = createTestEnvironment(
      index: <ArticleIndexEntry>[sampleEntry(slug: '/kang', title: 'KANG虚拟机')],
    );
    final store = MemorySettingsStore(
      const AppSettings(
        analyticsConsentVersion: AppSettings.privacyVersion,
        analyticsEnabled: false,
      ),
    );
    final container = _container(environment, store);
    addTearDown(container.dispose);
    await _pumpApp(tester, container: container);

    await openSettings(tester);
    await tester.dragUntilVisible(
      find.text('隐私与统计'),
      find.byType(ListView).last,
      const Offset(0, -160),
    );
    await tester.pump();
    await tester.tap(find.text('隐私与统计'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('尚未生成'), findsOneWidget);
    expect(find.text('重置统计标识'), findsNothing);
    expect(find.textContaining('并非完全匿名'), findsOneWidget);

    await tester.tap(find.text('参与使用情况统计'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('尚未生成'), findsNothing);
    expect(find.text('重置统计标识'), findsOneWidget);
  });

  testWidgets('个人中心承载账号与个人入口，设置页不重复堆叠', (WidgetTester tester) async {
    final environment = createTestEnvironment(
      index: <ArticleIndexEntry>[sampleEntry(slug: '/kang', title: 'KANG虚拟机')],
    );
    final store = MemorySettingsStore();
    final container = _container(environment, store);
    addTearDown(container.dispose);
    await _pumpApp(tester, container: container);

    await tapNav(tester, '我的');
    for (final label in <String>[
      '阅读档案',
      '收藏',
      '阅读历史',
      '离线缓存',
      '本地草稿',
      '设置',
      '帮助与反馈',
      '关于应用',
    ]) {
      expect(find.text(label), findsWidgets, reason: '我的页应包含 $label');
    }
    for (final label in <String>['外观', '阅读', '隐私与统计', '检查更新']) {
      expect(find.text(label), findsNothing, reason: '我的页不应包含配置入口 $label');
    }

    await openSettings(tester);
    for (final label in <String>[
      '外观',
      '阅读',
      '性能与动效',
      '通知与订阅',
      '网页浏览',
      '网络与同步',
    ]) {
      expect(find.text(label), findsOneWidget, reason: '设置页应包含 $label');
    }
    await tester.dragUntilVisible(
      find.text('高级设置'),
      find.byType(ListView).last,
      const Offset(0, -160),
    );
    await tester.pump();
    for (final label in <String>[
      '存储与缓存',
      '隐私与统计',
      '检查更新',
      '高级设置',
    ]) {
      expect(find.text(label), findsOneWidget, reason: '设置页应包含 $label');
    }
    expect(find.textContaining('在「我的」中管理'), findsNothing);
    for (final label in <String>['本地草稿', '帮助与反馈', '关于应用']) {
      expect(find.text(label), findsNothing, reason: '设置页不应重复 $label');
    }
  });
}
