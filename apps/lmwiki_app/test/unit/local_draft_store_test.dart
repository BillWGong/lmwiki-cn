/// 本地编辑草稿存储（Phase 5.1）。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/features/editor/local_draft_store.dart';

void main() {
  late Directory dir;
  late LocalDraftStore store;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('lmwiki_drafts');
    store = LocalDraftStore(File('${dir.path}/edit_drafts.json'));
  });

  tearDown(() => dir.deleteSync(recursive: true));

  test('保存后可按 slug 恢复，且时间保留为 UTC', () async {
    final savedAt = DateTime.utc(2026, 12, 12, 9, 30);
    store.save(
      LocalDraft(
        slug: '/phigros',
        title: 'Phigros',
        source: '+ 标题\n正文',
        savedAt: savedAt,
      ),
    );

    final restored = store.load('/phigros');
    expect(restored, isNotNull);
    expect(restored!.source, '+ 标题\n正文');
    expect(restored.title, 'Phigros');
    expect(restored.savedAt, savedAt);
  });

  test('删除只影响指定草稿', () async {
    store.save(
      LocalDraft(
        slug: '/a',
        title: 'A',
        source: 'a',
        savedAt: DateTime.utc(2026),
      ),
    );
    store.save(
      LocalDraft(
        slug: '/b',
        title: 'B',
        source: 'b',
        savedAt: DateTime.utc(2026),
      ),
    );
    store.delete('/a');
    expect(store.load('/a'), isNull);
    expect(store.load('/b'), isNotNull);
  });

  test('损坏的草稿文件不会导致崩溃', () async {
    await store.file.parent.create(recursive: true);
    await store.file.writeAsString('not json');
    expect(store.load('/x'), isNull);
  });
}
