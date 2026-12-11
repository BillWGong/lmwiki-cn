/// 端到端集成测试：空库 → Bootstrap → 搜索 → 按需正文 → 缓存 → 用户数据 →
/// 重启 → 离线 → 上游更新 / 异常 → 内容政策一致性。
///
/// 上游由夹具 + 模拟传输提供，不产生真实网络流量；请求次数显式断言。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:test/test.dart';

final Uri _baseUrl = Uri.parse('https://lostmedia.wikidot.com');

class _Clock implements Clock, Sleeper {
  DateTime _now = DateTime.utc(2026, 12, 11, 8);

  void advance(Duration duration) => _now = _now.add(duration);

  @override
  DateTime now() => _now.toUtc();

  @override
  Future<void> sleep(Duration duration) async => _now = _now.add(duration);
}

class _Transport implements HttpTransport {
  _Transport(this.handler);

  final FutureOr<HttpResponseData> Function(HttpRequestSpec spec) handler;
  final List<String> paths = <String>[];

  @override
  Future<HttpResponseData> send(HttpRequestSpec spec,
      {CancelToken? cancelToken}) async {
    paths.add(spec.url.path);
    return handler(spec);
  }

  @override
  void close() {}
}

HttpResponseData _html(String body) => HttpResponseData(
      statusCode: 200,
      headers: const <String, String>{'content-type': 'text/html'},
      bodyBytes: utf8.encode(body),
      finalUrl: _baseUrl,
    );

HttpResponseData _status(int code, Uri url) => HttpResponseData(
      statusCode: code,
      headers: const <String, String>{},
      bodyBytes: const <int>[],
      finalUrl: url,
    );

String _page({
  required String title,
  required List<String> tags,
  required String content,
  required int pageId,
}) =>
    '''
<html><head><title>$title</title>
<script>WIKIREQUEST.info = {"pageId": $pageId, "siteId": 4979479};</script>
</head><body>
<div id="page-title">$title</div>
<div id="page-info">页面版本: 12</div>
$content
<div class="page-tags">${tags.map((String tag) => '<a href="/system:page-tags/tag/$tag">$tag</a>').join()}</div>
</body></html>
''';

