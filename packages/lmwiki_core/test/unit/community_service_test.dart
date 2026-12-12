/// 社区只读服务测试（P5-01..P5-03）。
///
/// 使用真实页面夹具 + 模拟传输：断言请求次数、缓存 TTL、离线回退与
/// 「不写数据库」的边界，不产生真实网络流量。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:test/test.dart';

const String _dir = '../../research/fixtures/community';
final Uri _base = Uri.parse('https://lostmedia.wikidot.com');

class _Clock implements Clock {
  DateTime _now = DateTime.utc(2026, 12, 12, 8);

  void advance(Duration duration) => _now = _now.add(duration);

  @override
  DateTime now() => _now;
}

class _Transport implements HttpTransport {
  _Transport(this.handler);

  final FutureOr<HttpResponseData> Function(Uri url) handler;
  final List<Uri> requests = <Uri>[];

  @override
  Future<HttpResponseData> send(HttpRequestSpec spec,
      {CancelToken? cancelToken}) async {
    requests.add(spec.url);
    return handler(spec.url);
  }

  @override
  void close() {}
}

String _fixture(String name) => File('$_dir/$name').readAsStringSync();

HttpResponseData _html(String body, Uri url) => HttpResponseData(
      statusCode: 200,
      headers: const <String, String>{
        'content-type': 'text/html; charset=utf-8'
      },
      bodyBytes: utf8.encode(body),
      finalUrl: url,
    );

void main() {
  late Directory dir;
  late LmWikiDatabase db;
  late _Clock clock;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('lmwiki_community');
    db = LmWikiDatabase.open('${dir.path}/lmwiki.db');
    clock = _Clock();
  });

  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  CommunityService serviceFor(_Transport transport) => CommunityService(
        scheduler: RequestScheduler(
          transport: transport,
          budget: RequestBudget(database: db, clock: clock, dailyLimit: 60),
          clock: clock,
          sleeper: _NoopSleeper(),
          minInterval: Duration.zero,
        ),
        baseUrl: _base,
        clock: clock,
      );

  test('论坛首页只请求一次并命中缓存', () async {
    final transport = _Transport(
      (Uri url) => _html(_fixture('forum_start.html'), url),
    );
    final service = serviceFor(transport);
    final first = await service.loadForumIndex();
    expect(first.groups, isNotEmpty);
    expect(transport.requests.single.path, '/forum/start');

    final second = await service.loadForumIndex();
    expect(second, same(first));
    expect(transport.requests, hasLength(1), reason: '10 分钟内不重复请求');
  });

  test('板块与主题按 id 构造地址，各一次请求', () async {
    final transport = _Transport((Uri url) {
      if (url.path.startsWith('/forum/c-')) {
        return _html(_fixture('forum_category.html'), url);
      }
      return _html(_fixture('forum_thread.html'), url);
    });
    final service = serviceFor(transport);

    final category = await service.loadCategory(8005749);
    expect(category.threads, hasLength(20));
    expect(transport.requests.last.path, '/forum/c-8005749');

    final thread = await service.loadThread(18342767);
    expect(thread.posts, hasLength(3));
    expect(transport.requests.last.path, '/forum/t-18342767');
    expect(transport.requests, hasLength(2));
  });

  test('用户资料合并成员列表，且不写数据库', () async {
    final transport = _Transport((Uri url) {
      if (url.host == 'www.wikidot.com') {
        return _html(_fixture('user_info.html'), url);
      }
      return _html(_fixture('members.html'), url);
    });
    final service = serviceFor(transport);
    final before = db.countByTier();

    const ref = UserReference(
      name: 'H_W',
      profileUrl: 'https://www.wikidot.com/user:info/h-w',
    );
    final profile = await service.loadUserProfile(ref);
    expect(profile.ref.name, 'H_W');
    expect(profile.registeredAt, DateTime.utc(2022, 6, 28, 4, 9, 36));
    expect(profile.joinedSiteAt, DateTime.utc(2024, 4, 27, 5, 20, 57));
    expect(profile.isSiteMember, isTrue);
    expect(profile.ref.avatarUrl, contains('avatar.php'));

    expect(transport.requests, hasLength(2));
    expect(transport.requests.first.host, 'www.wikidot.com');
    expect(transport.requests.first.path, '/user:info/h-w');
    expect(transport.requests.last.path, '/system:members');
    expect(db.countByTier(), before, reason: '社区数据不得落库');

    // 1 小时内再次打开：资料与成员列表都命中缓存。
    await service.loadUserProfile(ref);
    expect(transport.requests, hasLength(2));
  });

  test('没有 profileUrl 时拒绝，不发请求也不猜测地址', () async {
    final transport = _Transport(
      (Uri url) => _html(_fixture('user_info.html'), url),
    );
    final service = serviceFor(transport);
    await expectLater(
      service.loadUserProfile(const UserReference(name: 'H_W')),
      throwsA(isA<InvalidInputError>()),
    );
    expect(transport.requests, isEmpty);
  });

  test('拒绝站外或非用户主页地址，且不消耗请求', () async {
    final transport = _Transport(
      (Uri url) => _html(_fixture('user_info.html'), url),
    );
    final service = serviceFor(transport);
    for (final url in <String>[
      'https://www.wikidot.com/doc:api',
      'https://evil.example/user:info/h-w',
      'javascript:alert(1)',
    ]) {
      await expectLater(
        service.loadUserProfile(
          UserReference(name: 'H_W', profileUrl: url),
        ),
        throwsA(isA<InvalidInputError>()),
        reason: url,
      );
    }
    expect(transport.requests, isEmpty);
  });

  test('离线时返回已缓存快照；无缓存时明确报离线', () async {
    final transport = _Transport(
      (Uri url) => _html(_fixture('forum_thread.html'), url),
    );
    final service = serviceFor(transport);
    expect(
      () => service.loadThread(18342767, offline: true),
      throwsA(isA<NetworkUnavailableError>()),
    );

    final online = await service.loadThread(18342767);
    final offline = await service.loadThread(18342767, offline: true);
    expect(offline, same(online));
    expect(transport.requests, hasLength(1));
  });

  test('论坛快照 10 分钟后过期并重新请求', () async {
    final transport = _Transport(
      (Uri url) => _html(_fixture('forum_thread.html'), url),
    );
    final service = serviceFor(transport);
    await service.loadThread(18342767);
    clock.advance(const Duration(minutes: 11));
    await service.loadThread(18342767);
    expect(transport.requests, hasLength(2));
  });
}

class _NoopSleeper implements Sleeper {
  @override
  Future<void> sleep(Duration duration) async {}
}
