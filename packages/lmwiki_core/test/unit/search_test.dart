/// 搜索引擎测试：三个索引、中文单字切分、分层排序、标签筛选与安全边界。
///
/// 语料是合成数据，但标题与标签刻意复刻 Phase 0 的 15 条基准查询
/// （`research/reports/05_search_bench.json`）所对应的真实词条形态；
/// 数量断言只针对本测试插入的合成语料，不代表线上 1315 条。
library;

import 'dart:convert';
import 'dart:io';

import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:test/test.dart';

final DateTime _now = DateTime.utc(2026, 12, 11, 8);

ArticleIndexEntry _entry(
  String slug,
  String title, {
  List<String> tags = const <String>['发现'],
  ContentTier tier = ContentTier.normal,
  int? pageId,
  DateTime? lastModified,
}) =>
    ArticleIndexEntry(
      slug: slug,
      title: title,
      tags: tags,
      tier: tier,
      pageId: pageId,
      lastModifiedHint: lastModified,
      indexedAt: _now,
      lastSeenInIndex: _now,
    );

ArticleDocument _document(
  String slug, {
  String? title,
  List<String> tags = const <String>['发现'],
  String? plainText,
}) =>
    ArticleDocument(
      slug: slug,
      url: 'https://lostmedia.wikidot.com$slug',
      title: title,
      tags: tags,
      blocks: const <ContentBlock>[],
      metadata: ArticleMetadata.empty(),
      fetchedAt: _now,
      contentHash: 'hash-$slug',
      plainText: plainText,
    );

