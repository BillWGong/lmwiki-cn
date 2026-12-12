/// 标签组合筛选：同一维度内 OR，不同维度之间 AND（`SEARCH_SPEC` 第 7 节）。
library;

import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:test/test.dart';

final DateTime _now = DateTime.utc(2026, 12, 12);

ArticleIndexEntry _entry(String slug, String title, List<String> tags) =>
    ArticleIndexEntry(
      slug: slug,
      title: title,
      tags: tags,
      tier: ContentTier.normal,
      indexedAt: _now,
      lastSeenInIndex: _now,
    );

void main() {
  late LmWikiDatabase db;
  late SearchService search;

  setUp(() {
    db = LmWikiDatabase.openInMemory();
    search = SearchService(db);
    db.upsertIndexEntry(
        _entry('/audio-lost', '测试音频词条', <String>['丢失', '音频', 'cn']));
    db.upsertIndexEntry(
        _entry('/game-lost', '测试游戏词条', <String>['丢失', '游戏', 'jp']));
    db.upsertIndexEntry(_entry('/audio-found', '测试音频发现', <String>['发现', '音频']));
  });

  tearDown(() => db.close());

  test('同一维度多选为 OR：丢失 + 发现 都能命中', () {
    final results = search.search(
      const SearchQuery(text: '测试', tags: <String>['丢失', '发现']),
    );
    expect(results.hits.map((SearchHit hit) => hit.slug).toSet(),
        <String>{'/audio-lost', '/game-lost', '/audio-found'});
  });

  test('同一媒体维度多选为 OR：音频 + 游戏', () {
    final results = search.search(
      const SearchQuery(text: '测试', tags: <String>['音频', '游戏']),
    );
    expect(
      results.hits.map((SearchHit hit) => hit.slug).toSet(),
      <String>{'/audio-lost', '/game-lost', '/audio-found'},
    );
  });

  test('跨维度仍为 AND：丢失 + 音频 只命中同时具备两者的词条', () {
    final results = search.search(
      const SearchQuery(text: '测试', tags: <String>['丢失', '音频']),
    );
    expect(
        results.hits.map((SearchHit hit) => hit.slug), <String>['/audio-lost']);
  });

  test('同维度 OR 与跨维度 AND 组合：状态(丢失|发现) 且 媒体=音频', () {
    final results = search.search(
      const SearchQuery(
        text: '测试',
        tags: <String>['丢失', '发现', '音频'],
      ),
    );
    expect(
      results.hits.map((SearchHit hit) => hit.slug).toSet(),
      <String>{'/audio-lost', '/audio-found'},
    );
  });

  test('不输入关键词时也能按标签浏览同类词条', () {
    final results = search.search(
      const SearchQuery(text: '', tags: <String>['音频']),
    );
    expect(
      results.hits.map((SearchHit hit) => hit.slug).toSet(),
      <String>{'/audio-lost', '/audio-found'},
    );
  });

  test('既没有关键词也没有标签时仍视为无效查询', () {
    expect(
      () => search.search(const SearchQuery(text: '')),
      throwsA(isA<InvalidInputError>()),
    );
  });
}
