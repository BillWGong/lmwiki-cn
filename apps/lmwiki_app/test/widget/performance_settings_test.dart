/// 性能与动效设置（Phase 5.4.2）：模式选择、自定义开关、预览与默认恢复。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/bootstrap/app_providers.dart';
import 'package:lmwiki_app/core/motion_profile.dart';
import 'package:lmwiki_app/design_system/app_motion.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/features/settings/performance_page.dart';

import '../support/memory_settings_store.dart';

Future<ProviderContainer> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: <Override>[
      settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.light(serifBody: false),
        home: const _PerformanceHost(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
  return container;
}

class _PerformanceHost extends ConsumerWidget {
  const _PerformanceHost();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppMotionScope(
      config: ref.watch(motionConfigProvider),
      child: const PerformancePage(),
    );
  }
}

void main() {
  testWidgets('智能匹配默认选中并显示当前档位', (WidgetTester tester) async {
    final container = await _pump(tester);

    expect(find.text('智能匹配'), findsOneWidget);
    expect(find.text('省电模式'), findsOneWidget);
    expect(find.text('极致模式'), findsOneWidget);
    expect(find.text('当前：均衡模式'), findsOneWidget);
    expect(
      container.read(settingsProvider).value?.performanceMode,
      PerformanceMode.smart,
    );
  });

  testWidgets('切换省电模式后预览立即完成', (WidgetTester tester) async {
    final container = await _pump(tester);

    await tester.tap(find.text('省电模式'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 240));
    expect(
      container.read(settingsProvider).value?.performanceMode,
      PerformanceMode.battery,
    );

    await tester.ensureVisible(find.text('播放预览'));
    await tester.pump();
    await tester.tap(find.text('播放预览'));
    await tester.pump();
    final align = tester.widget<AnimatedAlign>(find.byType(AnimatedAlign));
    expect(align.duration, Duration.zero);
    expect(container.read(motionConfigProvider), MotionConfig.battery);
  });

  testWidgets('自定义开关逐项生效并可恢复默认', (WidgetTester tester) async {
    final container = await _pump(tester);

    await tester.tap(find.text('自定义'));
    await tester.pump();
    expect(find.text('自定义动效'), findsOneWidget);
    expect(find.text('背景模糊'), findsOneWidget);

    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    expect(
      container.read(settingsProvider).value?.customMotion.pageTransitions,
      isFalse,
    );

    await tester.ensureVisible(find.text('恢复均衡默认'));
    await tester.pump();
    await tester.tap(find.text('恢复均衡默认'));
    await tester.pump();
    expect(
      container.read(settingsProvider).value?.customMotion,
      MotionConfig.balanced,
    );

    await tester.tap(find.byTooltip('恢复默认'));
    await tester.pump();
    expect(
      container.read(settingsProvider).value?.performanceMode,
      PerformanceMode.smart,
    );
  });

  testWidgets('系统减少动态效果时提示且动效为零', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: <Override>[
        settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            theme: AppTheme.light(serifBody: false),
            home: const PerformancePage(),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('系统已开启减少动态效果'), findsOneWidget);

    late Duration resolved;
    await tester.pumpWidget(
      AppMotionScope(
        config: MotionConfig.balanced,
        child: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(
            builder: (BuildContext context) {
              resolved = AppMotion.resolve(context, AppMotion.page);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    expect(resolved, Duration.zero);
  });

  testWidgets('关闭页面转场与微交互时时长归零', (WidgetTester tester) async {
    late Duration page;
    late Duration micro;
    await tester.pumpWidget(
      AppMotionScope(
        config: MotionConfig.battery,
        child: Builder(
          builder: (BuildContext context) {
            page = AppMotion.resolve(context, AppMotion.page);
            micro = AppMotion.resolve(context, AppMotion.fast);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(page, Duration.zero);
    expect(micro, Duration.zero);

    await tester.pumpWidget(
      AppMotionScope(
        config: MotionConfig.balanced,
        child: Builder(
          builder: (BuildContext context) {
            page = AppMotion.resolve(context, AppMotion.page);
            micro = AppMotion.resolve(context, AppMotion.fast);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(page, AppMotion.page);
    expect(micro, AppMotion.fast);
  });
}