void main() {
  late LmWikiDatabase db;
  late SearchService search;

  setUp(() {
    db = LmWikiDatabase.openInMemory();
    search = SearchService(db);

    void add(String slug, String title,
        {List<String> tags = const <String>['发现']}) {
      db.upsertIndexEntry(_entry(slug, title, tags: tags));
    }

    // Phase 0 基准查询对应的词条。
    add('/kang-xu-ni-ji', 'KANG虚拟机（发现的中国安卓端PC模拟器应用）',
        tags: <String>['发现', '应用', 'cn']);
    add('/duo-wei-ai-yan-ti-cao', '多维爱眼体操（部分发现的体操配乐）',
        tags: <String>['部分发现', '音频']);
    add('/thecreepyeye-gif', 'TheCreepyEye.gif（丢失的动画）',
        tags: <String>['丢失', '动画']);
    add('/phigros', 'Phigros（发现的音乐游戏）', tags: <String>['发现', '游戏']);
    add('/9-11', '9·11（丢失的动画）', tags: <String>['丢失', '动画']);
    // 配乐：另外 3 条，用于 2 字查询。
    for (var i = 1; i <= 3; i++) {
      add('/peiyue-$i', '配乐考据 $i（部分发现的音频）', tags: <String>['部分发现', '音频']);
    }
    // 眼：另外 5 条（加上多维爱眼体操共 6 条），用于单字查询。
    for (var i = 1; i <= 5; i++) {
      add('/yan-$i', '眼$i 相关记录', tags: <String>['丢失']);
    }
    add('/gif-2', 'GIF 动画合集（发现的图像）', tags: <String>['发现', '图像']);
    add('/you-1', '游戏机广告（丢失的视频）', tags: <String>['丢失', '视频']);
  });

  tearDown(() => db.close());

  List<String> slugsOf(SearchResults results) =>
      results.hits.map((SearchHit hit) => hit.slug).toList(growable: false);

  group('Phase 0 的 15 条基准查询', () {
    test('中文连续串：多维爱眼体操排在首位', () {
      final results = search.search(const SearchQuery(text: '多维爱眼体操'));
      expect(results.hits, isNotEmpty);
      expect(results.hits.first.slug, '/duo-wei-ai-yan-ti-cao');
      expect(results.hits.first.layer, SearchLayer.titlePrefix);
    });

    test('中文连续串：虚拟机命中', () {
      expect(slugsOf(search.search(const SearchQuery(text: '虚拟机'))),
          contains('/kang-xu-ni-ji'));
    });

    test('中文 2 字：爱眼命中（不依赖 trigram）', () {
      expect(slugsOf(search.search(const SearchQuery(text: '爱眼'))),
          contains('/duo-wei-ai-yan-ti-cao'));
    });

    test('中文 2 字：配乐命中全部 4 条', () {
      final results = search.search(const SearchQuery(text: '配乐'));
      expect(results.hits.length, 4);
      expect(slugsOf(results), contains('/duo-wei-ai-yan-ti-cao'));
    });

    test('中文 2 字：音游无结果', () {
      expect(search.search(const SearchQuery(text: '音游')).hits, isEmpty);
    });

    test('单字：眼有结果且标记结果较多', () {
      final results = search.search(const SearchQuery(text: '眼'));
      expect(results.hits.length, 6);
      expect(results.broadQuery, isTrue);
    });

    test('单字：游有结果且标记结果较多', () {
      final results = search.search(const SearchQuery(text: '游'));
      expect(results.hits, isNotEmpty);
      expect(results.broadQuery, isTrue);
    });

    test('英文大小写不敏感：KANG / kang / KAN 均命中', () {
      for (final query in <String>['KANG', 'kang', 'KAN']) {
        final results = search.search(SearchQuery(text: query));
        expect(slugsOf(results), contains('/kang-xu-ni-ji'),
            reason: 'query=$query');
        expect(results.hits.first.slug, '/kang-xu-ni-ji',
            reason: 'query=$query');
      }
    });

    test('英文小写：phigros 命中', () {
      expect(slugsOf(search.search(const SearchQuery(text: 'phigros'))),
          contains('/phigros'));
    });

    test('英文缩写：GIF 命中 2 条', () {
      final results = search.search(const SearchQuery(text: 'GIF'));
      expect(results.hits.length, 2);
      expect(slugsOf(results),
          containsAll(<String>['/thecreepyeye-gif', '/gif-2']));
    });

    test('英文驼峰：CreepyEye 通过 trigram 命中', () {
      final results = search.search(const SearchQuery(text: 'CreepyEye'));
      expect(results.hits, isNotEmpty);
      expect(results.hits.first.slug, '/thecreepyeye-gif');
    });

    test('中英混合：KANG虚拟机命中', () {
      expect(slugsOf(search.search(const SearchQuery(text: 'KANG虚拟机'))),
          contains('/kang-xu-ni-ji'));
    });

    test('中英混合：Phigros音游 无结果', () {
      expect(search.search(const SearchQuery(text: 'Phigros音游')).hits, isEmpty);
    });

    test('含符号：9·11 与 911 命中同一条', () {
      for (final query in <String>['9·11', '911']) {
        final results = search.search(SearchQuery(text: query));
        expect(slugsOf(results), contains('/9-11'), reason: 'query=$query');
      }
    });

    test('标签词：部分发现命中的都是带该标签的词条', () {
      final results = search.search(const SearchQuery(text: '部分发现'));
      expect(results.hits, isNotEmpty);
      for (final hit in results.hits) {
        expect(hit.tags, contains('部分发现'), reason: hit.slug);
      }
      expect(results.hits.length, 4);
    });
  });

  group('正文索引', () {
    test('全站标题搜索不需要正文落库', () {
      expect(db.countDocuments(), 0);
      final results = search.search(const SearchQuery(text: '虚拟机'));
      expect(results.hits, isNotEmpty);
      expect(results.bodyScopeOnly, isFalse);
      expect(results.hits.first.snippet, isNull);
    });

    test('已缓存正文可搜到并给出摘要', () {
      db.saveDocument(
        _document('/phigros',
            title: 'Phigros（发现的音乐游戏）', plainText: '这是一款由学生开发的音乐节奏游戏，曲目全部来自社区。'),
        tier: ContentTier.normal,
      );
      final results = search.search(const SearchQuery(text: '音乐节奏'));
      expect(results.hits, isNotEmpty);
      expect(results.hits.first.slug, '/phigros');
      expect(results.bodyScopeOnly, isTrue);
      expect(results.hits.first.snippet, contains('音乐节奏'));
      expect(results.hits.first.layer, SearchLayer.bodyFts);
    });

    test('未缓存词条的正文关键词不产生结果', () {
      // 「曲目」只出现在 phigros 的正文里，但正文未落库。
      expect(search.search(const SearchQuery(text: '曲目')).hits, isEmpty);
    });

    test('删除正文后正文索引同步消失', () {
      final id = db.saveDocument(
        _document('/phigros',
            title: 'Phigros（发现的音乐游戏）', plainText: '曲目全部来自社区。'),
        tier: ContentTier.normal,
      );
      expect(search.search(const SearchQuery(text: '曲目')).hits, isNotEmpty);
      db.deleteDocument(id);
      expect(search.search(const SearchQuery(text: '曲目')).hits, isEmpty);
    });

    test('更新正文后旧关键词消失、新关键词命中', () {
      final id = db.saveDocument(
        _document('/phigros',
            title: 'Phigros（发现的音乐游戏）', plainText: '旧版本只提到曲目。'),
        tier: ContentTier.normal,
      );
      expect(search.search(const SearchQuery(text: '曲目')).hits, isNotEmpty);
      db.saveDocument(
        _document('/phigros',
            title: 'Phigros（发现的音乐游戏）', plainText: '新版本改成了谱面编辑器。'),
        tier: ContentTier.normal,
      );
      expect(search.search(const SearchQuery(text: '曲目')).hits, isEmpty);
      expect(
          search.search(const SearchQuery(text: '谱面编辑器')).hits.single.articleId,
          id);
    });

    test('单字查询不进入正文层', () {
      db.saveDocument(
        _document('/phigros', title: 'Phigros（发现的音乐游戏）', plainText: '鼓点密集。'),
        tier: ContentTier.normal,
      );
      final results = search.search(const SearchQuery(text: '鼓'));
      expect(results.hits, isEmpty, reason: '单字不参与正文打分');
      expect(results.broadQuery, isTrue);
    });
  });

  group('排序与筛选', () {
    test('完全匹配 > 前缀 > 连续子串 > 正文', () {
      final fresh = LmWikiDatabase.openInMemory();
      addTearDown(fresh.close);
      final service = SearchService(fresh);
      fresh.upsertIndexEntry(
          _entry('/body-only', '无关标题', tags: const <String>['发现']));
      fresh.saveDocument(
        _document('/body-only', title: '无关标题', plainText: '这里提到测试词条。'),
        tier: ContentTier.normal,
      );
      fresh.upsertIndexEntry(_entry('/substring', '关于测试词条的说明'));
      fresh.upsertIndexEntry(_entry('/prefix', '测试词条附录'));
      fresh.upsertIndexEntry(_entry('/exact', '测试词条'));

      final results = service.search(const SearchQuery(text: '测试词条'));
      expect(
        slugsOf(results),
        <String>['/exact', '/prefix', '/substring', '/body-only'],
      );
      expect(
          results.hits.map((SearchHit hit) => hit.layer).toList(),
          <SearchLayer>[
            SearchLayer.exactTitle,
            SearchLayer.titlePrefix,
            SearchLayer.titleSubstring,
            SearchLayer.bodyFts,
          ]);
    });

    test('多标签 AND 组合筛选', () {
      final both = search
          .search(const SearchQuery(text: '动画', tags: <String>['丢失', '动画']));
      expect(
          slugsOf(both), containsAll(<String>['/thecreepyeye-gif', '/9-11']));
      final none = search
          .search(const SearchQuery(text: '动画', tags: <String>['丢失', '音频']));
      expect(none.hits, isEmpty);
    });

    test('受限词条可按标题与标签命中，但不提供摘要与正文命中', () {
      final id = db.upsertIndexEntry(_entry('/secret', '受限测试词条',
          tier: ContentTier.restricted, tags: const <String>['成人内容']));
      final results = search.search(const SearchQuery(text: '受限测试词条'));
      expect(results.hits, hasLength(1));
      final hit = results.hits.single;
      expect(hit.slug, '/secret');
      expect(hit.restricted, isTrue);
      expect(hit.snippet, isNull);
      expect(hit.layer, isNot(SearchLayer.bodyFts));
      expect(hit.tags, contains('成人内容'));
      // 标题/标签索引保留，正文索引不得包含受限词条。
      expect(
        db.raw.select('SELECT 1 FROM search_body WHERE rowid = ?', <Object?>[id]),
        isEmpty,
      );
    });

    test('受限词条不参与正文命中，tier 变更后正文索引同步删除', () {
      final id = db.upsertIndexEntry(_entry('/secret-body', '普通标题'));
      db.saveDocument(
        _document('/secret-body',
            title: '普通标题', plainText: '独特正文词只存在于缓存正文里。'),
        tier: ContentTier.normal,
      );
      // 标题命中层本身不含该词，正文层可以搜到。
      expect(search.search(const SearchQuery(text: '独特正文词')).hits,
          hasLength(1));

      db.applyRestriction(
        id,
        const TierDecision(
          tier: ContentTier.restricted,
          reasons: <String>['gore'],
        ),
      );
      // 变为受限后正文被删、正文索引被删：正文词不再命中。
      expect(search.search(const SearchQuery(text: '独特正文词')).hits, isEmpty);
      // 但标题仍可搜索，且只返回标题与标签、无摘要。
      final titleHit = search.search(const SearchQuery(text: '普通标题')).hits;
      expect(titleHit, hasLength(1));
      expect(titleHit.single.restricted, isTrue);
      expect(titleHit.single.snippet, isNull);
    });

    test('stale 条目仍可搜索，missing 条目被排除', () {
      final staleId = db.upsertIndexEntry(_entry('/stale-one', '陈旧词条'));
      db.markState(staleId, ArticleState.stale);
      final missingId = db.upsertIndexEntry(_entry('/gone', '消失词条'));
      db.markState(missingId, ArticleState.missing);
      expect(search.search(const SearchQuery(text: '陈旧词条')).hits, isNotEmpty);
      expect(search.search(const SearchQuery(text: '消失词条')).hits, isEmpty);
    });

    test('限制条数时给出 truncated', () {
      final results = search.search(const SearchQuery(text: '配乐', limit: 2));
      expect(results.hits.length, 2);
      expect(results.truncated, isTrue);
    });
  });

  group('安全边界', () {
    test('FTS 语法字符按普通文本处理，不报错也不返回全量', () {
      final queries = <String>[
        '"',
        '*',
        '%',
        '_',
        'NEAR(',
        'OR',
        'NOT 虚拟',
        '"虚拟" OR "机器"',
        'test@example.com',
      ];
      for (final query in queries) {
        final results = search.search(SearchQuery(text: query));
        expect(results.hits.length, lessThan(11), reason: query);
      }
    });

    test('空查询与纯空白被拒绝', () {
      expect(() => search.search(const SearchQuery(text: '   ')),
          throwsA(isA<InvalidInputError>()));
    });

    test('LIKE 通配符被转义', () {
      expect(search.search(const SearchQuery(text: '%')).hits, isEmpty);
      expect(slugsOf(search.search(const SearchQuery(text: '虚拟机%'))),
          <String>['/kang-xu-ni-ji']);
      expect(search.search(const SearchQuery(text: '_')).hits, isEmpty);
    });
  });

  test('性能：1315 条标题的构建与查询延迟', () async {
    final dir = await Directory.systemTemp.createTemp('lmwiki_search_bench');
    addTearDown(() => dir.deleteSync(recursive: true));
    final bench = LmWikiDatabase.open('${dir.path}/bench.db');
    addTearDown(bench.close);
    final service = SearchService(bench);

    final stopwatch = Stopwatch()..start();
    final rssBefore = ProcessInfo.currentRss;
    final entries = <ArticleIndexEntry>[
      for (var i = 0; i < 1315; i++)
        _entry('/bench-$i', '基准词条 $i 的游戏配乐考据', tags: <String>['发现', '游戏']),
    ];
    bench.replaceIndexSnapshot(entries, snapshotAt: _now);
    stopwatch.stop();
    final buildMs = stopwatch.elapsedMilliseconds;
    final rssDeltaBytes = ProcessInfo.currentRss - rssBefore;

    // 逐条写入是更慢的路径，单独计时以便对比。
    final single = LmWikiDatabase.open('${dir.path}/single.db');
    addTearDown(single.close);
    final singleWatch = Stopwatch()..start();
    for (final ArticleIndexEntry entry in entries) {
      single.upsertIndexEntry(entry);
    }
    singleWatch.stop();

    service.search(const SearchQuery(text: '基准词条'));
    final samples = <int>[];
    for (var i = 0; i < 20; i++) {
      final watch = Stopwatch()..start();
      service.search(SearchQuery(text: '基准词条 $i'));
      watch.stop();
      samples.add(watch.elapsedMicroseconds);
    }
    samples.sort();
    final medianUs = samples[samples.length ~/ 2];
    final dbBytes = bench.fileSizeBytes;

    final report = <String, Object?>{
      'snapshotBuildMs': buildMs,
      'singleInsertMs': singleWatch.elapsedMilliseconds,
      'medianQueryUs': medianUs,
      'dbBytes': dbBytes,
      'rssDeltaBytes': rssDeltaBytes,
      'entries': 1315,
    };
    Directory('build/reports').createSync(recursive: true);
    File('build/reports/search_metrics.json')
        .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(report));

    expect(bench.countIndex(), 1315);
    // 一次性 Bootstrap 成本（含 FTS 写入），实测 0.35–0.55s；此处只做回归护栏。
    expect(buildMs, lessThan(1500), reason: '快照写入不应出现数量级退化');
    expect(medianUs, lessThan(50000), reason: '标题查询应远快于 50ms');
    expect(dbBytes, greaterThan(0));
  });
}
