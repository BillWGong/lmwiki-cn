/// Android 系统返回：详情页逐级返回，根 Tab 不拦截。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/app/app.dart';
import 'package:lmwiki_app/bootstrap/app_bootstrap.dart';
import 'package:lmwiki_app/bootstrap/app_providers.dart';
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

  testWidgets('系统返回从词条回到搜索结果，根层级不拦截', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final environment = createTestEnvironment(
      index: <ArticleIndexEntry>[sampleEntry(slug: '/duowei', title: '多维爱眼体操')],
      documents: <ArticleDocument>[
        sampleDocument(slug: '/duowei', title: '多维爱眼体操'),
      ],
    );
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

    await tapNav(tester, '探索');
    await tester.enterText(find.byType(TextField), '爱眼');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    await tester.tap(find.text('多维爱眼体操'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('来源与授权'), findsOneWidget);

    // 与 Android 返回键走同一条路径（WidgetsBinding.handlePopRoute）。
    final popped = await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(popped, isTrue);
    expect(find.text('来源与授权'), findsNothing);
    expect(find.text('找到 1 条'), findsOneWidget);

    // 已在根 Tab：EXIT-01 先确认再退出，取消后仍停留在原页面。
    final rootPopped = await tester.binding.handlePopRoute();
    await tester.pump();
    expect(rootPopped, isTrue);
    expect(find.text('退出应用？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pump();
    expect(find.text('退出应用？'), findsNothing);
    expect(find.text('找到 1 条'), findsOneWidget);
  });
}
