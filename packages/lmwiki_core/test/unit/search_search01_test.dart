/// SEARCH-01 回归：真实 1315 条索引语料上的搜索召回、分词、受限边界与性能。
///
/// 语料来自 Phase 0 的真实索引报告 `research/reports/01_index_entries.json`
/// （不含正文，仅标题 / 标签 / slug），按 `ContentPolicy` 独立判定分级。
library;

import 'dart:convert';
import 'dart:io';

import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:test/test.dart';

final DateTime _now = DateTime.utc(2026, 12, 19, 8);

class _FixedClock implements Clock {
  const _FixedClock(this._value);
  final DateTime _value;

  @override
  DateTime now() => _value;
}

File _realIndexFile() {
  for (final path in <String>[
    '../../research/reports/01_index_entries.json',
    'research/reports/01_index_entries.json',
  ]) {
    final file = File(path);
    if (file.existsSync()) return file;
  }
  throw StateError('找不到真实索引报告 research/reports/01_index_entries.json');
}

List<ArticleIndexEntry> _realEntries(DateTime at) {
  final raw = jsonDecode(_realIndexFile().readAsStringSync()) as List<dynamic>;
  const policy = ContentPolicy();
  const mapper = TagMapper();
  return raw.cast<Map<String, dynamic>>().map((Map<String, dynamic> item) {
    final tags = (item['tags_in_style'] as List<dynamic>).cast<String>();
    final decision = policy.evaluate(tags);
    final mapping = mapper.map(tags);
    return ArticleIndexEntry(
      slug: item['slug'] as String,
      title: item['title'] as String,
      tags: tags,
      primaryStatus: mapping.primaryStatus,
      sourceStatus: mapping.sourceStatus,
      existenceStatus: mapping.existenceStatus,
      mediaType: mapping.mediaType,
      tier: decision.tier,
      indexedAt: at,
      lastSeenInIndex: at,
    );
  }).toList(growable: false);
}

