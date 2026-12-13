/// 同步协调器与仓库测试：Bootstrap、增量、按需、内容政策、预算与用户数据。
///
/// 全部使用可注入的模拟传输与虚拟时钟，不产生真实网络流量。
library;

import 'dart:async';
import 'dart:convert';

import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:test/test.dart';

class FakeClock implements Clock, Sleeper {
  FakeClock(this._now);

  DateTime _now;

  DateTime get value => _now;

  void advance(Duration duration) => _now = _now.add(duration);

  @override
  DateTime now() => _now.toUtc();

  @override
  Future<void> sleep(Duration duration) async {
    _now = _now.add(duration);
  }
}

class RecordedRequest {
  RecordedRequest(this.spec);
  final HttpRequestSpec spec;
}

class FakeTransport implements HttpTransport {
  FakeTransport(this.handler);

  final FutureOr<HttpResponseData> Function(HttpRequestSpec spec) handler;
  final List<RecordedRequest> requests = <RecordedRequest>[];
  bool closed = false;

  @override
  Future<HttpResponseData> send(HttpRequestSpec spec,
      {CancelToken? cancelToken}) async {
    requests.add(RecordedRequest(spec));
    return handler(spec);
  }

  @override
  void close() => closed = true;
}

HttpResponseData _ok(String body) => HttpResponseData(
      statusCode: 200,
      headers: <String, String>{'content-type': 'text/html; charset=utf-8'},
      bodyBytes: utf8.encode(body),
      finalUrl: Uri.parse('https://lostmedia.wikidot.com/test'),
    );

HttpResponseData _notFound() => HttpResponseData(
      statusCode: 404,
      headers: const <String, String>{},
      bodyBytes: const <int>[],
      finalUrl: Uri.parse('https://lostmedia.wikidot.com/test'),
    );

final class Row {
  const Row(this.slug, this.title, this.tags, {this.lastmod, this.pageId});
  final String slug;
  final String title;
  final List<String> tags;
  final DateTime? lastmod;
  final int? pageId;
}

String _indexHtml(List<Row> rows) => '''
<html><body><div id="page-content">
<table class="wiki-content-table">
${rows.map((Row row) => '<tr><td><a href="${row.slug}">${row.title}</a></td>'
        '<td><span class="article-link" style="/* ${row.tags.join(' ')} */">x</span></td></tr>').join('\n')}
</table>
</div></body></html>
''';

String _sitemapXml(List<Row> rows) => '''
<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${rows.where((Row row) => row.lastmod != null).map((Row row) => '<url><loc>https://lostmedia.wikidot.com${row.slug}</loc>'
        '<lastmod>${row.lastmod!.toUtc().toIso8601String()}</lastmod></url>').join('\n')}
</urlset>
''';

String _articleHtml({
  required String title,
  required List<String> tags,
  String body = '<p>这是一段用于测试的正文。</p>',
  int? pageId,
  int revision = 7,
}) =>
    '''
<html><head><title>$title</title>
<script>WIKIREQUEST.info = {"pageId": ${pageId ?? 1470000000}, "siteId": 4979479};</script>
</head><body>
<div id="page-title">$title</div>
<div id="page-info">页面版本: $revision</div>
<div id="page-content">$body</div>
<div class="page-tags">${tags.map((String tag) => '<a href="/system:page-tags/tag/$tag">$tag</a>').join()}</div>
</body></html>
''';

