/// 数据库单元测试：建表、FTS5、身份合并、缓存与预算。
library;

import 'dart:io';

import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:test/test.dart';

ArticleIndexEntry indexEntry(
  String slug, {
  int? pageId,
  String? title,
  List<String> tags = const <String>['发现', '视频'],
  ContentTier tier = ContentTier.normal,
  DateTime? seenAt,
}) {
  final now = seenAt ?? DateTime.utc(2026, 12, 11, 10);
  return ArticleIndexEntry(
    pageId: pageId,
    slug: slug,
    title: title ?? slug,
    tags: tags,
    tier: tier,
    indexedAt: now,
    lastSeenInIndex: now,
  );
}

ArticleDocument documentFor(String slug,
    {int? pageId,
    String title = '样本',
    String body = '正文',
    DateTime? fetchedAt}) {
  final paragraph =
      ParagraphBlock(inlines: <InlineContent>[TextInline(text: body)]);
  return ArticleDocument(
    pageId: pageId,
    slug: slug,
    url: 'https://lostmedia.wikidot.com$slug',
    title: title,
    tags: const <String>['发现', '视频'],
    blocks: <ContentBlock>[paragraph],
    metadata: ArticleMetadata(
      createdAt: DateTime.utc(2026, 1, 1),
      createdBy: 'alice',
    ),
    fetchedAt: fetchedAt ?? DateTime.utc(2026, 12, 11, 12),
    contentHash: 'hash-$slug',
    plainText: body,
  );
}

