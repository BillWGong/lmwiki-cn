/// 真机端到端流程（不联网）：初始化 → 搜索 → 阅读 → 收藏 → 重启保留。
///
/// `flutter test integration_test/app_flow_test.dart -d <deviceId>`
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lmwiki_app/app/app.dart';
import 'package:lmwiki_app/bootstrap/app_bootstrap.dart';
import 'package:lmwiki_app/bootstrap/app_environment.dart';
import 'package:lmwiki_app/bootstrap/app_providers.dart';
import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../test/support/test_env.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late AppEnvironment environment;

  setUp(() async {
    await AppBootstrap.shutdown();
    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, 'itest'));
    if (await directory.exists()) await directory.delete(recursive: true);
    await directory.create(recursive: true);
    environment = AppEnvironment(
      dataDirectory: directory,
      transportFactory: FailingTransport.new,
    );
    servicesSeed(environment);
  });

  tearDown(() async {
    await AppBootstrap.shutdown();
  });

  testWidgets('首次启动 → 搜索 → 阅读 → 收藏 → 重启保留', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appEnvironmentProvider.overrideWithValue(environment),
        ],
        child: const LmWikiApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    // 首页展示真实计数。
    expect(find.text('本地资料库'), findsOneWidget);
    expect(find.text('2'), findsWidgets);

    await tester.tap(find.text('探索'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField), '爱眼');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('多维爱眼体操'), findsOneWidget);

    await tester.tap(find.text('多维爱眼体操'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('这是一段真实的正文'), findsOneWidget);
    expect(find.text('来源与授权'), findsOneWidget);

    // 收藏。
    await tester.tap(find.byIcon(Icons.star_border).first);
    await tester.pump(const Duration(milliseconds: 400));

    // 模拟进程重启：卸载界面并释放全局实例，再用同一目录重启。
    await tester.pumpWidget(const SizedBox.shrink());
    await AppBootstrap.shutdown();
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appEnvironmentProvider.overrideWithValue(environment),
        ],
        child: const LmWikiApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('收藏'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('多维爱眼体操'), findsOneWidget);
  });
}

/// 预置两条索引与一篇正文，避免真机测试发起真实网络请求。
void servicesSeed(AppEnvironment environment) {
  final database = LmWikiDatabase.open(environment.databasePath);
  database.replaceIndexSnapshot(<ArticleIndexEntry>[
    sampleEntry(slug: '/kang', title: 'KANG虚拟机', tags: <String>['原创', '应用']),
    sampleEntry(slug: '/duowei', title: '多维爱眼体操', tags: <String>['原创', '图像']),
  ], snapshotAt: DateTime.utc(2026, 12, 12));
  database.saveDocument(
    sampleDocument(slug: '/duowei', title: '多维爱眼体操'),
    tier: ContentTier.normal,
  );
  database.close();
}
