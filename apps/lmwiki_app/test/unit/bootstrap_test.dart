/// 初始化编排：幂等、单实例、失败可重试、重启后数据仍在。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/bootstrap/app_bootstrap.dart';
import 'package:lmwiki_app/bootstrap/app_environment.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../support/test_env.dart';

void main() {
  setUp(() async {
    await AppBootstrap.shutdown();
  });

  tearDown(() async {
    await AppBootstrap.shutdown();
  });

  test('并发调用只真正初始化一次', () async {
    final before = AppBootstrap.startCount;
    final environment = createTestEnvironment();
    final results = await Future.wait(<Future<dynamic>>[
      AppBootstrap.ensureStarted(environment),
      AppBootstrap.ensureStarted(environment),
      AppBootstrap.ensureStarted(environment),
    ]);
    expect(identical(results[0], results[1]), isTrue);
    expect(identical(results[1], results[2]), isTrue);
    expect(AppBootstrap.startCount, before + 1);
    expect(AppBootstrap.isStarted, isTrue);
  });

  test('数据库建在应用私有目录内，并可用 FTS 查询', () async {
    final environment = createTestEnvironment();
    final services = await AppBootstrap.ensureStarted(environment);
    expect(File(environment.databasePath).existsSync(), isTrue);
    expect(
      environment.databasePath.startsWith(environment.dataDirectory.path),
      isTrue,
    );
    // 通过正式仓库写入索引并搜索，验证 FTS 索引在应用进程内可用。
    services.database.replaceIndexSnapshot(<ArticleIndexEntry>[
      sampleEntry(slug: '/kang', title: 'KANG虚拟机'),
      sampleEntry(slug: '/duowei', title: '多维爱眼体操'),
    ], snapshotAt: DateTime.utc(2026, 12, 11));
    final results = await services.repository.search(SearchQuery(text: '爱眼'));
    expect(results.hits.single.title, '多维爱眼体操');
  });

  test('释放后重新启动，数据保持', () async {
    final environment = createTestEnvironment();
    final before = AppBootstrap.startCount;
    final first = await AppBootstrap.ensureStarted(environment);
    first.database.replaceIndexSnapshot(<ArticleIndexEntry>[
      sampleEntry(slug: '/kang', title: 'KANG虚拟机'),
    ], snapshotAt: DateTime.utc(2026, 12, 11));
    await AppBootstrap.shutdown();

    final second = await AppBootstrap.ensureStarted(environment);
    expect(second.repository.stats()['articles'], 1);
    expect(identical(first, second), isFalse);
    expect(AppBootstrap.startCount, before + 2);
  });

  test('初始化失败后可以重试成功', () async {
    final blockingFile = File(
      '${Directory.systemTemp.createTempSync('lmwiki_blocked').path}/blocked',
    );
    await blockingFile.writeAsString('x');
    final broken = AppEnvironment(
      dataDirectory: Directory('${blockingFile.path}/nested'),
      transportFactory: FailingTransport.new,
    );
    await expectLater(AppBootstrap.ensureStarted(broken), throwsA(anything));
    expect(AppBootstrap.isStarted, isFalse);

    final healthy = createTestEnvironment();
    final services = await AppBootstrap.ensureStarted(healthy);
    expect(services.isDisposed, isFalse);
    expect(AppBootstrap.isStarted, isTrue);
  });

  test('dispose 幂等', () async {
    final environment = createTestEnvironment();
    final services = await AppBootstrap.ensureStarted(environment);
    services.dispose();
    services.dispose();
    expect(services.isDisposed, isTrue);
  });
}
