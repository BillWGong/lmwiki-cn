/// 设置：主题切换、持久化、设置子页与授权声明。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/app/app.dart';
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
    await tester.dragUntilVisible(
      find.text('主题'),
      find.byType(ListView).last,
      const Offset(0, -140),
    );
    await tester.pump();
    await tester.tap(find.text('主题'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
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

    await tester.dragUntilVisible(
      find.text('关于与授权'),
      find.byType(ListView).last,
      const Offset(0, -160),
    );
    await tester.pump();
    await tester.tap(find.text('关于与授权'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('非官方声明'), findsOneWidget);
    expect(find.textContaining('BillWGong'), findsOneWidget);
    expect(find.text('内容来源'), findsOneWidget);
    expect(find.text('内容授权'), findsOneWidget);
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
    await tester.dragUntilVisible(
      find.text('动效级别'),
      find.byType(ListView).last,
      const Offset(0, -140),
    );
    await tester.pump();
    await tester.tap(find.text('动效级别'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('性能与动效'), findsOneWidget);
    expect(find.text('智能匹配'), findsOneWidget);
    await tester.tap(find.text('省电模式'));
    await tester.pump();
    expect((await store.load()).performanceMode, PerformanceMode.battery);
  });
}
