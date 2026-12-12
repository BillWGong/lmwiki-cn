/// 真实上游集成测试（默认跳过）。
///
/// 只有显式设置 `LMWIKI_LIVE_TEST=1` 才会访问 lostmedia.wikidot.com，
/// 并且使用极低预算（≤6 次请求）与全局单并发 1.2s 间隔。
/// 不得在普通 `dart test` 中触发真实网络流量。
@TestOn('vm')
library;

import 'dart:io';

import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:test/test.dart';

void main() {
  final enabled = Platform.environment['LMWIKI_LIVE_TEST'] == '1';

  test(
    '真实上游：Bootstrap + 搜索 + 按需打开一篇（≤4 请求）',
    () async {
      final dir = Directory.systemTemp.createTempSync('lmwiki_live');
      addTearDown(() => dir.deleteSync(recursive: true));
      final db = LmWikiDatabase.open('${dir.path}/live.db');
      addTearDown(db.close);
      final budget = RequestBudget(database: db, dailyLimit: 6);
      final scheduler =
          RequestScheduler(transport: IoHttpTransport(), budget: budget);
      addTearDown(scheduler.close);
      final sync = SyncCoordinator(
        database: db,
        scheduler: scheduler,
        baseUrl: Uri.parse('https://lostmedia.wikidot.com'),
      );

      final report = await sync.bootstrap(force: true);
      expect(report.outcome, SyncOutcome.ok);
      expect(report.requests, lessThanOrEqualTo(2));
      expect(report.indexed, greaterThan(0));
      expect(scheduler.attempts, lessThanOrEqualTo(2));
      // 只断言「索引与上游当前规模一致」，不硬编码 1315。
      expect(db.countIndex(), report.indexed);

      final hits = SearchService(db).search(const SearchQuery(text: 'Phigros'));
      expect(hits.hits, isNotEmpty);

      final outcome = await sync.open('/phigros');
      expect(
        outcome.kind,
        anyOf(ArticleOutcomeKind.fetched, ArticleOutcomeKind.cached),
      );
      expect(outcome.article, isNotNull);
      expect(outcome.article!.blocks, isNotEmpty);
      expect(scheduler.attempts, lessThanOrEqualTo(4));

      // 预算账本与请求次数一致（每次实际请求计费）。
      expect(budget.used, scheduler.attempts);
      stdout.writeln('live: indexed=${report.indexed} '
          'requests=${scheduler.attempts} blocks=${outcome.article!.blocks.length}');
    },
    skip: enabled ? false : '设置 LMWIKI_LIVE_TEST=1 才会访问真实上游',
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    '真实上游：论坛与公开用户资料只读（≤5 请求）',
    () async {
      final dir = Directory.systemTemp.createTempSync('lmwiki_live_community');
      addTearDown(() => dir.deleteSync(recursive: true));
      final db = LmWikiDatabase.open('${dir.path}/live.db');
      addTearDown(db.close);
      final budget = RequestBudget(database: db, dailyLimit: 8);
      final scheduler =
          RequestScheduler(transport: IoHttpTransport(), budget: budget);
      addTearDown(scheduler.close);
      final community = CommunityService(
        scheduler: scheduler,
        baseUrl: Uri.parse('https://lostmedia.wikidot.com'),
      );

      final forum = await community.loadForumIndex();
      expect(forum.groups, isNotEmpty);
      expect(forum.groups.first.categories, isNotEmpty);

      final category = await community.loadCategory(8005749);
      expect(category.threads, isNotEmpty);
      expect(category.pageIndex, 1);

      final thread = await community.loadThread(18342767);
      expect(thread.posts, isNotEmpty);
      expect(thread.posts.first.author?.hasProfileLink, isTrue);

      final profile = await community.loadUserProfile(
        const UserReference(
          name: 'H_W',
          profileUrl: 'https://www.wikidot.com/user:info/h-w',
        ),
      );
      expect(profile.ref.name, isNotEmpty);
      expect(profile.registeredAt, isNotNull);
      expect(profile.ref.avatarUrl, contains('avatar.php'));

      // 逻辑请求 5 次；重试/重定向会让实际 attempts 略高，预算按实际请求计费。
      expect(scheduler.logicalRequests, lessThanOrEqualTo(5));
      expect(
          scheduler.attempts, greaterThanOrEqualTo(scheduler.logicalRequests));
      expect(budget.used, scheduler.attempts);
      stdout.writeln('live community: logical=${scheduler.logicalRequests} '
          'attempts=${scheduler.attempts} '
          'categories=${forum.groups.length} threads=${category.threads.length} '
          'posts=${thread.posts.length}');
    },
    skip: enabled ? false : '设置 LMWIKI_LIVE_TEST=1 才会访问真实上游',
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
