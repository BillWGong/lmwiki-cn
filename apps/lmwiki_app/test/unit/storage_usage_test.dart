/// 存储占用分类（Phase 5.4.3）：只统计可测量的应用私有目录。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/core/storage_usage.dart';
import 'package:path/path.dart' as p;

void main() {
  test('按文件归属统计数据库、草稿、设置与其他数据', () async {
    final dir = await Directory.systemTemp.createTemp('lmwiki-storage-test');
    addTearDown(() async {
      if (dir.existsSync()) await dir.delete(recursive: true);
    });
    File(p.join(dir.path, 'lmwiki.db')).writeAsBytesSync(List<int>.filled(1000, 0));
    File(
      p.join(dir.path, 'lmwiki.db-wal'),
    ).writeAsBytesSync(List<int>.filled(200, 0));
    File(
      p.join(dir.path, 'edit_drafts.json'),
    ).writeAsBytesSync(List<int>.filled(300, 0));
    File(
      p.join(dir.path, 'settings.json'),
    ).writeAsBytesSync(List<int>.filled(50, 0));
    File(
      p.join(dir.path, 'unknown.bin'),
    ).writeAsBytesSync(List<int>.filled(400, 0));

    final usage = await readStorageUsage(
      dataDirectory: dir,
      databasePath: p.join(dir.path, 'lmwiki.db'),
      articleCacheBytes: 700,
    );
    expect(usage.databaseBytes, 1200);
    expect(usage.draftBytes, 300);
    expect(usage.settingsBytes, 50);
    expect(usage.articleCacheBytes, 700);
    expect(usage.otherBytes, 400);
    expect(usage.webViewBytes, 0);
    expect(usage.totalBytes, greaterThanOrEqualTo(1950));
  });

  test('目录不存在时返回 0，不抛异常', () async {
    final missing = Directory(
      p.join(Directory.systemTemp.path, 'lmwiki-missing-${DateTime.now().microsecondsSinceEpoch}'),
    );
    final usage = await readStorageUsage(
      dataDirectory: missing,
      databasePath: p.join(missing.path, 'lmwiki.db'),
      articleCacheBytes: 0,
    );
    expect(usage.totalBytes, 0);
    expect(usage.databaseBytes, 0);
  });
}
