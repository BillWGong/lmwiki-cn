/// 搜索索引回归：FTS5 内容表命名与 v1→v2 迁移。
///
/// 背景：v1 的内容表叫 `search_title_content` / `search_body_content`，
/// 与 FTS5 影子表同名。在系统 SQLite（3.54）上写入会被拒绝：
/// `table search_title_content may not be modified`。
/// v2 改名为 `*_source`，并在迁移后重建派生索引。
library;

import 'dart:io';

import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:test/test.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('lmwiki_search_mig');
  });

  tearDown(() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('正文写入与检索不受 FTS5 影子表命名影响', () {
    final path = '${directory.path}/body.db';
    final database = LmWikiDatabase.open(path);
    final document = ArticleDocument(
      slug: '/duowei',
      url: 'https://lostmedia.wikidot.com/duowei',
      title: '多维爱眼体操',
      blocks: <ContentBlock>[
        ParagraphBlock(
            inlines: <InlineContent>[TextInline(text: '多维爱眼体操是眼保健操。')]),
      ],
      metadata: ArticleMetadata.empty(),
      fetchedAt: DateTime.utc(2026, 12, 11),
      contentHash: 'hash-duowei',
      plainText: '多维爱眼体操是眼保健操',
    );
    database.saveDocument(document, tier: ContentTier.normal);

    final bodyHits = database.raw.select(
      'SELECT rowid FROM search_body WHERE search_body MATCH ?',
      <Object?>['"爱 眼"'],
    );
    expect(bodyHits, hasLength(1));

    final titleHits = database.raw.select(
      'SELECT rowid FROM search_title WHERE search_title MATCH ?',
      <Object?>['"多 维"'],
    );
    expect(titleHits, hasLength(1));
    database.close();
  });

  test('v1 数据库升级到当前版本后自动重建搜索索引', () {
    final path = '${directory.path}/legacy.db';
    final database = LmWikiDatabase.open(path);
    final articleId = database.upsertIndexEntry(
      ArticleIndexEntry(
        slug: '/kang',
        title: 'KANG虚拟机',
        tags: const <String>['原创', '应用'],
        indexedAt: DateTime.utc(2026, 12, 11),
        lastSeenInIndex: DateTime.utc(2026, 12, 11),
      ),
    );
    // 模拟 v1：删掉 v2 的搜索表并把版本降回 1。
    for (final table in <String>[
      'search_title',
      'search_title_trigram',
      'search_body',
      'search_title_source',
      'search_body_source',
    ]) {
      database.raw.execute('DROP TABLE IF EXISTS $table');
    }
    database.raw.userVersion = 1;
    database.close();
    expect(articleId, greaterThan(0));

    final upgraded = LmWikiDatabase.open(path);
    expect(upgraded.version, 3);
    final columns = upgraded.raw
        .select('PRAGMA table_info(article_document)')
        .map((row) => row['name'])
        .toSet();
    expect(columns, contains('needs_revalidate'));
    final hits = upgraded.raw.select(
      'SELECT rowid FROM search_title WHERE search_title MATCH ?',
      <Object?>['"虚 拟 机"'],
    );
    expect(hits, hasLength(1));
    expect(hits.first['rowid'], articleId);
    upgraded.close();
  });
}
