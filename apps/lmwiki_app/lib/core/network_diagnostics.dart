/// 网络端点注册表与用户主动触发的连通性诊断。
///
/// 只探测预置端点，不扫描词条正文里的任意外部链接；
/// 不读取 Cookie、账号或正文；诊断请求不计入每日阅读预算。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 端点归属。
enum EndpointKind { wiki, account, media, player, admin }

/// 一个可诊断的服务端点。
final class EndpointDefinition {
  const EndpointDefinition({
    required this.id,
    required this.name,
    required this.host,
    required this.path,
    required this.kind,
    this.probeHttp = true,
  });

  final String id;
  final String name;
  final String host;
  final String path;
  final EndpointKind kind;
  final bool probeHttp;

  Uri get uri => Uri.https(host, path);
}

/// 当前实际依赖的端点。新增前必须同步 `docs/NETWORK.md` 与域名白名单。
const List<EndpointDefinition> defaultEndpoints = <EndpointDefinition>[
  EndpointDefinition(
    id: 'wiki',
    name: '失传媒体中文维基',
    host: 'lostmedia.wikidot.com',
    path: '/robots.txt',
    kind: EndpointKind.wiki,
  ),
  EndpointDefinition(
    id: 'wikidot',
    name: 'Wikidot 账号与头像',
    host: 'www.wikidot.com',
    path: '/robots.txt',
    kind: EndpointKind.account,
  ),
  EndpointDefinition(
    id: 'wdfiles',
    name: '正文图片与附件',
    host: 'lostmedia.wdfiles.com',
    path: '/local--files/start/cn-logo-2.svg',
    kind: EndpointKind.media,
  ),
  EndpointDefinition(
    id: 'bilibili',
    name: '哔哩哔哩官方播放器',
    host: 'player.bilibili.com',
    path: '/player.html',
    kind: EndpointKind.player,
  ),
];

/// 一个端点的检测结果。
final class EndpointProbeResult {
  const EndpointProbeResult({
    required this.endpoint,
    required this.checkedAt,
    this.dnsMs,
    this.tcpMs,
    this.tlsMs,
    this.ttfbMs,
    this.totalMs,
    this.statusCode,
    this.error,
    this.skipped = false,
  });

  final EndpointDefinition endpoint;
  final DateTime checkedAt;
  final int? dnsMs;
  final int? tcpMs;
  final int? tlsMs;
  final int? ttfbMs;
  final int? totalMs;
  final int? statusCode;
  final String? error;
  final bool skipped;

  bool get ok => error == null && !skipped && (statusCode == null || (statusCode! >= 200 && statusCode! < 400));

  String get statusLabel {
    if (skipped) return '未检测';
    if (ok) return '正常';
    return '失败';
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': endpoint.id,
        'name': endpoint.name,
        'host': endpoint.host,
        'ok': ok,
        'statusCode': statusCode,
        'dnsMs': dnsMs,
        'tcpMs': tcpMs,
        'tlsMs': tlsMs,
        'ttfbMs': ttfbMs,
        'totalMs': totalMs,
        'error': error,
        'checkedAt': checkedAt.toUtc().toIso8601String(),
      };
}

abstract interface class NetworkProbe {
  Future<EndpointProbeResult> check(EndpointDefinition endpoint);
}

/// 基于 Dart `Socket` / `SecureSocket` / `HttpClient` 的真实探测。
///
/// 不关闭证书校验，不使用 ICMP 作为唯一依据；每步失败后跳过后续步骤。
class DartNetworkProbe implements NetworkProbe {
  const DartNetworkProbe({this.timeout = const Duration(seconds: 8)});

  final Duration timeout;

