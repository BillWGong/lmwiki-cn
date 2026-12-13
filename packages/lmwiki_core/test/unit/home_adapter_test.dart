/// 首页模块解析测试（P4-01）。
///
/// 夹具为真实抓取的站内首页（`research/.cache/raw`），不联网。
library;

import 'dart:io';

import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:lmwiki_core/src/upstream/home_snapshot_codec.dart';
import 'package:test/test.dart';

void main() {
  late HomeSnapshot snapshot;

  setUpAll(() {
    final html = File('test/fixtures/home_start.html').readAsStringSync();
    snapshot = const HomeAdapter().parse(
      html,
      baseUrl: Uri.parse('https://lostmedia.wikidot.com/'),
      fetchedAt: DateTime.utc(2026, 12, 12),
    );
  });

  test('统计条解析出三个真实数字', () {
    expect(snapshot.stats.totalArticles, 1315);
    expect(snapshot.stats.weeklyCreated, 8);
    expect(snapshot.stats.workingArticles, 9);
  });

  test('最新发现保留月份、日期、词条、参与者与原始措辞', () {
    expect(snapshot.found, isNotEmpty);
    final first = snapshot.found.first;
    expect(first.slug, '/liyuace-zao-qi-shi-pin');
    expect(first.title, contains('鲤鱼Ace早期视频'));
    expect(first.monthLabel, '2026年12月');
    expect(first.dateLabel, '12月8日');
    expect(first.phrase, '发现了部分');
    expect(first.actors, <String>['NICKNICK NICK']);
    expect(first.url, 'https://lostmedia.wikidot.com/liyuace-zao-qi-shi-pin');
  });

  test('最新发现按日期倒序，跨年与缺失日期不推断', () {
    final html = '''
<html><body><div id="page-content">
  <div class="found-month"><div class="list-pages-item">
    <h2>2025年12月</h2>
    <ul>
      <li><strong>12月30日</strong>，<a href="/old">旧记录</a>被 A 发现。</li>
      <li><a href="/undated">无日期记录</a>被 B 发现。</li>
    </ul>
  </div></div>
  <div class="found-month"><div class="list-pages-item">
    <h2>2026年1月</h2>
    <ul>
      <li><strong>1月2日</strong>，<a href="/new">新记录</a>被 C 发现。</li>
    </ul>
  </div></div>
</div></body></html>
''';
    final parsed = const HomeAdapter().parse(
      html,
      baseUrl: Uri.parse('https://lostmedia.wikidot.com/'),
      fetchedAt: DateTime.utc(2026, 1, 3),
    );
    expect(
      parsed.found.map((HomeFoundEntry e) => e.slug).toList(),
      <String>['/new', '/old', '/undated'],
    );
  });

  test('最新发现同时存在「发现」「发现了部分」两种措辞', () {
    final phrases = snapshot.found.map((HomeFoundEntry e) => e.phrase).toSet();
    expect(phrases, contains('发现'));
    expect(phrases, contains('发现了部分'));
  });

  test('全站通告解析标题、链接、UTC 时间、作者与摘要', () {
    expect(snapshot.notices, isNotEmpty);
    final notice = snapshot.notices.first;
    expect(notice.title, '吉祥物最终选定');
    expect(notice.slug, '/notice:56');
    expect(notice.author, 'IDOMOY');
    expect(notice.publishedAt, isNotNull);
    expect(notice.publishedAt!.isUtc, isTrue);
    expect(notice.summary, isNotEmpty);
  });

  test('最近创建带标签，可用于本地分级过滤', () {
    expect(snapshot.recentCreated, isNotEmpty);
    final first = snapshot.recentCreated.first;
    expect(first.slug, '/swaneeriverbeatles');
    expect(first.tags, contains('丢失'));
    expect(
      snapshot.recentCreated
          .every((HomeRecentCreated e) => e.slug.startsWith('/')),
      isTrue,
    );
  });

  test('最近的编辑带完整用户引用（userId、头像、主页）', () {
    expect(snapshot.recentEdits, isNotEmpty);
    final first = snapshot.recentEdits.first;
    expect(first.slug, '/thecreepyeye-gif');
    expect(first.title, contains('TheCreepyEye.gif'));
    expect(first.editedAt, isNotNull);
    expect(first.editedAt!.isUtc, isTrue);
    expect(first.editor.name, 'H_W');
    expect(first.editor.userId, 8108397);
    expect(
      first.editor.avatarUrl,
      'https://www.wikidot.com/avatar.php?userid=8108397&size=small&v=827a4dfa29723ed7877e9a980cd0748b',
    );
    expect(first.editor.profileUrl, 'https://www.wikidot.com/user:info/h-w');
    expect(first.editor.karmaUrl, contains('userkarma.php?u=8108397'));
  });

  test('真实首页没有缺失模块', () {
    expect(snapshot.missingModules, isEmpty);
  });

  test('首页快照可编码、解码，预算耗尽后可恢复完整内容', () {
    final encoded = encodeHomeSnapshot(snapshot);
    final restored = decodeHomeSnapshot(encoded);

    expect(restored, isNotNull);
    expect(restored!.stats.totalArticles, snapshot.stats.totalArticles);
    expect(restored.found.length, snapshot.found.length);
    expect(restored.found.first.title, snapshot.found.first.title);
    expect(restored.found.first.actors, snapshot.found.first.actors);
    expect(restored.notices.length, snapshot.notices.length);
    expect(
        restored.notices.first.publishedAt, snapshot.notices.first.publishedAt);
    expect(restored.recentCreated.length, snapshot.recentCreated.length);
    expect(
        restored.recentCreated.first.tags, snapshot.recentCreated.first.tags);
    expect(restored.recentEdits.length, snapshot.recentEdits.length);
    expect(restored.recentEdits.first.editor.name,
        snapshot.recentEdits.first.editor.name);
    expect(restored.recentEdits.first.editedAt,
        snapshot.recentEdits.first.editedAt);
    expect(restored.fetchedAt, snapshot.fetchedAt);
    expect(restored.sourceUrl, snapshot.sourceUrl);
  });

  test('损坏的首页快照返回 null，不抛出异常', () {
    expect(decodeHomeSnapshot('not-json'), isNull);
    expect(decodeHomeSnapshot('{"version":99}'), isNull);
  });

  test('缺少 #page-content 时抛结构变化错误', () {
    expect(
      () => const HomeAdapter().parse(
        '<html><body>no content</body></html>',
        baseUrl: Uri.parse('https://lostmedia.wikidot.com/'),
        fetchedAt: DateTime.utc(2026, 12, 12),
      ),
      throwsA(isA<UpstreamStructureChangedError>()),
    );
  });

  test('模块缺失时记录到 missingModules 而不是抛错', () {
    final empty = const HomeAdapter().parse(
      '<html><body><div id="page-content"><p>暂无内容</p></div></body></html>',
      baseUrl: Uri.parse('https://lostmedia.wikidot.com/'),
      fetchedAt: DateTime.utc(2026, 12, 12),
    );
    expect(
        empty.missingModules,
        containsAll(<String>[
          'stats',
          'found',
          'notices',
          'recentCreated',
          'recentEdits',
        ]));
    expect(empty.isEmpty, isTrue);
  });

  test('随机词条只从 tier=normal 的本地索引取，不产生请求', () {
    final directory = Directory.systemTemp.createTempSync('lmwiki_home_random');
    addTearDown(() => directory.deleteSync(recursive: true));
    final database = LmWikiDatabase.open('${directory.path}/test.db');
    addTearDown(database.close);
    final at = DateTime.utc(2026, 12, 12);
    database.replaceIndexSnapshot(
      <ArticleIndexEntry>[
        ArticleIndexEntry(
          slug: '/normal-one',
          title: '正常词条',
          tags: const <String>['发现', '游戏'],
          tier: ContentTier.normal,
          primaryStatus: MediaStatus.found,
          mediaType: MediaType.game,
          indexedAt: at,
          lastSeenInIndex: at,
        ),
        ArticleIndexEntry(
          slug: '/restricted-one',
          title: '受限词条',
          tags: const <String>['成人内容', '视频'],
          tier: ContentTier.restricted,
          primaryStatus: MediaStatus.lost,
          mediaType: MediaType.video,
          indexedAt: at,
          lastSeenInIndex: at,
        ),
      ],
      snapshotAt: at,
    );
    for (var index = 0; index < 20; index++) {
      final entry = database.randomNormalIndexEntry();
      expect(entry, isNotNull);
      expect(entry!.slug, '/normal-one');
      expect(entry.tier, ContentTier.normal);
    }
  });
}