void main() {
  late LmWikiDatabase db;

  setUp(() => db = LmWikiDatabase.openInMemory());
  tearDown(() => db.close());

  test('建表与 FTS5 可用', () {
    expect(db.version, 4);
    final diagnostics = db.diagnostics();
    expect(diagnostics['integrity'], 'ok');
    expect(diagnostics['ftsTables'], <String, bool>{
      'search_title': true,
      'search_title_trigram': true,
      'search_body': true,
    });
  });

  test('本地探索按类型/状态/标签筛选并统计，排除受限', () {
    final at = DateTime.utc(2026, 12, 11, 10);
    ArticleIndexEntry entry(
      String slug,
      List<String> tags,
      MediaStatus status,
      MediaType type, {
      ContentTier tier = ContentTier.normal,
    }) =>
        ArticleIndexEntry(
          slug: slug,
          title: slug,
          tags: tags,
          tier: tier,
          primaryStatus: status,
          mediaType: type,
          indexedAt: at,
          lastSeenInIndex: at,
        );
    db.replaceIndexSnapshot(
      <ArticleIndexEntry>[
        entry(
            '/audio', <String>['丢失', '音频'], MediaStatus.lost, MediaType.audio),
        entry('/game', <String>['发现', '游戏'], MediaStatus.found, MediaType.game),
        entry(
          '/restricted',
          <String>['成人内容', '视频'],
          MediaStatus.lost,
          MediaType.video,
          tier: ContentTier.restricted,
        ),
      ],
      snapshotAt: at,
    );

    expect(
      db.browseIndex(mediaType: MediaType.audio).map((e) => e.slug),
      <String>['/audio'],
    );
    expect(
      db.browseIndex(status: MediaStatus.found).map((e) => e.slug),
      <String>['/game'],
    );
    expect(
      db.browseIndex(tag: '丢失').map((e) => e.slug),
      <String>['/audio'],
    );
    expect(db.mediaTypeCounts()['audio'], 1);
    expect(db.statusCounts()['lost'], 1);
    expect(db.tagCounts()['丢失'], 1);
    expect(db.browseIndex(tag: '成人内容'), isEmpty);
  });

  test('索引快照拒绝空数据与明显截断', () {
    db.replaceIndexSnapshot(
      List<ArticleIndexEntry>.generate(10, (int i) => indexEntry('/a$i')),
      snapshotAt: DateTime.utc(2026, 12, 11, 10),
    );
    expect(db.countIndex(), 10);
    expect(
      () => db.replaceIndexSnapshot(const <ArticleIndexEntry>[],
          snapshotAt: DateTime.utc(2026, 12, 11, 11)),
      throwsA(isA<UpstreamStructureChangedError>()),
    );
    expect(
      () => db.replaceIndexSnapshot(
        <ArticleIndexEntry>[indexEntry('/only')],
        snapshotAt: DateTime.utc(2026, 12, 11, 11),
      ),
      throwsA(isA<UpstreamStructureChangedError>()),
    );
    expect(db.countIndex(), 10, reason: '失败不得清空旧索引');
  });

  test('快照缺失条目进入 stale 而不删除', () {
    db.replaceIndexSnapshot(
      <ArticleIndexEntry>[indexEntry('/a'), indexEntry('/b'), indexEntry('/c')],
      snapshotAt: DateTime.utc(2026, 12, 11, 10),
    );
    db.replaceIndexSnapshot(
      <ArticleIndexEntry>[indexEntry('/a'), indexEntry('/b')],
      snapshotAt: DateTime.utc(2026, 12, 11, 11),
    );
    expect(db.findIndexBySlug('/c')!.missCount, 1);
    db.replaceIndexSnapshot(
      <ArticleIndexEntry>[indexEntry('/a'), indexEntry('/b')],
      snapshotAt: DateTime.utc(2026, 12, 11, 12),
    );
    expect(db.findIndexBySlug('/c')!.state, ArticleState.stale);
  });

  test('正文持久化与受限内容拒绝写入', () {
    db.upsertIndexEntry(indexEntry('/doc'));
    final id = db.saveDocument(documentFor('/doc', title: '虚拟机的故事'),
        tier: ContentTier.normal);
    expect(db.loadDocument(articleId: id)!.title, '虚拟机的故事');
    expect(
      () => db.saveDocument(documentFor('/doc'), tier: ContentTier.restricted),
      throwsA(isA<RestrictedContentError>()),
    );
  });

  test('分级变为受限时删除正文与正文索引', () {
    db.upsertIndexEntry(indexEntry('/doc'));
    final id = db.saveDocument(documentFor('/doc', body: '可搜索的正文'),
        tier: ContentTier.normal);
    expect(
        db.raw.select('SELECT COUNT(*) AS c FROM search_body').first['c'], 1);
    db.applyRestriction(
        id,
        const TierDecision(
            tier: ContentTier.restricted, reasons: <String>['adult']));
    expect(db.loadDocument(articleId: id), isNull);
    expect(
        db.raw.select('SELECT COUNT(*) AS c FROM search_body').first['c'], 0);
    expect(db.findIndexBySlug('/doc')!.tier, ContentTier.restricted);
  });

  test('缓存淘汰按抓取时间且保留收藏', () {
    final keep = db.saveDocument(
        documentFor('/keep', fetchedAt: DateTime.utc(2026, 12, 1)),
        tier: ContentTier.normal);
    final older = db.saveDocument(
        documentFor('/older', fetchedAt: DateTime.utc(2026, 12, 2)),
        tier: ContentTier.normal);
    final newest = db.saveDocument(
        documentFor('/newest', fetchedAt: DateTime.utc(2026, 12, 3)),
        tier: ContentTier.normal);
    db.addBookmark(keep, note: '留着');

    expect(db.evictDocuments(maxDocuments: 1), 2);
    expect(db.hasDocument(keep), isTrue, reason: '收藏词正文豁免');
    expect(db.hasDocument(older), isFalse);
    expect(db.hasDocument(newest), isFalse);
    expect(db.countDocuments(), 1);
    expect(
        db.raw.select('SELECT COUNT(*) AS c FROM search_body').first['c'], 1);
    expect(db.listBookmarks().single.articleId, keep);
    expect(db.findIndexBySlug('/older'), isNotNull, reason: '索引不受影响');
    expect(db.evictDocuments(maxDocuments: 5), 0);
  });

  test('VACUUM 回收删除后的空间且保留索引', () {
    final id = db.saveDocument(documentFor('/space', body: '待清理的正文'),
        tier: ContentTier.normal);
    expect(db.hasDocument(id), isTrue);

    expect(db.evictDocuments(maxDocuments: 0), 1);
    final size = db.vacuum();

    expect(size, greaterThan(0));
    expect(db.countDocuments(), 0);
    expect(db.findIndexBySlug('/space'), isNotNull, reason: '索引不受清理影响');
  });

  test('pageId 回填触发合并：迁移收藏与历史', () {
    final first =
        db.upsertIndexEntry(indexEntry('/old', pageId: 42, title: '旧标题'));
    final second = db.upsertIndexEntry(indexEntry('/new', title: '新标题'));
    db.addBookmark(first, note: '备注');
    db.recordRead(first);
    db.addBookmark(second);

    db.backfillPageId('/new', 42);

    expect(db.countIndex(), 1);
    final merged = db.findIndexBySlug('/new');
    expect(merged, isNotNull);
    expect(merged!.pageId, 42);
    final bookmarks = db.listBookmarks();
    expect(bookmarks.length, 1, reason: '两条收藏合并为一条');
    expect(bookmarks.first.note, '备注');
    expect(db.listHistory().length, 1);
    expect(db.listMergeLog().single.reason, 'page_id_backfill_conflict');
  });

  test('合并重复执行保持幂等', () {
    final first = db.upsertIndexEntry(indexEntry('/old', pageId: 7));
    final second = db.upsertIndexEntry(indexEntry('/new', pageId: 7));
    db.mergeArticles(
        fromArticleId: first, intoArticleId: second, reason: 'test');
    expect(db.countIndex(), 1);
    db.mergeArticles(
        fromArticleId: first, intoArticleId: second, reason: 'test');
    expect(db.countIndex(), 1);
  });

  test('收藏独立于正文删除', () {
    db.upsertIndexEntry(indexEntry('/doc'));
    final id = db.saveDocument(documentFor('/doc'), tier: ContentTier.normal);
    db.addBookmark(id, note: '留着');
    db.deleteDocument(id);
    expect(db.loadDocument(articleId: id), isNull);
    expect(db.listBookmarks().single.note, '留着');
  });

  test('数据库关闭重开后数据与 schema 保留', () async {
    final dir = await Directory.systemTemp.createTemp('lmwiki_db_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/lmwiki.db';
    final first = LmWikiDatabase.open(path);
    first.upsertIndexEntry(indexEntry('/persist'));
    final id = first.saveDocument(documentFor('/persist', body: '重启后仍可读'),
        tier: ContentTier.normal);
    first.addBookmark(id, note: '持久化');
    first.close();

    final reopened = LmWikiDatabase.open(path);
    addTearDown(reopened.close);
    expect(reopened.version, 4);
    expect(reopened.countIndex(), 1);
    expect(reopened.loadDocument(slug: '/persist')!.plainText, '重启后仍可读');
    expect(reopened.listBookmarks().single.note, '持久化');
  });

  test('预算跨重启延续且不能绕过', () async {
    final dir = await Directory.systemTemp.createTemp('lmwiki_budget_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/lmwiki.db';
    final first = LmWikiDatabase.open(path);
    expect(first.consumeBudget('2026-12-11', 3), isTrue);
    expect(first.consumeBudget('2026-12-11', 3), isTrue);
    first.close();

    final reopened = LmWikiDatabase.open(path);
    addTearDown(reopened.close);
    expect(reopened.budgetUsed('2026-12-11'), 2);
    expect(reopened.consumeBudget('2026-12-11', 3), isTrue);
    // 第 4 次被拒绝时没有发出请求，因此不计费（SYNC_SPEC 5.1）。
    expect(reopened.consumeBudget('2026-12-11', 3), isFalse);
    expect(reopened.budgetUsed('2026-12-11'), 3);
  });
}
