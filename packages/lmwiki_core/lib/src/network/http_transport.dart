/// HTTP 传输层抽象。
///
/// 上层只依赖 [HttpTransport]，测试可注入模拟传输，不产生真实网络流量。
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../models/errors.dart';
import 'cancel_token.dart';

/// 请求资源的类型。日志只记录类型，不记录具体路径（避免泄露阅读历史）。
enum ResourceKind { articleIndex, sitemap, article, other }

/// 请求描述。
final class HttpRequestSpec {
  const HttpRequestSpec({
    required this.url,
    required this.kind,
    this.headers = const <String, String>{},
    this.timeout = const Duration(seconds: 30),
    this.maxRedirects = 3,
    this.maxBytes = 5 * 1024 * 1024,
  });

  final Uri url;
  final ResourceKind kind;
  final Map<String, String> headers;
  final Duration timeout;
  final int maxRedirects;
  final int maxBytes;
}

/// 响应。
final class HttpResponseData {
  const HttpResponseData({
    required this.statusCode,
    required this.headers,
    required this.bodyBytes,
    required this.finalUrl,
  });

  final int statusCode;
  final Map<String, String> headers;
  final List<int> bodyBytes;
  final Uri finalUrl;

  int get contentLength => bodyBytes.length;
}

/// 传输层接口。
abstract interface class HttpTransport {
  Future<HttpResponseData> send(HttpRequestSpec spec,
      {CancelToken? cancelToken});

  void close();
}

/// 允许访问的域名。所有请求必须 HTTPS。
const Set<String> allowedHosts = <String>{
  'lostmedia.wikidot.com',
  'www.lostmedia.wikidot.com',
  'lostmediawiki.cn',
};

/// 项目 User-Agent：明确非官方身份。
const String userAgent = 'LMWikiCN/0.1 (non-official client; data engine)';

/// 基于 `dart:io` 的实现。
class IoHttpTransport implements HttpTransport {
  IoHttpTransport({HttpClient? client}) : _client = client ?? HttpClient() {
    _client
      ..autoUncompress = true
      ..connectionTimeout = const Duration(seconds: 15)
      ..userAgent = userAgent;
  }

  final HttpClient _client;

  @override
  Future<HttpResponseData> send(HttpRequestSpec spec,
      {CancelToken? cancelToken}) async {
    var url = spec.url;
    if (url.scheme != 'https') {
      throw InvalidInputError('只允许 HTTPS：$url');
    }
    if (!allowedHosts.contains(url.host)) {
      throw InvalidInputError('域名不在白名单：${url.host}');
    }

    for (var hop = 0; hop <= spec.maxRedirects; hop++) {
      if (cancelToken?.isCancelled ?? false) {
        throw const RequestCancelledError();
      }
      HttpClientRequest? request;
      try {
        request = await _client.getUrl(url).timeout(spec.timeout);
        request.headers.set(HttpHeaders.userAgentHeader, userAgent);
        request.followRedirects = false;
        for (final entry in spec.headers.entries) {
          request.headers.set(entry.key, entry.value);
        }
        final response = await request.close().timeout(spec.timeout);
        if (_isRedirect(response.statusCode)) {
          final location = response.headers.value(HttpHeaders.locationHeader);
          await response.drain<void>();
          if (location == null) {
            throw HttpStatusError(response.statusCode, uri: url);
          }
          final next = url.resolve(location);
          if (next.scheme != 'https' || !allowedHosts.contains(next.host)) {
            throw InvalidInputError('重定向到不允许的地址：$next');
          }
          url = next;
          continue;
        }

        final builder = BytesBuilder(copy: false);
        await for (final chunk in response.timeout(spec.timeout)) {
          if (builder.length + chunk.length > spec.maxBytes) {
            throw ParseFailureError(
              message: '响应体超过上限 ${spec.maxBytes} 字节',
              details: <String, Object?>{'kind': spec.kind.name},
            );
          }
          builder.add(chunk);
        }
        return HttpResponseData(
          statusCode: response.statusCode,
          headers: <String, String>{
            for (final name in <String>[
              HttpHeaders.contentTypeHeader,
              HttpHeaders.retryAfterHeader,
              HttpHeaders.etagHeader,
              'last-modified',
            ])
              if (response.headers.value(name) != null)
                name: response.headers.value(name)!,
          },
          bodyBytes: builder.takeBytes(),
          finalUrl: url,
        );
      } on TimeoutException {
        throw const RequestTimeoutError();
      } on SocketException catch (error) {
        throw NetworkUnavailableError(
            details: <String, Object?>{'reason': error.osError?.message});
      } finally {
        // request 已关闭；无需显式 abort。
      }
    }
    throw const NetworkUnavailableError(message: '重定向次数过多');
  }

  bool _isRedirect(int status) =>
      status == 301 ||
      status == 302 ||
      status == 303 ||
      status == 307 ||
      status == 308;

  @override
  void close() => _client.close(force: true);
}