void main() {
  const targetSlug = '/liyuace-zao-qi-shi-pin';
  late LmWikiDatabase db;
  late SearchService search;

  setUpAll(() {
    db = LmWikiDatabase.openInMemory();
    final entries = _realEntries(_now);
    final watch = Stopwatch()..start();
    db.replaceIndexSnapshot(entries, snapshotAt: _now);
    watch.stop();
    db.setSyncState('index_indexed_at', _now.toIso8601String());
    search = SearchService(db, clock: _FixedClock(_now));
    // ignore: avoid_print
    print('real corpus loaded: ${entries.length} entries in ${watch.elapsedMilliseconds} ms');
  });

  tearDownAll(() => db.close());

  SearchResults run(String text, {List<String> tags = const <String>[], int limit = 50}) =>
      search.search(SearchQuery(text: text, tags: tags, limit: limit));

  List<String> slugs(SearchResults results) =>
      results.hits.map((SearchHit hit) => hit.slug).toList(growable: false);

  group('SEARCH-01 六条真实回归查询', () {
    for (final query in <String>['鲤', '鲤鱼', '鲤鱼Ace', 'Ace', '鲤鱼Ace早期视频', 'liyuace']) {
      test('$query 命中正式词条（受限词条仅返回标题与标签）', () {
        final results = run(query);
        expect(slugs(results), contains(targetSlug), reason: 'query=$query');
        final hit = results.hits.firstWhere((SearchHit h) => h.slug == targetSlug);
        expect(hit.title, '鲤鱼Ace早期视频（部分发现的游戏和生活系列视频；2015-2017年）');
        expect(hit.tags, contains('血腥内容'));
        expect(hit.restricted, isTrue, reason: '血腥内容按内容政策为受限');
        expect(hit.snippet, isNull, reason: '受限词条无摘要');
        expect(hit.layer, isNot(SearchLayer.bodyFts), reason: '受限词条无正文命中');
      });
    }

    test('单字「鲤」标记为宽查询，标题前缀/子串优先于正文', () {
      final results = run('鲤');
      expect(results.broadQuery, isTrue);
      expect(results.hits.single.slug, targetSlug);
      expect(results.hits.single.layer, SearchLayer.titlePrefix);
    });

    test('「鲤鱼Ace早期视频」命中首位且为标题前缀层', () {
      final results = run('鲤鱼Ace早期视频');
      expect(results.hits.first.slug, targetSlug);
      expect(results.hits.first.layer, SearchLayer.titlePrefix);
    });

    test('「liyuace」通过 slug 路径命中所属词条，不与正文混淆', () {
      final results = run('liyuace');
      expect(slugs(results), contains(targetSlug));
      final hit = results.hits.firstWhere((SearchHit h) => h.slug == targetSlug);
      expect(hit.layer, SearchLayer.alias);
      expect(hit.restricted, isTrue);
    });

    test('「Ace」同时返回普通词条与受限正式词条，排序仍按标题层优先', () {
      final results = run('Ace');
      expect(results.hits.first.slug, '/ace-lightning');
      expect(slugs(results), contains(targetSlug));
      expect(slugs(results), contains('/god-s-face'));
      for (final hit in results.hits) {
        expect(hit.snippet, isNull);
        expect(hit.layer, isNot(SearchLayer.bodyFts));
      }
    });
  });

  group('抽样真实词条：短中文、中英文混排、越南语、大小写、标点与空格', () {
    test('短中文关键词召回', () {
      expect(slugs(run('多维爱眼体操')).first, '/duo-wei-ai-yan-ti-cao');
      expect(slugs(run('爱眼')), contains('/duo-wei-ai-yan-ti-cao'));
      expect(
        slugs(run('配乐')),
        containsAll(<String>[
          '/duo-wei-ai-yan-ti-cao',
          '/spam-video-soundtrack',
          '/xinhuaduoduo',
        ]),
      );
      expect(slugs(run('虚拟机')), contains('/kang-xu-ni-ji'));
      expect(run('音游').hits, isEmpty);
      final eye = run('眼');
      expect(eye.broadQuery, isTrue);
      expect(slugs(eye), contains('/duo-wei-ai-yan-ti-cao'));
    });

    test('中英文混排与大小写不敏感', () {
      for (final query in <String>[
        'KANG',
        'kang',
        'kAnG',
        'ＫＡＮＧ',
        'KANG虚拟机',
        'KANG 虚拟机',
      ]) {
        final results = run(query);
        expect(slugs(results).first, '/kang-xu-ni-ji', reason: 'query=$query');
      }
      for (final query in <String>['Phigros', 'phigros', 'PHIGROS']) {
        expect(slugs(run(query)), contains('/phigros'), reason: 'query=$query');
      }
      for (final query in <String>[
        'CreepyEye',
        'thecreepyeye',
        'TheCreepyEye.gif',
        'CreepyEye.gif',
      ]) {
        expect(slugs(run(query)), contains('/thecreepyeye-gif'),
            reason: 'query=$query');
      }
      expect(slugs(run('Phigros音游')), isEmpty);
      expect(slugs(run('Ａｃｅ')), contains(targetSlug));
    });

    test('越南语带变音符与不带变音符均可召回', () {
      for (final query in <String>['Bẽ bàng', 'be bang', 'bàng', 'bang']) {
        expect(slugs(run(query)), contains('/be-bang'), reason: 'query=$query');
      }
      for (final query in <String>[
        'Món ngon ngày xuân',
        'mon ngon ngay xuan',
        'ngày xuân',
      ]) {
        expect(slugs(run(query)), contains('/chunjimeiweijiayao'),
            reason: 'query=$query');
      }
      for (final query in <String>[
        'Trò chuyện với chú chó trắng',
        'tro chuyen voi chu cho trang',
      ]) {
        expect(slugs(run(query)), contains('/yuxiaobaigouliaotian'),
            reason: 'query=$query');
      }
    });

    test('标点与空格：9·11 / 911 / 9 11 / 9-11 与星号、书名号', () {
      for (final query in <String>['9·11', '911', '9 11', '9-11']) {
        final results = run(query);
        expect(
          slugs(results),
          containsAll(<String>['/jiangguozhang911', '/lol-superman']),
          reason: 'query=$query',
        );
      }
      for (final query in <String>[
        'Amairo*Clock',
        'amairo clock',
        'AMAIRO',
      ]) {
        expect(slugs(run(query)).first, '/amairo-clock', reason: 'query=$query');
      }
      expect(slugs(run('爱色 TVB')), contains('/aise-tvbban-mv'));
      expect(slugs(run('爱眼 配乐')), contains('/duo-wei-ai-yan-ti-cao'));
      expect(slugs(run('多维 爱眼体操')), contains('/duo-wei-ai-yan-ti-cao'));
      expect(slugs(run('鲤鱼 Ace')), contains(targetSlug));
    });

    test('LIKE 通配符与参数绑定：% 和 _ 只按字面匹配，不被当通配符', () {
      final percent = run('%');
      expect(slugs(percent), <String>['/koushaoqu']);
      final underscore = run('_');
      expect(slugs(underscore), <String>['/av24289253']);
      expect(run('l_yuace').hits, isEmpty);
      expect(run('liy%ace').hits, isEmpty);
      expect(run('liyuac_').hits, isEmpty);
      for (final query in <String>[
        "' OR 1=1 --",
        '"',
        "'",
        r'\',
        'NEAR(',
        '*',
        '％',
        '＿',
      ]) {
        final results = run(query);
        expect(results.hits.length, lessThan(50), reason: 'query=$query');
      }
    });

    test('标题精确/前缀/子串优先于正文匹配', () {
      final fresh = LmWikiDatabase.openInMemory();
      addTearDown(fresh.close);
      final service = SearchService(fresh, clock: _FixedClock(_now));
      final at = _now;
      ArticleIndexEntry entry(String slug, String title) => ArticleIndexEntry(
            slug: slug,
            title: title,
            tags: const <String>['发现'],
            tier: ContentTier.normal,
            indexedAt: at,
            lastSeenInIndex: at,
          );

      fresh.upsertIndexEntry(entry('/body', '无关标题'));
      fresh.saveDocument(
        ArticleDocument(
          slug: '/body',
          url: 'https://lostmedia.wikidot.com/body',
          title: '无关标题',
          tags: const <String>['发现'],
          blocks: const <ContentBlock>[],
          metadata: ArticleMetadata.empty(),
          fetchedAt: at,
          contentHash: 'hash-body',
          plainText: '正文里面出现鲤鱼目标词。',
        ),
        tier: ContentTier.normal,
      );
      fresh.upsertIndexEntry(entry('/sub', '早期鲤鱼说明'));
      fresh.upsertIndexEntry(entry('/prefix', '鲤鱼附录'));
      fresh.upsertIndexEntry(entry('/exact', '鲤鱼'));

      final results = service.search(const SearchQuery(text: '鲤鱼'));
      expect(slugs(results), <String>['/exact', '/prefix', '/sub', '/body']);
      expect(
        results.hits.map((SearchHit hit) => hit.layer).toList(),
        <SearchLayer>[
          SearchLayer.exactTitle,
          SearchLayer.titlePrefix,
          SearchLayer.titleSubstring,
          SearchLayer.bodyFts,
        ],
      );
      expect(results.bodyScopeOnly, isTrue);
    });
  });

  group('受限内容边界与索引新鲜度', () {
    test('目标词条在索引中是 restricted，且不在 search_body 中', () {
      final id = db.findIndexBySlug(targetSlug)!.id!;
      expect(db.findIndexBySlug(targetSlug)!.tier, ContentTier.restricted);
      expect(
        db.raw.select('SELECT 1 FROM search_body WHERE rowid = ?', <Object?>[id]),
        isEmpty,
      );
      db.applyRestriction(
        id,
        const TierDecision(
          tier: ContentTier.restricted,
          reasons: <String>['gore'],
        ),
      );
      expect(db.getRestriction(id)?.isBlocked, isTrue);
      expect(db.countDocuments(), 0);
    });

    test('修正内容政策边界：body 搜索只返回 normal 词条，受限只按标题命中', () {
      final fresh = LmWikiDatabase.openInMemory();
      addTearDown(fresh.close);
      final service = SearchService(fresh, clock: _FixedClock(_now));
      fresh.upsertIndexEntry(ArticleIndexEntry(
        slug: '/restricted-title',
        title: '不允许正文的受限标题',
        tags: const <String>['血腥内容'],
        tier: ContentTier.restricted,
        indexedAt: _now,
        lastSeenInIndex: _now,
      ));
      fresh.upsertIndexEntry(ArticleIndexEntry(
        slug: '/normal-title',
        title: '正常词条',
        tags: const <String>['发现'],
        tier: ContentTier.normal,
        indexedAt: _now,
        lastSeenInIndex: _now,
      ));
      fresh.saveDocument(
        ArticleDocument(
          slug: '/normal-title',
          url: 'https://lostmedia.wikidot.com/normal-title',
          title: '正常词条',
          tags: const <String>['发现'],
          blocks: const <ContentBlock>[],
          metadata: ArticleMetadata.empty(),
          fetchedAt: _now,
          contentHash: 'hash-normal',
          plainText: '正文中的独特词条关键词。',
        ),
        tier: ContentTier.normal,
      );
      final restrictedHit =
          service.search(const SearchQuery(text: '受限标题')).hits.single;
      expect(restrictedHit.restricted, isTrue);
      expect(restrictedHit.snippet, isNull);
      // 受限词条不能通过正文关键词命中。
      expect(service.search(const SearchQuery(text: '独特词条关键词')).hits.single.slug,
          '/normal-title');
      expect(
        service.search(const SearchQuery(text: '不允许正文的受限标题')).hits.single
            .restricted,
        isTrue,
      );
    });

    test('索引超过 24 小时标记为过期，零结果不当成全站不存在', () {
      final fresh = LmWikiDatabase.openInMemory();
      addTearDown(fresh.close);
      fresh.replaceIndexSnapshot(_realEntries(_now), snapshotAt: _now);
      final old = _now.subtract(const Duration(hours: 25));
      fresh.setSyncState('index_indexed_at', old.toIso8601String());
      final staleService = SearchService(fresh, clock: _FixedClock(_now));
      final stale = staleService.search(const SearchQuery(text: '不存在的词条名'));
      expect(stale.hits, isEmpty);
      expect(stale.indexStale, isTrue);
      expect(stale.indexIndexedAt, old);

      fresh.setSyncState(
        'index_indexed_at',
        _now.subtract(const Duration(hours: 1)).toIso8601String(),
      );
      final freshResult =
          staleService.search(const SearchQuery(text: '不存在的词条名'));
      expect(freshResult.indexStale, isFalse);
    });
  });

  group('性能与修复前后对照数据', () {
    test('1315 条真实索引构建与查询延迟并产出报告', () {
      final at = _now;
      final entries = _realEntries(at);
      final bench = LmWikiDatabase.openInMemory();
      addTearDown(bench.close);
      final watch = Stopwatch()..start();
      bench.replaceIndexSnapshot(entries, snapshotAt: at);
      watch.stop();
      bench.setSyncState('index_indexed_at', at.toIso8601String());
      final service = SearchService(bench, clock: _FixedClock(at));

      final queries = <String>[
        '鲤',
        '鲤鱼',
        '鲤鱼Ace',
        'Ace',
        '鲤鱼Ace早期视频',
        'liyuace',
        '多维爱眼体操',
        '爱眼',
        '配乐',
        '眼',
        'KANG',
        'KAN',
        'phigros',
        'GIF',
        'CreepyEye',
        'KANG虚拟机',
        '9·11',
        '911',
        '9 11',
        'Bẽ bàng',
        'be bang',
        'Món ngon ngày xuân',
        'mon ngon ngay xuan',
        'Amairo*Clock',
        'amairo clock',
        '鲤鱼 Ace',
        '爱眼 配乐',
        'Ａｃｅ',
      ];
      final metrics = <String, Object?>{};
      final allSamples = <int>[];
      for (final query in queries) {
        service.search(SearchQuery(text: query)); // 预热
        final samples = <int>[];
        SearchResults? last;
        for (var i = 0; i < 25; i++) {
          final sw = Stopwatch()..start();
          last = service.search(SearchQuery(text: query, limit: 50));
          sw.stop();
          samples.add(sw.elapsedMicroseconds);
        }
        samples.sort();
        allSamples.addAll(samples);
        metrics[query] = <String, Object?>{
          'medianUs': samples[samples.length ~/ 2],
          'maxUs': samples.last,
          'hits': last!.hits.length,
          'firstSlug': last.hits.isEmpty ? null : last.hits.first.slug,
          'targetHit': last.hits.any((SearchHit h) => h.slug == targetSlug),
        };
      }
      allSamples.sort();
      final report = <String, Object?>{
        'entries': entries.length,
        'restricted': entries.where((e) => e.tier.isBlocked).length,
        'buildMs': watch.elapsedMilliseconds,
        'dbBytes': bench.fileSizeBytes,
        'medianQueryUs': allSamples[allSamples.length ~/ 2],
        'maxQueryUs': allSamples.last,
        'queries': metrics,
      };
      Directory('build/reports').createSync(recursive: true);
      File('build/reports/search01_real_metrics.json')
          .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(report));

      expect(bench.countIndex(), 1315);
      expect(watch.elapsedMilliseconds, lessThan(2000));
      expect(allSamples[allSamples.length ~/ 2], lessThan(20000),
          reason: '标题搜索目标 < 20ms（SEARCH_SPEC 第 9 节）');
    });
  });
}
