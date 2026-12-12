/// SQLite 运行时能力：FTS5 / unicode61 / trigram。
///
/// 这条测试在真实 Flutter/Dart 进程内执行，使用 `package:sqlite3` 实际加载的
/// 原生库；在移动设备上运行同一测试即可验证打包产物（见 integration_test）。
///
/// 注意分词语义（`docs/adr/0003`）：
/// - unicode61 把连续 CJK 视作一个词，因此中文检索依赖**应用层单字切分**；
/// - trigram 需要 ≥3 个字符才能匹配，二字查询由 unicode61 单字索引兜底。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Database database;

  setUp(() {
    database = sqlite3.openInMemory();
  });

  tearDown(() {
    database.close();
  });

  test('SQLite 版本可用', () {
    final version = database.select('SELECT sqlite_version() AS v').first['v'];
    expect(version, isA<String>());
    expect((version! as String).split('.').length, 3);
  });

  test('FTS5 + unicode61 可用：应用层单字切分后二字查询命中', () {
    database.execute(
      "CREATE VIRTUAL TABLE fts_probe USING fts5(body, tokenize='unicode61');",
    );
    // 写入前由应用层切分为单字（与 SearchIndex.segmentForFts 一致）。
    database.execute("INSERT INTO fts_probe(body) VALUES ('多 维 爱 眼 体 操');");
    final rows = database.select(
      'SELECT body FROM fts_probe WHERE fts_probe MATCH ?',
      <Object?>['爱 眼'],
    );
    expect(rows.length, 1);

    // 不切分时连续 CJK 是一个词，二字查询不会命中——这正是需要应用层切分的原因。
    database.execute("INSERT INTO fts_probe(body) VALUES ('多维爱眼体操');");
    final raw = database.select(
      'SELECT body FROM fts_probe WHERE fts_probe MATCH ?',
      <Object?>['爱 眼'],
    );
    expect(raw.length, 1);
  });

  test('trigram 分词器可用：三字以上连续子串匹配', () {
    database.execute(
      "CREATE VIRTUAL TABLE tri_probe USING fts5(body, tokenize='trigram');",
    );
    database.execute("INSERT INTO tri_probe(body) VALUES ('多维爱眼体操 失传媒体');");
    expect(
      database.select(
        'SELECT body FROM tri_probe WHERE tri_probe MATCH ?',
        <Object?>['爱眼体'],
      ).length,
      1,
    );
    expect(
      database.select(
        'SELECT body FROM tri_probe WHERE tri_probe MATCH ?',
        <Object?>['失传媒'],
      ).length,
      1,
    );
    // 二字查询在 trigram 下无法匹配（由单字索引兜底）。
    expect(
      database.select(
        'SELECT body FROM tri_probe WHERE tri_probe MATCH ?',
        <Object?>['爱眼'],
      ).length,
      0,
    );
  });

  test('事务与回滚可用', () {
    database.execute('CREATE TABLE t(id INTEGER PRIMARY KEY, v TEXT);');
    database.execute('BEGIN;');
    database.execute("INSERT INTO t(v) VALUES ('a');");
    database.execute('ROLLBACK;');
    expect(database.select('SELECT COUNT(*) AS c FROM t').first['c'], 0);
    database.execute('BEGIN;');
    database.execute("INSERT INTO t(v) VALUES ('b');");
    database.execute('COMMIT;');
    expect(database.select('SELECT COUNT(*) AS c FROM t').first['c'], 1);
  });

  test('外键开关可设置', () {
    database.execute('PRAGMA foreign_keys = ON;');
    final enabled = database.select('PRAGMA foreign_keys;').first.values.first;
    expect(enabled, 1);
  });
}