  @override
  Future<EndpointProbeResult> check(EndpointDefinition endpoint) async {
    final started = DateTime.now();
    final watch = Stopwatch()..start();
    int? dnsMs;
    int? tcpMs;
    int? tlsMs;
    int? ttfbMs;
    int? totalMs;
    int? statusCode;
    String? error;

    try {
      dnsMs = await _measure(() async {
        await InternetAddress.lookup(endpoint.host).timeout(timeout);
      });
    } on TimeoutException {
      return _result(endpoint, started, dnsMs, null, null, null, null, null, 'timeout');
    } catch (_) {
      return _result(endpoint, started, dnsMs, null, null, null, null, null, 'dns_failed');
    }

    Socket? socket;
    try {
      tcpMs = await _measure(() async {
        socket = await Socket.connect(endpoint.host, 443, timeout: timeout);
      });
    } on TimeoutException {
      return _result(endpoint, started, dnsMs, null, null, null, null, null, 'timeout');
    } catch (_) {
      return _result(endpoint, started, dnsMs, null, null, null, null, null, 'tcp_failed');
    } finally {
      socket?.destroy();
    }

    SecureSocket? secure;
    try {
      final tlsWatch = Stopwatch()..start();
      secure = await SecureSocket.connect(
        endpoint.host,
        443,
        timeout: timeout,
      );
      tlsWatch.stop();
      tlsMs = tlsWatch.elapsedMilliseconds;
    } on TimeoutException {
      return _result(endpoint, started, dnsMs, tcpMs, null, null, null, null, 'timeout');
    } catch (_) {
      return _result(endpoint, started, dnsMs, tcpMs, null, null, null, null, 'tls_failed');
    } finally {
      secure?.destroy();
    }

    if (endpoint.probeHttp) {
      final client = HttpClient()
        ..connectionTimeout = timeout
        ..userAgent = 'LMWikiCN-Diagnostics/1.0';
      try {
        final request = await client.getUrl(endpoint.uri).timeout(timeout);
        request.followRedirects = false;
        final ttfbWatch = Stopwatch()..start();
        final response = await request.close().timeout(timeout);
        ttfbWatch.stop();
        ttfbMs = ttfbWatch.elapsedMilliseconds;
        statusCode = response.statusCode;
        await response.drain<void>().timeout(timeout);
        if (statusCode >= 400) error = 'http_$statusCode';
      } on TimeoutException {
        error = 'timeout';
      } catch (_) {
        error = 'http_failed';
      } finally {
        client.close(force: true);
      }
    }

    watch.stop();
    totalMs = watch.elapsedMilliseconds;
    return _result(
      endpoint,
      started,
      dnsMs,
      tcpMs,
      tlsMs,
      ttfbMs,
      totalMs,
      statusCode,
      error,
    );
  }

  static Future<int> _measure(Future<void> Function() action) async {
    final watch = Stopwatch()..start();
    await action();
    watch.stop();
    return watch.elapsedMilliseconds;
  }

  static EndpointProbeResult _result(
    EndpointDefinition endpoint,
    DateTime checkedAt,
    int? dnsMs,
    int? tcpMs,
    int? tlsMs,
    int? ttfbMs,
    int? totalMs,
    int? statusCode,
    String? error,
  ) =>
      EndpointProbeResult(
        endpoint: endpoint,
        checkedAt: checkedAt,
        dnsMs: dnsMs,
        tcpMs: tcpMs,
        tlsMs: tlsMs,
        ttfbMs: ttfbMs,
        totalMs: totalMs,
        statusCode: statusCode,
        error: error,
      );
}

/// 生成脱敏报告：只有端点、耗时与状态码，不含 URL 查询、Cookie 或正文。
String buildDiagnosticsReport(Iterable<EndpointProbeResult> results) {
  final buffer = StringBuffer()
    ..writeln('LMWiki CN 网络诊断')
    ..writeln('生成时间（UTC）：${DateTime.now().toUtc().toIso8601String()}');
  for (final result in results) {
    buffer
      ..writeln('---')
      ..writeln('${result.endpoint.name} (${result.endpoint.host})')
      ..writeln('状态：${result.statusLabel}'
          '${result.statusCode == null ? '' : ' HTTP ${result.statusCode}'}'
          '${result.error == null ? '' : ' (${result.error})'}')
      ..writeln('DNS：${_ms(result.dnsMs)}   TCP：${_ms(result.tcpMs)}   '
          'TLS：${_ms(result.tlsMs)}   TTFB：${_ms(result.ttfbMs)}   总耗时：${_ms(result.totalMs)}');
  }
  buffer.writeln('---');
  buffer.writeln('诊断只访问预置端点，不包含账号、Cookie、正文或查询参数。');
  return buffer.toString();
}

String _ms(int? value) => value == null ? '—' : '${value}ms';

/// 简单 JSON 导出，供未来反馈附件使用（不含敏感字段）。
String encodeDiagnostics(Iterable<EndpointProbeResult> results) =>
    jsonEncode(results.map((EndpointProbeResult item) => item.toJson()).toList());
