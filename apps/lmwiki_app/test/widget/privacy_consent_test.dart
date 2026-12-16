/// 隐私同意：未选择前不上报，选择结果写入设置。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/app/app.dart';
import 'package:lmwiki_app/bootstrap/app_bootstrap.dart';
import 'package:lmwiki_app/bootstrap/app_providers.dart';
import 'package:lmwiki_app/core/analytics.dart';
import 'package:lmwiki_app/core/app_settings.dart';
import 'package:lmwiki_app/core/perf_trace.dart';

import '../support/memory_settings_store.dart';
import '../support/test_env.dart';

/// 模拟真机上的异步设置读取：首帧时设置尚未加载完成。
class _DelayedSettingsStore extends MemorySettingsStore {
  _DelayedSettingsStore(super.settings);

  @override
  Future<AppSettings> load() async {
    await Future<void>.delayed(const Duration(milliseconds: 80));
    return super.load();
  }
}

void main() {
  setUp(() async {
    await AppBootstrap.shutdown();
  });

  tearDown(() async {
    await AppBootstrap.shutdown();
  });

  late List<List<Map<String, Object?>>> sends;

  ProviderContainer containerFor(MemorySettingsStore store) {
    sends = <List<Map<String, Object?>>>[];
    final reporter = AnalyticsReporter(
      endpoint: Uri.parse('https://example.com/'),
      installationId: '0123456789abcdef0123456789abcdef',
      debounce: Duration.zero,
      sender: (Uri endpoint, List<Map<String, Object?>> events) async {
        sends.add(events);
        return true;
      },
    );
    addTearDown(reporter.dispose);
    return ProviderContainer(
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(
          createTestEnvironment(
            analyticsUrl: Uri.parse('https://example.com/'),
          ),
        ),
        settingsStoreProvider.overrideWithValue(store),
        perfTraceProvider.overrideWithValue(PerfTrace.disabled()),
        analyticsReporterProvider.overrideWith((Ref ref) {
          final settings = ref.watch(settingsProvider).value;
          return settings?.analyticsActive == true ? reporter : null;
        }),
      ],
    );
  }

  Future<void> pumpApp(WidgetTester tester, ProviderContainer container) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const LmWikiApp()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('首次启动展示隐私选择，仅阅读后不启用统计', (WidgetTester tester) async {
    final store = MemorySettingsStore();
    final container = containerFor(store);
    addTearDown(container.dispose);
    await pumpApp(tester, container);

    expect(find.text('隐私与统计'), findsOneWidget);
    expect(container.read(analyticsReporterProvider), isNull);

    await tester.tap(find.text('仅阅读，不参与统计'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('隐私与统计'), findsNothing);
    final settings = container.read(settingsProvider).value!;
    expect(settings.hasAnalyticsConsent, isTrue);
    expect(settings.analyticsActive, isFalse);
    expect(container.read(analyticsReporterProvider), isNull);
    expect(sends, isEmpty);
  });

  testWidgets('同意后生成匿名标识并启用统计', (WidgetTester tester) async {
    final store = MemorySettingsStore();
    final container = containerFor(store);
    addTearDown(container.dispose);
    await pumpApp(tester, container);

    await tester.tap(find.text('同意并继续'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('隐私与统计'), findsNothing);
    final settings = container.read(settingsProvider).value!;
    expect(settings.analyticsActive, isTrue);
    expect(
      RegExp(r'^[0-9a-f]{32}$').hasMatch(settings.analyticsDeviceId ?? ''),
      isTrue,
    );
    expect(container.read(analyticsReporterProvider), isNotNull);
    expect(sends, isNotEmpty);
  });

  testWidgets('已同意状态下冷启动异步读取设置后仍上报启动事件', (WidgetTester tester) async {
    final store = _DelayedSettingsStore(
      const AppSettings(
        analyticsConsentVersion: AppSettings.privacyVersion,
        analyticsEnabled: true,
        analyticsDeviceId: '0123456789abcdef0123456789abcdef',
      ),
    );
    final container = containerFor(store);
    addTearDown(container.dispose);
    await pumpApp(tester, container);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('隐私与统计'), findsNothing);
    expect(sends, isNotEmpty);
    expect(sends.first.first['name'], 'app_open');
  });
}
