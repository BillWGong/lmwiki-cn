/// Android 运行时探针：SQLite 版本、FTS5、unicode61、trigram、事务、
/// 应用沙盒目录与重启持久化。
///
/// 在真机上执行：
/// `flutter test integration_test/sqlite_compat_test.dart -d <deviceId>`
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('SQLite 版本与 FTS5/unicode61 可用', (WidgetTester tester) async {
    final database = sqlite3.openInMemory();
    addTearDown(database.close);
    final version =
        database.select('SELECT sqlite_version() AS v').first['v']! as String;
    // 实际版本写入测试输出，作为报告证据。
    // ignore: avoid_print
    print('ANDROID_SQLITE_VERSION=$version');
    expect(version.split('.').length, 3);

    database.execute(
      "CREATE VIRTUAL TABLE t USING fts5(body, tokenize='unicode61');",
    );
    database.execute("INSERT INTO t(body) VALUES ('多 维 爱 眼 体 操');");
    expect(
      database.select('SELECT body FROM t WHERE t MATCH ?', <Object?>['爱 眼']),
      hasLength(1),
    );
  });

  testWidgets('trigram 分词器可用', (WidgetTester tester) async {
    final database = sqlite3.openInMemory();
    addTearDown(database.close);
    database.execute(
      "CREATE VIRTUAL TABLE t USING fts5(body, tokenize='trigram');",
    );
    database.execute("INSERT INTO t(body) VALUES ('多维爱眼体操 失传媒体');");
    expect(
      database.select('SELECT body FROM t WHERE t MATCH ?', <Object?>['爱眼体']),
      hasLength(1),
    );
  });

  testWidgets('事务回滚可用', (WidgetTester tester) async {
    final database = sqlite3.openInMemory();
    addTearDown(database.close);
    database.execute('CREATE TABLE t(id INTEGER PRIMARY KEY, v TEXT);');
    database.execute('BEGIN;');
    database.execute("INSERT INTO t(v) VALUES ('a');");
    database.execute('ROLLBACK;');
    expect(database.select('SELECT COUNT(*) AS c FROM t').first['c'], 0);
  });

  testWidgets('应用沙盒可写库，重启后数据仍在', (WidgetTester tester) async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, 'compat_probe'));
    if (await directory.exists()) await directory.delete(recursive: true);
    await directory.create(recursive: true);

    final path = p.join(directory.path, 'probe.db');
    final first = LmWikiDatabase.open(path);
    first.replaceIndexSnapshot(<ArticleIndexEntry>[
      ArticleIndexEntry(
        slug: '/kang',
        title: 'KANG虚拟机',
        tags: const <String>['原创'],
        indexedAt: DateTime.utc(2026, 12, 12),
        lastSeenInIndex: DateTime.utc(2026, 12, 12),
      ),
    ], snapshotAt: DateTime.utc(2026, 12, 12));
    expect(File(path).existsSync(), isTrue);
    first.close();

    final reopened = LmWikiDatabase.open(path);
    expect(reopened.version, 2);
    expect(reopened.countIndex(), 1);
    final hits = reopened.raw.select(
      'SELECT rowid FROM search_title WHERE search_title MATCH ?',
      <Object?>['"虚 拟 机"'],
    );
    expect(hits, hasLength(1));
    reopened.close();
    await directory.delete(recursive: true);
  });
}
