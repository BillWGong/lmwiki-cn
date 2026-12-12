/// 调度器测试：单并发、间隔、合并、优先级、预算、重试、取消。
library;

import 'dart:async';
import 'dart:convert';

import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:test/test.dart';

class FakeClock implements Clock, Sleeper {
  FakeClock(this._now);

  DateTime _now;

  @override
  DateTime now() => _now.toUtc();

  @override
  Future<void> sleep(Duration duration) async {
    _now = _now.add(duration);
  }
}

class RecordedRequest {
  RecordedRequest(this.spec, this.at);
  final HttpRequestSpec spec;
  final DateTime at;
}

class FakeTransport implements HttpTransport {
  FakeTransport(this._handler);

  final Future<HttpResponseData> Function(HttpRequestSpec spec, int index)
      _handler;
  final List<RecordedRequest> requests = <RecordedRequest>[];
  DateTime Function()? clock;
  int concurrent = 0;
  int maxConcurrent = 0;
  bool closed = false;

  @override
  Future<HttpResponseData> send(HttpRequestSpec spec,
      {CancelToken? cancelToken}) async {
    final index = requests.length;
    requests
        .add(RecordedRequest(spec, clock?.call() ?? DateTime.now().toUtc()));
    concurrent += 1;
    if (concurrent > maxConcurrent) maxConcurrent = concurrent;
    try {
      return await _handler(spec, index);
    } finally {
      concurrent -= 1;
    }
  }

  @override
  void close() => closed = true;
}

HttpResponseData response(int status,
        {String body = 'ok',
        Map<String, String> headers = const <String, String>{}}) =>
    HttpResponseData(
      statusCode: status,
      headers: headers,
      bodyBytes: utf8.encode(body),
      finalUrl: Uri.parse('https://lostmedia.wikidot.com/test'),
    );

