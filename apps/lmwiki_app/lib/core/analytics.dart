/// 使用统计上报（ADR 0031）。
///
/// 约束：
/// - 只有用户同意隐私政策并开启统计后才创建上报器；
/// - 只上报事件名、版本、平台、词条 slug 与 Wikidot 公开用户名；
/// - 不上报正文、搜索词、Cookie、凭据或 IP；
/// - 队列只在内存中，失败不立即重试，避免形成请求风暴。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../app/app_info.dart';

/// 生成匿名安装标识：16 字节随机数的十六进制串，不使用任何硬件标识。
String generateAnalyticsDeviceId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  return bytes
      .map((int byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
}

/// 上报函数签名；测试注入以验证批量与失败行为。
typedef AnalyticsSender =
    Future<bool> Function(Uri endpoint, List<Map<String, Object?>> events);

final class AnalyticsEvent {
  const AnalyticsEvent({required this.name, this.username, this.slug});

  final String name;
  final String? username;
  final String? slug;

  Map<String, Object?> toJson(String installationId) => <String, Object?>{
    'installation_id': installationId,
    'name': name,
    'app_version': AppInfo.version,
    'platform': Platform.operatingSystem,
    if (username != null) 'username': username,
    if (slug != null) 'slug': slug!.replaceFirst(RegExp(r'^/+'), ''),
  };
}

final class AnalyticsReporter {
  AnalyticsReporter({
    required this.endpoint,
    required this.installationId,
    AnalyticsSender? sender,
    this.debounce = const Duration(seconds: 3),
    this.cooldown = const Duration(minutes: 2),
  }) : _sender = sender ?? _post;

  static const int maxQueued = 40;
  static const int maxBatch = 20;

  final String installationId;
  final Uri endpoint;
  final Duration debounce;
  final Duration cooldown;
  final AnalyticsSender _sender;

  final List<AnalyticsEvent> _queue = <AnalyticsEvent>[];
  Timer? _timer;
  DateTime? _cooldownUntil;
  bool _sending = false;
  bool _disposed = false;

  int get pending => _queue.length;

  void track(String name, {String? username, String? slug}) {
    if (_disposed) return;
    if (_queue.length >= maxQueued) _queue.removeAt(0);
    _queue.add(
      AnalyticsEvent(name: name, username: username, slug: slug),
    );
    _schedule();
  }

  void _schedule() {
    if (_disposed || _timer != null) return;
    _timer = Timer(debounce, () {
      _timer = null;
      unawaited(flush());
    });
  }

  Future<void> flush() async {
    if (_disposed || _sending || _queue.isEmpty) return;
    final now = DateTime.now();
    final cooldownUntil = _cooldownUntil;
    if (cooldownUntil != null && now.isBefore(cooldownUntil)) return;

    final batch = _queue.take(maxBatch).toList(growable: false);
    _sending = true;
    bool ok;
    try {
      if (kDebugMode) {
        debugPrint(
          'analytics: send ${batch.length} -> ${_batchUri(endpoint)}',
        );
      }
      ok = await _sender(
        endpoint,
        batch
            .map((AnalyticsEvent event) => event.toJson(installationId))
            .toList(growable: false),
      );
    } catch (error) {
      if (kDebugMode) debugPrint('analytics: send error $error');
      ok = false;
    } finally {
      _sending = false;
    }
    if (_disposed) return;

    if (ok) {
      _queue.removeRange(0, min(batch.length, _queue.length));
      _cooldownUntil = null;
      if (_queue.isNotEmpty) _schedule();
      return;
    }
    // 失败后冷却，交由下一次前台或新事件触发，不在这里循环重试。
    _cooldownUntil = DateTime.now().add(cooldown);
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _queue.clear();
  }

  static Future<bool> _post(
    Uri endpoint,
    List<Map<String, Object?>> events,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      final uri = _batchUri(endpoint);
      final request = await client.postUrl(uri);
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(<String, Object?>{'events': events}));
      final response = await request.close().timeout(
        const Duration(seconds: 12),
      );
      await response.drain<void>();
      if (kDebugMode) {
        debugPrint('analytics: status ${response.statusCode}');
      }
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (error) {
      if (kDebugMode) debugPrint('analytics: post error $error');
      return false;
    } finally {
      client.close(force: true);
    }
  }

  static Uri _batchUri(Uri endpoint) {
    final base = endpoint.path.isEmpty || endpoint.path.endsWith('/')
        ? endpoint.path
        : '${endpoint.path}/';
    return endpoint.replace(path: '${base}api/v1/events/batch', query: null);
  }
}
