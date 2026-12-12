/// 搜索输入防抖与竞争防护。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/app/app.dart';
import 'package:lmwiki_app/bootstrap/app_bootstrap.dart';
import 'package:lmwiki_app/bootstrap/app_providers.dart';
import 'package:lmwiki_app/core/perf_trace.dart';
import 'package:lmwiki_app/features/explore/search_controller.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../support/memory_settings_store.dart';
import '../support/test_env.dart';
import '../support/ui.dart';

void main() {
  setUp(() async {
    await AppBootstrap.shutdown();
  });

  tearDown(() async {
    await AppBootstrap.shutdown();
  });

  testWidgets('连续输入只发起一次查询', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final environment = createTestEnvironment(
      index: <ArticleIndexEntry>[sampleEntry(slug: '/duowei', title: '多维爱眼体操')],
      documents: <ArticleDocument>[
        sampleDocument(slug: '/duowei', title: '多维爱眼体操'),
      ],
    );
    final trace = PerfTrace.disabled();
    final container = ProviderContainer(
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(environment),
        settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
        perfTraceProvider.overrideWithValue(trace),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const LmWikiApp()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tapNav(tester, '探索');
    for (final text in <String>['多', '多维', '多维爱', '多维爱眼']) {
      await tester.enterText(find.byType(TextField), text);
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(trace.samples['search']?.count, 1);
    expect(find.text('找到 1 条'), findsOneWidget);
    expect(container.read(searchProvider).value?.query, '多维爱眼');
  });

  test('销毁后不再执行挂起的防抖查询', () async {
    final environment = createTestEnvironment(
      index: <ArticleIndexEntry>[sampleEntry(slug: '/duowei', title: '多维爱眼体操')],
    );
    final trace = PerfTrace.disabled();
    final container = ProviderContainer(
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(environment),
        perfTraceProvider.overrideWithValue(trace),
      ],
    );
    await container.read(searchProvider.future);
    container.read(searchProvider.notifier).onQueryChanged('爱眼');
    container.dispose();

    await Future<void>.delayed(const Duration(milliseconds: 450));
    // 定时器随 provider 一起取消：没有查询、也没有写入已销毁的状态。
    expect(trace.samples['search'], isNull);
  });
}