void main() {
  late LmWikiDatabase db;
  late FakeClock clock;

  setUp(() {
    db = LmWikiDatabase.openInMemory();
    clock = FakeClock(DateTime.utc(2026, 12, 11, 8));
  });
  tearDown(() => db.close());

  RequestScheduler schedulerFor(FakeTransport transport,
      {int limit = 120, int retries = 2}) {
    transport.clock = clock.now;
    return RequestScheduler(
      transport: transport,
      budget: RequestBudget(database: db, clock: clock, dailyLimit: limit),
      clock: clock,
      sleeper: clock,
      maxRetries: retries,
    );
  }

  HttpRequestSpec spec(String path,
          {ResourceKind kind = ResourceKind.article}) =>
      HttpRequestSpec(
        url: Uri.parse('https://lostmedia.wikidot.com$path'),
        kind: kind,
      );

  test('全局单并发且保持最小间隔', () async {
    final transport = FakeTransport((HttpRequestSpec spec, int index) async {
      await Future<void>.delayed(Duration.zero);
      return response(200);
    });
    final scheduler = schedulerFor(transport);
    await Future.wait(<Future<HttpResponseData>>[
      scheduler.fetch(spec('/a')),
      scheduler.fetch(spec('/b')),
      scheduler.fetch(spec('/c')),
    ]);
    expect(transport.maxConcurrent, 1);
    expect(transport.requests.length, 3);
    for (var i = 1; i < transport.requests.length; i++) {
      final gap =
          transport.requests[i].at.difference(transport.requests[i - 1].at);
      expect(gap, greaterThanOrEqualTo(const Duration(milliseconds: 1200)));
    }
  });

  test('同 URL 并发请求合并为一次传输', () async {
    final gate = Completer<void>();
    final transport = FakeTransport((HttpRequestSpec spec, int index) async {
      await gate.future;
      return response(200, body: 'shared');
    });
    final scheduler = schedulerFor(transport);
    final first = scheduler.fetch(spec('/same'));
    final second = scheduler.fetch(spec('/same'));
    gate.complete();
    final results =
        await Future.wait(<Future<HttpResponseData>>[first, second]);
    expect(transport.requests.length, 1);
    expect(results.every((HttpResponseData item) => item.statusCode == 200),
        isTrue);
  });

  test('交互请求优先于后台请求', () async {
    final gate = Completer<void>();
    final transport = FakeTransport((HttpRequestSpec spec, int index) async {
      if (index == 0) await gate.future;
      return response(200);
    });
    final scheduler = schedulerFor(transport);
    final blocker = scheduler.fetch(spec('/blocker'));
    final background = scheduler.fetch(spec('/background'),
        priority: RequestPriority.syncBackground);
    final interactive = scheduler.fetch(spec('/interactive'),
        priority: RequestPriority.userInteractive);
    gate.complete();
    await Future.wait(
        <Future<HttpResponseData>>[blocker, background, interactive]);
    expect(
      transport.requests
          .map((RecordedRequest item) => item.spec.url.path)
          .toList(),
      <String>['/blocker', '/interactive', '/background'],
    );
  });

  test('预算按实际网络请求计费，重试同样扣减', () async {
    final transport =
        FakeTransport((HttpRequestSpec spec, int index) async => response(500));
    final scheduler = schedulerFor(transport, limit: 2, retries: 2);
    await expectLater(
        scheduler.fetch(spec('/fail')), throwsA(isA<BudgetExhaustedError>()));
    expect(transport.requests.length, 2, reason: '预算 2 只能用 2 次尝试');
    expect(db.budgetUsed(RequestBudget.formatDay(clock.now())), 2);
    expect(scheduler.logicalRequests, 1);
    expect(scheduler.attempts, 2);
  });

  test('429 遵守 Retry-After 并重试', () async {
    final transport = FakeTransport((HttpRequestSpec spec, int index) async {
      if (index == 0) {
        return response(429, headers: <String, String>{'retry-after': '3'});
      }
      return response(200);
    });
    final scheduler = schedulerFor(transport);
    final result = await scheduler.fetch(spec('/limited'));
    expect(result.statusCode, 200);
    expect(transport.requests.length, 2);
    final gap = transport.requests[1].at.difference(transport.requests[0].at);
    expect(gap, greaterThanOrEqualTo(const Duration(seconds: 3)));
    expect(db.budgetUsed(RequestBudget.formatDay(clock.now())), 2);
  });

  test('5xx 重试后成功', () async {
    final transport = FakeTransport((HttpRequestSpec spec, int index) async {
      return index == 0 ? response(503) : response(200);
    });
    final scheduler = schedulerFor(transport);
    final result = await scheduler.fetch(spec('/flaky'));
    expect(result.statusCode, 200);
    expect(transport.requests.length, 2);
  });

  test('4xx 不重试', () async {
    final transport =
        FakeTransport((HttpRequestSpec spec, int index) async => response(404));
    final scheduler = schedulerFor(transport);
    await expectLater(
        scheduler.fetch(spec('/missing')), throwsA(isA<HttpStatusError>()));
    expect(transport.requests.length, 1);
  });

  test('排队中的取消不产生请求', () async {
    final gate = Completer<void>();
    final transport = FakeTransport((HttpRequestSpec spec, int index) async {
      if (index == 0) await gate.future;
      return response(200);
    });
    final scheduler = schedulerFor(transport);
    final blocker = scheduler.fetch(spec('/blocker'));
    final token = CancelToken();
    final cancelled = scheduler.fetch(spec('/cancel-me'), cancelToken: token);
    final expectation =
        expectLater(cancelled, throwsA(isA<RequestCancelledError>()));
    token.cancel();
    gate.complete();
    await blocker;
    await expectation;
    expect(transport.requests.map((RecordedRequest item) => item.spec.url.path),
        <String>['/blocker']);
  });

  test('超时按有界重试后失败', () async {
    final transport = FakeTransport((HttpRequestSpec spec, int index) async {
      throw const RequestTimeoutError();
    });
    final scheduler = schedulerFor(transport, retries: 1);
    await expectLater(
        scheduler.fetch(spec('/slow')), throwsA(isA<RequestTimeoutError>()));
    expect(transport.requests.length, 2);
  });

  test('明确断网不重试，只发出一次网络请求', () async {
    final transport = FakeTransport((HttpRequestSpec spec, int index) async {
      throw const NetworkUnavailableError(message: 'offline');
    });
    final scheduler = schedulerFor(transport, retries: 2);
    await expectLater(scheduler.fetch(spec('/offline')),
        throwsA(isA<NetworkUnavailableError>()));
    expect(transport.requests.length, 1);
    expect(scheduler.attempts, 1);
    expect(scheduler.logicalRequests, 1);
    expect(db.budgetUsed(RequestBudget.formatDay(clock.now())), 1);
  });

  test('超时在默认重试配置下最多重试一次', () async {
    final transport = FakeTransport((HttpRequestSpec spec, int index) async {
      throw const RequestTimeoutError();
    });
    final scheduler = schedulerFor(transport);
    await expectLater(
        scheduler.fetch(spec('/slow')), throwsA(isA<RequestTimeoutError>()));
    expect(transport.requests.length, 2);
  });

  test('关闭调度器会结束排队请求', () async {
    final transport = FakeTransport((HttpRequestSpec spec, int index) async {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      return response(200);
    });
    final scheduler = schedulerFor(transport);
    final first = scheduler.fetch(spec('/a'));
    final second = scheduler.fetch(spec('/b'));
    scheduler.close();
    await expectLater(second, throwsA(isA<RequestCancelledError>()));
    await first.catchError((Object error) => response(200));
    expect(transport.closed, isTrue);
  });
}
