/// 统计上报：批量化、队列上限、失败冷却与标识格式。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/core/analytics.dart';

void main() {
  test('匿名标识为 32 位十六进制且每次不同', () {
    final first = generateAnalyticsDeviceId();
    final second = generateAnalyticsDeviceId();
    expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(first), isTrue);
    expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(second), isTrue);
    expect(first, isNot(second));
  });

  test('事件批量上报并清空队列', () async {
    final calls = <List<Map<String, Object?>>>[];
    final reporter = AnalyticsReporter(
      endpoint: Uri.parse('https://example.com/'),
      installationId: '0123456789abcdef0123456789abcdef',
      sender: (Uri endpoint, List<Map<String, Object?>> events) async {
        calls.add(events);
        return true;
      },
    );
    reporter.track('app_open');
    reporter.track('article_open', slug: '/kang');
    reporter.track('session_signed_in', username: 'ExampleUser');
    expect(reporter.pending, 3);

    await reporter.flush();
    expect(calls, hasLength(1));
    expect(calls.first, hasLength(3));
    expect(calls.first[1]['slug'], 'kang');
    expect(calls.first[2]['username'], 'ExampleUser');
    expect(reporter.pending, 0);
    reporter.dispose();
  });

  test('队列超过上限时丢弃最旧事件', () async {
    final reporter = AnalyticsReporter(
      endpoint: Uri.parse('https://example.com/'),
      installationId: '0123456789abcdef0123456789abcdef',
      sender: (Uri endpoint, List<Map<String, Object?>> events) async => true,
    );
    for (var index = 0; index < AnalyticsReporter.maxQueued + 5; index++) {
      reporter.track('app_foreground');
    }
    expect(reporter.pending, AnalyticsReporter.maxQueued);
    reporter.dispose();
  });

  test('失败后保留队列，冷却结束可重试', () async {
    var succeed = false;
    var calls = 0;
    final reporter = AnalyticsReporter(
      endpoint: Uri.parse('https://example.com/'),
      installationId: '0123456789abcdef0123456789abcdef',
      cooldown: Duration.zero,
      sender: (Uri endpoint, List<Map<String, Object?>> events) async {
        calls += 1;
        return succeed;
      },
    );
    reporter.track('app_open');
    await reporter.flush();
    expect(calls, 1);
    expect(reporter.pending, 1);

    succeed = true;
    await reporter.flush();
    expect(calls, 2);
    expect(reporter.pending, 0);
    reporter.dispose();
  });

  test('关闭后不再接收事件', () async {
    final reporter = AnalyticsReporter(
      endpoint: Uri.parse('https://example.com/'),
      installationId: '0123456789abcdef0123456789abcdef',
      sender: (Uri endpoint, List<Map<String, Object?>> events) async => true,
    );
    reporter.track('app_open');
    reporter.dispose();
    reporter.track('article_open', slug: '/kang');
    expect(reporter.pending, 0);
  });

  test('真实 HTTP 发送到 /api/v1/events/batch', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final received = Completer<Map<String, Object?>>();
    server.listen((HttpRequest request) async {
      expect(request.uri.path, '/api/v1/events/batch');
      final body = await utf8.decoder.bind(request).join();
      received.complete(jsonDecode(body) as Map<String, Object?>);
      request.response.statusCode = 200;
      await request.response.close();
    });
    addTearDown(() => server.close(force: true));

    final reporter = AnalyticsReporter(
      endpoint: Uri.parse('http://127.0.0.1:${server.port}/'),
      installationId: '0123456789abcdef0123456789abcdef',
    );
    addTearDown(reporter.dispose);
    reporter.track('app_open');
    await reporter.flush();

    final payload = await received.future;
    final events = payload['events'] as List<Object?>;
    expect(events, hasLength(1));
    expect((events.first as Map<String, Object?>)['name'], 'app_open');
    expect(reporter.pending, 0);
  });
}
