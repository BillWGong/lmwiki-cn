/// 实验性横屏（Phase 5.4.4）：默认竖屏，开启后宽屏使用侧栏。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/app/app.dart';
import 'package:lmwiki_app/bootstrap/app_bootstrap.dart';
import 'package:lmwiki_app/bootstrap/app_providers.dart';
import 'package:lmwiki_app/core/app_settings.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/design_system/components/bottom_nav.dart';
import 'package:lmwiki_app/features/settings/settings_page.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../support/memory_settings_store.dart';
import '../support/test_env.dart';

Future<void> _pumpApp(
  WidgetTester tester, {
  required Size size,
  required bool landscapeEnabled,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final environment = createTestEnvironment(
    index: <ArticleIndexEntry>[sampleEntry(slug: '/kang', title: 'KANG虚拟机')],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(environment),
        settingsStoreProvider.overrideWithValue(
          MemorySettingsStore(
            AppSettings.defaults.copyWith(landscapeEnabled: landscapeEnabled),
          ),
        ),
      ],
      child: const LmWikiApp(),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUp(() async => AppBootstrap.shutdown());
  tearDown(() async => AppBootstrap.shutdown());

  testWidgets('默认关闭时宽屏仍使用底部导航', (WidgetTester tester) async {
    await _pumpApp(
      tester,
      size: const Size(2400, 1200),
      landscapeEnabled: false,
    );
    expect(find.byType(AppBottomNav), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('nav-rail')), findsNothing);
  });

  testWidgets('开启横屏后宽屏使用侧栏并可切换页面', (WidgetTester tester) async {
    await _pumpApp(tester, size: const Size(2400, 1200), landscapeEnabled: true);
    expect(find.byKey(const ValueKey<String>('nav-rail')), findsOneWidget);
    expect(find.byType(AppBottomNav), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey<String>('nav-rail')),
        matching: find.text('探索'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('手机上保持底部导航，不受横屏开关影响', (WidgetTester tester) async {
    await _pumpApp(tester, size: const Size(1080, 1920), landscapeEnabled: true);
    expect(find.byType(AppBottomNav), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('nav-rail')), findsNothing);
  });

  testWidgets('实验性功能开关写入设置', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = MemorySettingsStore();
    final container = ProviderContainer(
      overrides: <Override>[settingsStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(serifBody: false),
          home: const ExperimentalPage(),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('横屏体验'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect((await store.load()).landscapeEnabled, isTrue);
  });
}