void main() {
  late Directory dir;
  late String dbPath;
  late String phigrosContent;
  late String metroContent;
  late _Clock clock;
  late int requestCount;

  const phigrosSlug = '/phigros';
  const metroSlug = '/metro4';
  const phigrosTitle = 'Phigros（部分发现的下落式音乐游戏的多个版本；2020年-2019年）';
  const metroTitle = 'Metro4（地铁4）（部分发现的第一人称射击游戏；2019-2022年）';
  final phigrosTags = <String>['cn', '游戏', '起草中', '部分发现'];
  final metroTags = <String>['游戏', '部分发现'];

  setUp(() {
    dir = Directory.systemTemp.createTempSync('lmwiki_e2e');
    dbPath = '${dir.path}/lmwiki.db';
    phigrosContent =
        File('test/fixtures/articles/phigros.content.html').readAsStringSync();
    metroContent =
        File('test/fixtures/articles/metro4.content.html').readAsStringSync();
    clock = _Clock();
    requestCount = 0;
  });
  tearDown(() => dir.deleteSync(recursive: true));

  String indexHtml({DateTime? lastmod}) => '''
<html><body><div id="page-content"><table class="wiki-content-table">
<tr><td><a href="$phigrosSlug">$phigrosTitle</a></td><td><span class="article-link" style="/* ${phigrosTags.join(' ')} */">x</span></td></tr>
<tr><td><a href="$metroSlug">$metroTitle</a></td><td><span class="article-link" style="/* ${metroTags.join(' ')} */">x</span></td></tr>
</table></div></body></html>
''';

  String sitemapXml(
          {required DateTime phigrosMod, required DateTime metroMod}) =>
      '''
<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
<url><loc>https://lostmedia.wikidot.com$phigrosSlug</loc><lastmod>${phigrosMod.toUtc().toIso8601String()}</lastmod></url>
<url><loc>https://lostmedia.wikidot.com$metroSlug</loc><lastmod>${metroMod.toUtc().toIso8601String()}</lastmod></url>
</urlset>
''';

  _Transport transport({
    required DateTime phigrosMod,
    required DateTime metroMod,
    String? phigrosBody,
    List<String>? metroPageTags,
    int? metroStatus,
  }) =>
      _Transport((HttpRequestSpec spec) {
        requestCount += 1;
        switch (spec.url.path) {
          case '/all:all':
            return _html(indexHtml());
          case '/sitemap.xml':
            return _html(
                sitemapXml(phigrosMod: phigrosMod, metroMod: metroMod));
          case phigrosSlug:
            return _html(_page(
              title: phigrosTitle,
              tags: phigrosTags,
              content: phigrosBody == null
                  ? phigrosContent
                  : '<div id="page-content"><p>$phigrosBody</p></div>',
              pageId: 1470260573,
            ));
          case metroSlug:
            if (metroStatus != null) return _status(metroStatus, spec.url);
            return _html(_page(
              title: metroTitle,
              tags: metroPageTags ?? metroTags,
              content: metroContent,
              pageId: 1470167940,
            ));
          default:
            return _status(404, spec.url);
        }
      });

  LmWikiRepositoryImpl repositoryFor(_Transport upstream) {
    final db = LmWikiDatabase.open(dbPath);
    final budget = RequestBudget(database: db, clock: clock, dailyLimit: 60);
    final scheduler = RequestScheduler(
      transport: upstream,
      budget: budget,
      clock: clock,
      sleeper: clock,
    );
    final sync = SyncCoordinator(
      database: db,
      scheduler: scheduler,
      baseUrl: _baseUrl,
      clock: clock,
    );
    return LmWikiRepositoryImpl(
      database: db,
      scheduler: scheduler,
      sync: sync,
      budget: budget,
      clock: clock,
    );
  }

  test('12 步端到端验收', () async {
    final start = DateTime.utc(2026, 12, 11, 7);

    // 1. 空数据库
    var repository = repositoryFor(transport(
      phigrosMod: start,
      metroMod: start,
    ));
    expect(repository.stats()['articles'], 0);
    expect(repository.stats()['documents'], 0);

    // 2. 轻量 Bootstrap
    final bootstrap = await repository.syncIndex();
    expect(bootstrap.outcome, SyncOutcome.ok);
    expect(bootstrap.requests, 2, reason: '/all:all + sitemap.xml');

    // 3. 索引数量与上游数据一致（上游是 2 条夹具，不是线上 1315）
    expect(repository.stats()['articles'], 2);
    expect(bootstrap.indexed, 2);

    // 4. 搜索真实词条（标题搜索不需要正文）
    final titleHits =
        await repository.search(const SearchQuery(text: 'Phigros'));
    expect(titleHits.hits.single.slug, phigrosSlug);
    expect(repository.stats()['documents'], 0);

    // 5. 按需抓取一个允许展示的代表性词条
    final full = await repository.openArticle(phigrosSlug);
    expect(full, isA<FullArticleView>());
    final fullView = full as FullArticleView;
    expect(fullView.cached, isFalse);
    expect(fullView.license, contains('CC BY-SA'));
    expect(fullView.blocks, isNotEmpty);
    expect(fullView.sourceUrl, contains(phigrosSlug));

    // 6. 解析、持久化并重新读取
    expect(repository.stats()['documents'], 1);
    final again = await repository.openArticle(phigrosSlug);
    expect((again as FullArticleView).cached, isTrue);
    expect(again.blocks.length, fullView.blocks.length);

    // 7. 本地正文搜索（只覆盖已缓存正文）
    final bodyHits = await repository
        .search(const SearchQuery(text: 'Phigros', includeBody: true));
    expect(bodyHits.hits, isNotEmpty);
    expect(repository.stats()['documents'], 1);

    // 8. 收藏与阅读历史
    expect(repository.toggleBookmark(phigrosSlug, note: 'E2E'), isTrue);
    expect(repository.listBookmarks().single.entry?.slug, phigrosSlug);
    expect(repository.listHistory().single.index?.slug, phigrosSlug);

    // 9. 关闭并重新打开数据库
    repository.close();
    repository = repositoryFor(transport(
      phigrosMod: start,
      metroMod: start,
    ));
    expect(repository.stats()['articles'], 2);
    expect(repository.stats()['documents'], 1);
    expect(repository.listBookmarks().single.bookmark.note, 'E2E');

    // 10. 离线读取已有缓存
    final offline = await repository.openArticle(phigrosSlug, offline: true);
    expect((offline as FullArticleView).cached, isTrue);

    // 11. 模拟上游更新与同步异常
    clock.advance(const Duration(hours: 2));
    final changed = transport(
      phigrosMod: start.add(const Duration(hours: 1)),
      metroMod: start.add(const Duration(hours: 1)),
      phigrosBody: '更新的正文提到了新增的地铁线路考据。',
      metroStatus: 500,
    );
    repository.close();
    repository = repositoryFor(changed);
    final incremental = await repository.syncIndex(incremental: true);
    expect(incremental.candidates, 2);
    expect(incremental.succeeded, 1);
    expect(incremental.failed, 1);
    expect(incremental.outcome, SyncOutcome.partial);

    final updatedBody =
        await repository.search(const SearchQuery(text: '地铁线路考据'));
    expect(updatedBody.hits.single.slug, phigrosSlug);
    expect(updatedBody.bodyScopeOnly, isTrue);

    // 12. 内容政策与数据一致性：Metro4 页面标签变为受限
    clock.advance(const Duration(hours: 2));
    final gated = transport(
      phigrosMod: start.add(const Duration(hours: 2)),
      metroMod: start.add(const Duration(hours: 3)),
      phigrosBody: '更新的正文提到了新增的地铁线路考据。',
      metroPageTags: <String>['成人'],
    );
    repository.close();
    repository = repositoryFor(gated);
    await repository.syncIndex(incremental: true);

    final restricted = await repository.openArticle(metroSlug);
    expect(restricted, isA<RestrictedArticleView>());
    expect((restricted as RestrictedArticleView).reasons, isNotEmpty);

    final db = LmWikiDatabase.open(dbPath);
    addTearDown(db.close);
    final metroId = db.findIndexBySlug(metroSlug)!.id!;
    expect(db.hasDocument(metroId), isFalse, reason: '受限正文不得落盘');
    expect(db.getRestriction(metroId)?.isBlocked, isTrue);
    expect(db.listBookmarks(), isNotEmpty, reason: '用户数据不受上游影响');

    // 收藏的 phigros 仍可离线阅读，且正文更新已生效。
    final stillThere = await repository.openArticle(phigrosSlug, offline: true);
    expect((stillThere as FullArticleView).cached, isTrue);

    // 请求总数可审计：bootstrap 2 + 打开 1 + 增量 3 + 增量 3。
    expect(requestCount, lessThanOrEqualTo(12));
  });
}