void main() {
  late LmWikiDatabase db;
  late FakeClock clock;

  setUp(() {
    db = LmWikiDatabase.openInMemory();
    clock = FakeClock(DateTime.utc(2026, 12, 11, 8));
  });
  tearDown(() => db.close());

  final baseUrl = Uri.parse('https://lostmedia.wikidot.com');

  RequestScheduler schedulerFor(FakeTransport transport, {int limit = 120}) =>
      RequestScheduler(
        transport: transport,
        budget: RequestBudget(database: db, clock: clock, dailyLimit: limit),
        clock: clock,
        sleeper: clock,
      );

  SyncCoordinator syncFor(FakeTransport transport, {int limit = 120}) =>
      SyncCoordinator(
        database: db,
        scheduler: schedulerFor(transport, limit: limit),
        baseUrl: baseUrl,
        clock: clock,
      );

  List<Row> defaultRows() => <Row>[
        Row('/phigros', 'Phigros（发现的音乐游戏）', <String>['发现', '游戏'],
            lastmod: DateTime.utc(2026, 12, 10), pageId: 1470260573),
        Row('/thecreepyeye-gif', 'TheCreepyEye.gif（丢失的动画）',
            <String>['丢失', '动画'],
            lastmod: DateTime.utc(2026, 12, 9), pageId: 1459029616),
      ];

  /// 一个同时服务索引、sitemap 与词条页的假上游。
  FakeTransport upstream({
    List<Row>? rows,
    bool failSitemap = false,
    String Function(Row row)? article,
    bool notFoundAll = false,
  }) {
    final data = rows ?? defaultRows();
    return FakeTransport((HttpRequestSpec spec) {
      if (notFoundAll) return _notFound();
      final path = spec.url.path;
      if (path == '/all:all') return _ok(_indexHtml(data));
      if (path == '/sitemap.xml') {
        if (failSitemap) return _notFound();
        return _ok(_sitemapXml(data));
      }
      final row = data.where((Row item) => item.slug == path).firstOrNull;
      if (row == null) return _notFound();
      return _ok(article == null
          ? _articleHtml(title: row.title, tags: row.tags, pageId: row.pageId)
          : article(row));
    });
  }

  group('Bootstrap', () {
    test('首启只发 2 次请求并原子写入索引与标题搜索', () async {
      final transport = upstream();
      final sync = syncFor(transport);
      final report = await sync.bootstrap(force: true);

      expect(report.outcome, SyncOutcome.ok);
      expect(report.requests, 2);
      expect(transport.requests.length, 2);
      expect(report.indexed, 2);
      expect(db.countIndex(), 2);
      expect(db.findIndexBySlug('/phigros')!.lastModifiedHint,
          DateTime.utc(2026, 12, 10));
      // 标题搜索不需要正文。
      final results =
          SearchService(db).search(const SearchQuery(text: 'Phigros'));
      expect(results.hits.single.slug, '/phigros');
      expect(db.countDocuments(), 0, reason: '不得预取正文');
    });

    test('TTL 内重复 bootstrap 跳过，force 可重跑', () async {
      final transport = upstream();
      final sync = syncFor(transport);
      await sync.bootstrap(force: true);
      final skipped = await sync.bootstrap();
      expect(skipped.outcome, SyncOutcome.skipped);
      expect(skipped.requests, 0);
      final again = await sync.bootstrap(force: true);
      expect(again.requests, 2);
      expect(transport.requests.length, 4);
    });

    test('sitemap 失败只降级为 partial，索引仍写入', () async {
      final sync = syncFor(upstream(failSitemap: true));
      final report = await sync.bootstrap(force: true);
      expect(report.outcome, SyncOutcome.partial);
      expect(report.indexed, 2);
      expect(db.countIndex(), 2);
      expect(db.syncIndexedAt, isNotNull);
    });

    test('索引页结构异常时不清空旧索引', () async {
      final good = syncFor(upstream());
      await good.bootstrap(force: true);
      expect(db.countIndex(), 2);

      final broken = syncFor(upstream(notFoundAll: true));
      await expectLater(
          broken.bootstrap(force: true), throwsA(isA<HttpStatusError>()));
      expect(db.countIndex(), 2, reason: '旧索引必须保留');
    });

    test('空索引快照被拒绝', () async {
      final sync = syncFor(upstream(rows: const <Row>[]));
      await expectLater(sync.bootstrap(force: true),
          throwsA(isA<UpstreamStructureChangedError>()));
      expect(db.countIndex(), 0);
    });

    test('索引中的受限标签直接进入受限，不落正文', () async {
      final sync = syncFor(upstream(rows: <Row>[
        Row('/secret', '受限词条', <String>['成人'], pageId: 1),
        ...defaultRows(),
      ]));
      await sync.bootstrap(force: true);
      final entry = db.findIndexBySlug('/secret')!;
      expect(entry.tier, ContentTier.restricted);
      final outcome = await sync.open('/secret');
      expect(outcome.kind, ArticleOutcomeKind.restricted);
      expect(outcome.article, isNull);
      expect(db.countDocuments(), 0);
    });
  });

  group('按需打开', () {
    test('未索引 slug 不发起请求', () async {
      final transport = upstream();
      final sync = syncFor(transport);
      await sync.bootstrap(force: true);
      final before = transport.requests.length;
      final outcome = await sync.open('/not-indexed');
      expect(outcome.kind, ArticleOutcomeKind.missing);
      expect(transport.requests.length, before);
    });

    test('首次打开抓取并落库，回填 pageId', () async {
      final transport = upstream();
      final sync = syncFor(transport);
      await sync.bootstrap(force: true);
      final outcome = await sync.open('/phigros');
      expect(outcome.kind, ArticleOutcomeKind.fetched);
      expect(outcome.article!.blocks, isNotEmpty);
      final entry = db.findIndexBySlug('/phigros')!;
      expect(entry.pageId, 1470260573);
      expect(db.hasDocument(entry.id!), isTrue);
      expect(transport.requests.last.spec.url.path, '/phigros');
    });

    test('第二次打开命中缓存，不再请求', () async {
      final transport = upstream();
      final sync = syncFor(transport);
      await sync.bootstrap(force: true);
      await sync.open('/phigros');
      final before = transport.requests.length;
      final outcome = await sync.open('/phigros');
      expect(outcome.kind, ArticleOutcomeKind.cached);
      expect(transport.requests.length, before);
    });

    test('离线且无缓存时降级', () async {
      final sync = syncFor(upstream());
      await sync.bootstrap(force: true);
      final outcome = await sync.open('/phigros', offline: true);
      expect(outcome.kind, ArticleOutcomeKind.degraded);
      expect(outcome.message, contains('离线'));
    });

    test('刷新失败时回退到旧缓存', () async {
      final transport = upstream();
      final sync = syncFor(transport);
      await sync.bootstrap(force: true);
      await sync.open('/phigros');

      // 让下一次 sitemap 显示更新，但抓取正文时返回 500。
      final failing = FakeTransport((HttpRequestSpec spec) {
        if (spec.url.path == '/sitemap.xml') {
          return _ok(_sitemapXml(<Row>[
            Row('/phigros', 'Phigros（发现的音乐游戏）', <String>['发现', '游戏'],
                lastmod: DateTime.utc(2026, 12, 12)),
            Row('/thecreepyeye-gif', 'TheCreepyEye.gif（丢失的动画）',
                <String>['丢失', '动画'],
                lastmod: DateTime.utc(2026, 12, 9)),
          ]));
        }
        return HttpResponseData(
          statusCode: 500,
          headers: const <String, String>{},
          bodyBytes: const <int>[],
          finalUrl: spec.url,
        );
      });
      final sync2 = syncFor(failing);
      final report = await sync2.incremental();
      expect(report.failed, 1);
      expect(db.hasDocument(db.findIndexBySlug('/phigros')!.id!), isTrue,
          reason: '解析/抓取失败不得破坏已有缓存');

      final outcome = await sync2.open('/phigros', offline: true);
      expect(outcome.kind, ArticleOutcomeKind.cached, reason: '刷新失败后仍能读到旧缓存');
    });

    test('页面标签变为受限后删除缓存', () async {
      final transport = upstream();
      final sync = syncFor(transport);
      await sync.bootstrap(force: true);
      await sync.open('/phigros');
      final id = db.findIndexBySlug('/phigros')!.id!;
      expect(db.hasDocument(id), isTrue);

      final changed = upstream(
        rows: <Row>[
          Row('/phigros', 'Phigros（发现的音乐游戏）', <String>['发现', '游戏'],
              lastmod: DateTime.utc(2026, 12, 12), pageId: 1470260573),
          defaultRows()[1],
        ],
        article: (Row row) => _articleHtml(
          title: row.title,
          tags: row.slug == '/phigros' ? <String>['成人'] : row.tags,
          pageId: row.pageId,
        ),
      );
      final sync2 = syncFor(changed);
      clock.advance(const Duration(minutes: 5));
      // sitemap 水位推进以产生候选。
      final report = await sync2.incremental();
      expect(report.succeeded, greaterThanOrEqualTo(1));
      expect(db.hasDocument(id), isFalse, reason: '受限后必须删除正文');
      expect(SearchService(db).search(const SearchQuery(text: '测试的正文')).hits,
          isEmpty);
      final outcome = await sync2.open('/phigros', offline: true);
      expect(outcome.kind, ArticleOutcomeKind.restricted);
    });
  });

  group('缓存验证', () {
    /// 可变上游：可在测试中替换正文。
    FakeTransport editable({
      String Function()? body,
    }) {
      final data = defaultRows();
      return FakeTransport((HttpRequestSpec spec) {
        final path = spec.url.path;
        if (path == '/all:all') return _ok(_indexHtml(data));
        if (path == '/sitemap.xml') return _ok(_sitemapXml(data));
        final row = data.where((Row item) => item.slug == path).firstOrNull;
        if (row == null) return _notFound();
        return _ok(_articleHtml(
          title: row.title,
          tags: row.tags,
          pageId: row.pageId,
          body: body == null ? '<p>旧版正文。</p>' : body(),
        ));
      });
    }

    test('缓存新鲜时不额外请求', () async {
      final transport = editable();
      final sync = syncFor(transport);
      await sync.bootstrap(force: true);
      await sync.open('/phigros');
      final before = transport.requests.length;
      final outcome = await sync.revalidate('/phigros');
      expect(outcome.kind, ArticleOutcomeKind.cached);
      expect(outcome.needsRevalidate, isFalse);
      expect(transport.requests.length, before);
    });

    test('超过新鲜期后验证并原子更新正文', () async {
      var body = '<p>旧版正文。</p>';
      final transport = editable(body: () => body);
      final sync = syncFor(transport);
      await sync.bootstrap(force: true);
      await sync.open('/phigros');
      expect(db.loadDocument(slug: '/phigros')!.plainText, contains('旧版正文'));

      body = '<p>新版正文，已完成修订。</p>';
      clock.advance(const Duration(minutes: 11));
      final before = transport.requests.length;
      final outcome = await sync.revalidate('/phigros');

      expect(outcome.kind, ArticleOutcomeKind.fetched);
      expect(transport.requests.length, before + 1);
      final saved = db.loadDocument(slug: '/phigros')!;
      expect(saved.plainText, contains('新版正文'));
      expect(saved.plainText, isNot(contains('旧版正文')));
    });

    test('首页最近编辑标记触发验证', () async {
      final transport = editable();
      final sync = syncFor(transport);
      await sync.bootstrap(force: true);
      await sync.open('/phigros');
      final id = db.findIndexBySlug('/phigros')!.id!;
      expect(db.documentNeedsRevalidate(id), isFalse);

      expect(db.markDocumentNeedsRevalidate('/phigros'), isTrue);
      final before = transport.requests.length;
      final outcome = await sync.revalidate('/phigros');
      expect(outcome.kind, ArticleOutcomeKind.fetched);
      expect(transport.requests.length, before + 1);
      expect(db.documentNeedsRevalidate(id), isFalse, reason: '写入后清除标记');
    });

    test('sitemap 水位晚于缓存时触发验证', () async {
      final transport = editable();
      final sync = syncFor(transport);
      await sync.bootstrap(force: true);
      await sync.open('/phigros');

      // 模拟增量同步发现该词条 lastmod 前进。
      final entry = db.findIndexBySlug('/phigros')!;
      db.updateLastModifiedHints(<String, DateTime?>{
        entry.slug: clock.now().add(const Duration(hours: 1)),
      });
      final before = transport.requests.length;
      final outcome = await sync.revalidate('/phigros');
      expect(outcome.kind, ArticleOutcomeKind.fetched);
      expect(transport.requests.length, before + 1);
    });

    test('上游 404 时删除缓存并标记 missing', () async {
      final transport = editable();
      final sync = syncFor(transport);
      await sync.bootstrap(force: true);
      await sync.open('/phigros');
      final id = db.findIndexBySlug('/phigros')!.id!;
      expect(db.hasDocument(id), isTrue);

      final gone = FakeTransport((HttpRequestSpec spec) {
        if (spec.url.path == '/all:all') return _ok(_indexHtml(defaultRows()));
        if (spec.url.path == '/sitemap.xml') {
          return _ok(_sitemapXml(defaultRows()));
        }
        return _notFound();
      });
      final sync2 = syncFor(gone);
      final outcome = await sync2.revalidate('/phigros', force: true);
      expect(outcome.kind, ArticleOutcomeKind.missing);
      expect(db.hasDocument(id), isFalse, reason: '删除后不得继续提供旧正文');
      expect(db.findIndexBySlug('/phigros')!.state, ArticleState.missing);
    });

    test('验证失败保留有效缓存', () async {
      var fail = false;
      final transport = FakeTransport((HttpRequestSpec spec) {
        if (spec.url.path == '/all:all') return _ok(_indexHtml(defaultRows()));
        if (spec.url.path == '/sitemap.xml') {
          return _ok(_sitemapXml(defaultRows()));
        }
        if (fail) {
          return HttpResponseData(
            statusCode: 500,
            headers: const <String, String>{},
            bodyBytes: const <int>[],
            finalUrl: spec.url,
          );
        }
        return _ok(_articleHtml(
          title: 'Phigros（发现的音乐游戏）',
          tags: const <String>['发现', '游戏'],
          pageId: 1470260573,
          body: '<p>可用的旧缓存。</p>',
        ));
      });
      final sync = syncFor(transport);
      await sync.bootstrap(force: true);
      await sync.open('/phigros');
      fail = true;
      final outcome = await sync.revalidate('/phigros', force: true);
      expect(outcome.kind, ArticleOutcomeKind.cached);
      expect(outcome.errorCode, isNotNull);
      expect(outcome.article!.plainText, contains('可用的旧缓存'));
      final again = await sync.open('/phigros', offline: true);
      expect(again.kind, ArticleOutcomeKind.cached);
    });

    test('并发验证同一词条只发一次请求', () async {
      final transport = editable();
      final sync = syncFor(transport);
      await sync.bootstrap(force: true);
      await sync.open('/phigros');
      final before = transport.requests.length;
      final results = await Future.wait(<Future<ArticleOutcome>>[
        sync.revalidate('/phigros', force: true),
        sync.revalidate('/phigros', force: true),
      ]);
      expect(results.every((ArticleOutcome item) =>
          item.kind == ArticleOutcomeKind.fetched), isTrue);
      expect(transport.requests.length, before + 1);
    });
  });

  group('增量同步', () {
    test('只抓取 lastmod 有新值的候选', () async {
      final transport = upstream();
      final sync = syncFor(transport);
      await sync.bootstrap(force: true);
      final before = transport.requests.length;

      // sitemap 没有更新：无候选、无正文请求。
      final noChange = await sync.incremental();
      expect(noChange.candidates, 0);
      expect(noChange.requests, 1);
      expect(transport.requests.length, before + 1);

      clock.advance(const Duration(hours: 1));
      final updated = upstream(rows: <Row>[
        Row('/phigros', 'Phigros（发现的音乐游戏）', <String>['发现', '游戏'],
            lastmod: DateTime.utc(2026, 12, 12), pageId: 1470260573),
        defaultRows()[1],
      ]);
      final sync2 = syncFor(updated);
      final report = await sync2.incremental();
      expect(report.candidates, 1);
      expect(report.succeeded, 1);
      expect(report.failed, 0);
    });

    test('sitemap 大量缺失时中止，不标记 missing', () async {
      final sync = syncFor(upstream());
      await sync.bootstrap(force: true);
      final trimmed = upstream(rows: <Row>[]);
      final sync2 = syncFor(trimmed);
      final report = await sync2.incremental();
      expect(report.outcome, SyncOutcome.failed);
      expect(db.countByState().containsKey('missing'), isFalse);
      expect(db.countIndex(), 2);
    });

    test('少量消失标记 missing，但不删除收藏', () async {
      final sync = syncFor(upstream());
      await sync.bootstrap(force: true);
      final id = db.findIndexBySlug('/thecreepyeye-gif')!.id!;
      db.addBookmark(id, note: '保留');

      // 只有 1/2 消失时超过 10% 阈值，先扩大到 20 条再验证。
      final rows = <Row>[
        for (var i = 0; i < 20; i++)
          Row('/filler-$i', '填充词条 $i', <String>['发现'],
              lastmod: DateTime.utc(2026, 12, 1)),
        defaultRows()[0],
      ];
      final syncBulk = syncFor(upstream(rows: rows));
      await syncBulk.bootstrap(force: true);
      db.addBookmark(db.findIndexBySlug('/filler-0')!.id!);

      final reduced = <Row>[
        for (var i = 1; i < 20; i++)
          Row('/filler-$i', '填充词条 $i', <String>['发现'],
              lastmod: DateTime.utc(2026, 12, 1)),
        defaultRows()[0],
      ];
      final sync2 = syncFor(upstream(rows: reduced));
      final report = await sync2.incremental();
      expect(report.outcome, SyncOutcome.ok);
      expect(db.findIndexBySlug('/filler-0')!.state, ArticleState.missing);
      expect(db.listBookmarks(), isNotEmpty, reason: '收藏不因上游消失而删除');
    });
  });

  group('预算', () {
    test('关闭每日总量限制后继续计数但不拒绝请求', () {
      final budget = RequestBudget(database: db, clock: clock);
      expect(budget.enabled, isTrue);
      budget.setDailyLimit(null);
      expect(budget.enabled, isFalse);
      for (var i = 0; i < 200; i++) {
        budget.consume();
      }
      expect(budget.used, 200, reason: '关闭限制仍记录真实请求次数');
      expect(budget.remaining, greaterThan(1000));

      // 重新开启后沿用真实账本，不重置、不伪造。
      budget.setDailyLimit(120);
      expect(budget.used, 200);
      expect(budget.remaining, -80);
      expect(() => budget.consume(), throwsA(isA<BudgetExhaustedError>()));
    });

    test('预算已耗尽时 bootstrap 失败且不写入任何数据', () async {
      final sync = syncFor(upstream(), limit: 1);
      // 预算只有 1，先手动用完。
      expect(db.consumeBudget(RequestBudget.formatDay(clock.now()), 1), isTrue);
      await expectLater(
          sync.bootstrap(force: true), throwsA(isA<BudgetExhaustedError>()));
      expect(db.countIndex(), 0);
    });

    test('sitemap 阶段预算不足时降级为 partial，索引已写入', () async {
      final sync = syncFor(upstream(), limit: 2);
      // 只留 1 次给索引页，sitemap 因预算耗尽被跳过。
      expect(db.consumeBudget(RequestBudget.formatDay(clock.now()), 2), isTrue);
      final report = await sync.bootstrap(force: true);
      expect(report.outcome, SyncOutcome.partial);
      expect(db.countIndex(), 2);
    });

    test('按需抓取在预算耗尽时降级而不是崩溃', () async {
      final transport = upstream();
      final sync = syncFor(transport, limit: 2);
      await sync.bootstrap(force: true); // 恰好用掉 2 次
      final outcome = await sync.open('/phigros');
      expect(outcome.kind, ArticleOutcomeKind.degraded);
      expect(outcome.message, contains('budget'));
    });
  });

  group('仓库接口', () {
    Future<LmWikiRepositoryImpl> repoFor(FakeTransport transport) async {
      final scheduler = schedulerFor(transport);
      final sync = SyncCoordinator(
          database: db, scheduler: scheduler, baseUrl: baseUrl, clock: clock);
      final repository = LmWikiRepositoryImpl(
        database: db,
        scheduler: scheduler,
        sync: sync,
        budget: RequestBudget(database: db, clock: clock),
        clock: clock,
      );
      await repository.syncIndex();
      return repository;
    }

    test('受限词条返回无 blocks 的视图', () async {
      final repository = await repoFor(upstream(rows: <Row>[
        Row('/secret', '受限词条', <String>['成人']),
        ...defaultRows(),
      ]));
      final view = await repository.openArticle('/secret');
      expect(view, isA<RestrictedArticleView>());
      expect((view as RestrictedArticleView).reasons, isNotEmpty);
      expect(view.title, '受限词条');
    });

    test('收藏与阅读历史', () async {
      final repository = await repoFor(upstream());
      expect(repository.toggleBookmark('/phigros', note: '稍后读'), isTrue);
      expect(repository.listBookmarks().single.bookmark.note, '稍后读');
      expect(repository.toggleBookmark('/phigros'), isFalse);
      expect(repository.listBookmarks(), isEmpty);

      await repository.openArticle('/phigros');
      final history = repository.listHistory();
      expect(history.single.index?.slug, '/phigros');
      repository.clearHistory();
      expect(repository.listHistory(), isEmpty);
    });

    test('stats 暴露诊断信息', () async {
      final repository = await repoFor(upstream());
      final stats = repository.stats();
      expect(stats['articles'], 2);
      expect(stats['schemaVersion'], 3);
      expect(stats['budgetLimit'], 120);
    });

    test('离线同步被跳过', () async {
      final repository = await repoFor(upstream());
      final report = await repository.syncIndex(offline: true);
      expect(report.outcome, SyncOutcome.skipped);
      expect(report.requests, 0);
    });
  });
}
