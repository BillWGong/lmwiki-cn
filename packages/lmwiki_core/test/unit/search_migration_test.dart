/// 搜索索引回归：FTS5 内容表命名与 v1→v2 迁移。
///
/// 背景：v1 的内容表叫 `search_title_content` / `search_body_content`，
/// 与 FTS5 影子表同名。在系统 SQLite（3.54）上写入会被拒绝：
/// `table search_title_content may not be modified`。
/// v2 改名为 `*_source`，并在迁移后重建派生索引。
library;

import 'dart:io';

import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;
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
    expect(upgraded.version, 4);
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

  test('v3 数据库升级到 v4：重建搜索索引并保留收藏、历史与正文缓存', () {
    final path = '${directory.path}/v3-legacy.db';
    final now = DateTime.utc(2026, 12, 19, 8);
    final database = LmWikiDatabase.open(path);
    const policy = ContentPolicy();
    const mapper = TagMapper();

    ArticleIndexEntry entry(String slug, String title, List<String> tags) {
      final decision = policy.evaluate(tags);
      final mapping = mapper.map(tags);
      return ArticleIndexEntry(
        slug: slug,
        title: title,
        tags: tags,
        primaryStatus: mapping.primaryStatus,
        sourceStatus: mapping.sourceStatus,
        existenceStatus: mapping.existenceStatus,
        mediaType: mapping.mediaType,
        tier: decision.tier,
        indexedAt: now,
        lastSeenInIndex: now,
      );
    }

    final targetId = database.upsertIndexEntry(entry(
      '/liyuace-zao-qi-shi-pin',
      '鲤鱼Ace早期视频（部分发现的游戏和生活系列视频；2015-2017年）',
      <String>['cn', '我的世界', '血腥内容', '视频', '部分发现'],
    ));
    final vnId = database.upsertIndexEntry(entry(
      '/be-bang',
      'Bẽ bàng（部分发现的越南剧情片；1961年）',
      <String>['vn', '电影', '部分发现'],
    ));
    database.upsertIndexEntry(entry(
      '/yuxiaobaigouliaotian',
      'Trò chuyện với chú chó trắng（部分发现的VTV《躲猫猫！》节目越南语译制版；2004年）',
      <String>['jp', 'vn', '部分发现', '音频'],
    ));
    database.saveDocument(
      ArticleDocument(
        slug: '/be-bang',
        url: 'https://lostmedia.wikidot.com/be-bang',
        title: 'Bẽ bàng（部分发现的越南剧情片；1961年）',
        tags: const <String>['vn', '电影', '部分发现'],
        blocks: const <ContentBlock>[],
        metadata: ArticleMetadata.empty(),
        fetchedAt: now,
        contentHash: 'hash-be-bang',
        plainText: 'Bẽ bàng là phim Việt Nam.',
      ),
      tier: ContentTier.normal,
    );
    database.addBookmark(targetId, note: '保留的用户收藏');
    database.addBookmark(vnId);
    database.recordRead(vnId);
    database.close();

    // 模拟 v3 旧库：把搜索内容表与 FTS 换成旧的分词结果（带变音符字母被拆碎）。
    final raw = sqlite.sqlite3.open(path);
    String oldSegment(String text) {
      final out = StringBuffer();
      final token = StringBuffer();
      void flush() {
        if (token.isEmpty) return;
        out.write(token.toString().toLowerCase());
        out.write(' ');
        token.clear();
      }

      for (final rune in text.runes) {
        final cjk = (rune >= 0x4E00 && rune <= 0x9FFF) ||
            (rune >= 0x3400 && rune <= 0x4DBF) ||
            (rune >= 0x3040 && rune <= 0x30FF);
        final ascii = (rune >= 0x30 && rune <= 0x39) ||
            (rune >= 0x41 && rune <= 0x5A) ||
            (rune >= 0x61 && rune <= 0x7A) ||
            rune == 0x5F;
        if (cjk) {
          flush();
          out.write(String.fromCharCode(rune));
          out.write(' ');
        } else if (ascii) {
          token.writeCharCode(rune);
        } else {
          flush();
        }
      }
      flush();
      return out.toString().trim();
    }

    final vnTitle = 'Bẽ bàng（部分发现的越南剧情片；1961年）';
    raw.execute(
      'UPDATE search_title_source SET title = ? WHERE id = ?',
      <Object?>[oldSegment(vnTitle), vnId],
    );
    raw.execute("INSERT INTO search_title(search_title) VALUES('rebuild')");
    raw.execute(
        "INSERT INTO search_title_trigram(search_title_trigram) VALUES('rebuild')");
    raw.execute(
      'UPDATE search_body_source SET body = ? WHERE id = ?',
      <Object?>[oldSegment('Bẽ bàng là phim Việt Nam.'), vnId],
    );
    raw.execute("INSERT INTO search_body(search_body) VALUES('rebuild')");
    raw.execute('PRAGMA user_version = 3');
    final oldSource = raw.select(
      'SELECT title FROM search_title_source WHERE id = ?',
      <Object?>[vnId],
    ).first['title']! as String;
    expect(oldSource, isNot(contains('bẽ')));
    raw.close();

    final upgraded = LmWikiDatabase.open(path);
    expect(upgraded.version, 4);
    // 用户数据逐项保留。
    expect(upgraded.countDocuments(), 1);
    expect(upgraded.listBookmarks(), hasLength(2));
    expect(
      upgraded.listBookmarks().any((Bookmark b) => b.note == '保留的用户收藏'),
      isTrue,
    );
    expect(upgraded.listHistory(), hasLength(1));
    final cached = upgraded.loadDocument(slug: '/be-bang');
    expect(cached, isNotNull);
    expect(cached!.plainText, 'Bẽ bàng là phim Việt Nam.');

    // 派生索引已按新分词重建：带/不带变音符与受限正式词条都可命中。
    final search = SearchService(upgraded);
    for (final query in <String>['Bẽ bàng', 'be bang', 'bàng']) {
      expect(
        search.search(SearchQuery(text: query)).hits.map((SearchHit h) => h.slug),
        contains('/be-bang'),
        reason: 'query=$query',
      );
    }
    // slug 无法帮助的越南语去变音符查询，必须依赖 remove_diacritics 2 的 FTS。
    expect(
      search
          .search(const SearchQuery(text: 'tro chuyen voi chu cho trang'))
          .hits
          .map((SearchHit h) => h.slug),
      contains('/yuxiaobaigouliaotian'),
    );
    final target = search.search(const SearchQuery(text: '鲤鱼'));
    expect(target.hits.single.slug, '/liyuace-zao-qi-shi-pin');
    expect(target.hits.single.restricted, isTrue);
    expect(target.hits.single.snippet, isNull);
    final newSource = upgraded.raw.select(
      'SELECT title FROM search_title_source WHERE id = ?',
      <Object?>[vnId],
    ).first['title']! as String;
    expect(newSource, contains('bẽ bàng'));
    upgraded.close();
  });
}
