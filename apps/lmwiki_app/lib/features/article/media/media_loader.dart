/// 正文图片加载器（`docs/adr/0017`）。
///
/// 与页面请求分开：图片不进入 `RequestScheduler` 的词条预算，但同样是
/// **有上限的用户触发请求**——并发 2、最小间隔 80ms、单次会话上限 400、
/// 单张 8MB、只允许原站附件域名、只接受 `image/*` 响应。
///
/// 这样既不会因为一次词条请求被预算挡住，也不会出现无限并发的抓取通道。
library;

import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:lmwiki_core/lmwiki_core.dart';

/// 图片加载失败。[message] 已可直接展示给用户。
class MediaLoadError implements Exception {
  const MediaLoadError(this.message, {this.retryable = true});

  final String message;
  final bool retryable;

  @override
  String toString() => message;
}

/// 会话级图片加载器：按需加载、去重、限量、内存缓存。
class MediaLoader {
  MediaLoader({
    HttpClient? client,
    this.maxConcurrent = 2,
    this.minInterval = const Duration(milliseconds: 80),
    this.sessionLimit = 400,
    this.maxBytes = 8 * 1024 * 1024,
    this.cacheBytes = 16 * 1024 * 1024,
    this.cacheEntries = 24,
  }) : _client = client ?? HttpClient() {
    _client
      ..autoUncompress = true
      ..connectionTimeout = const Duration(seconds: 15)
      ..userAgent = 'LMWikiCN/0.1 (non-official client; article media)';
  }

  /// 进程内共享实例。测试通过 `ArticleBody` 注入替身，不走这里。
  static final MediaLoader shared = MediaLoader();

  final HttpClient _client;
  final int maxConcurrent;
  final Duration minInterval;
  final int sessionLimit;
  final int maxBytes;
  final int cacheBytes;
  final int cacheEntries;

  final LinkedHashMap<String, Uint8List> _cache =
      LinkedHashMap<String, Uint8List>();
  final Map<String, Future<Uint8List>> _inflight =
      <String, Future<Uint8List>>{};
  final List<_MediaTask> _queue = <_MediaTask>[];

  int _active = 0;
  int _bytesInCache = 0;
  int _requests = 0;
  int _successes = 0;
  int _failures = 0;
  int _avatarRequests = 0;
  int _avatarFailures = 0;
  int _imageFailures = 0;
  int _redirects = 0;
  int _networkFailures = 0;
  int _timeoutFailures = 0;
  int _policyRejections = 0;
  int _decodeFailures = 0;
  final Set<String> _decodeFailed = <String>{};
  DateTime? _lastStart;
  bool _closed = false;
  bool _draining = false;

  /// 本会话已发出的图片请求数（诊断用，不含缓存命中）。
  int get requestCount => _requests;

  /// 本会话成功获取并缓存的图片数（诊断用）。
  int get successCount => _successes;

  /// 本会话失败次数（诊断用，不含取消）。
  int get failureCount => _failures;

  /// 头像与正文图片分开计数，便于真机区分两条链路。
  int get avatarRequestCount => _avatarRequests;
  int get avatarFailureCount => _avatarFailures;
  int get imageRequestCount => _requests - _avatarRequests;
  int get imageFailureCount => _imageFailures;

  /// 重定向、网络、超时、策略拒绝与解码失败分类计数。
  int get redirectCount => _redirects;
  int get networkFailureCount => _networkFailures;
  int get timeoutFailureCount => _timeoutFailures;
  int get policyRejectionCount => _policyRejections;
  int get decodeFailureCount => _decodeFailures;

  /// 已缓存的图片张数。
  int get cachedCount => _cache.length;

  bool get isClosed => _closed;

  static bool _isAvatar(Uri url) =>
      url.host == 'www.wikidot.com' && url.path == '/avatar.php';

  /// 加载一张图片；相同地址合并为一次请求。
  Future<Uint8List> load(Uri url) {
    if (_closed) {
      return Future<Uint8List>.error(
        const MediaLoadError('图片加载已停止', retryable: false),
      );
    }
    if (!MediaPolicy.isAllowed(url)) {
      _policyRejections += 1;
      _failures += 1;
      _recordKindFailure(url);
      return Future<Uint8List>.error(
        const MediaLoadError('这张图片不在允许展示的范围内', retryable: false),
      );
    }
    final key = url.toString();
    final cached = _cache.remove(key);
    if (cached != null) {
      _cache[key] = cached;
      return Future<Uint8List>.value(cached);
    }
    final pending = _inflight[key];
    if (pending != null) return pending;
    if (_requests >= sessionLimit) {
      return Future<Uint8List>.error(
        const MediaLoadError('这次浏览的图片已经够多了，稍后再试', retryable: false),
      );
    }
    final task = _MediaTask(url);
    _queue.add(task);
    _inflight[key] = task.completer.future;
    if (_isAvatar(url)) {
      _avatarRequests += 1;
    }
    unawaited(_drain());
    return task.completer.future;
  }

  /// 记录一次解码失败（由 `Image.memory` 的 errorBuilder 调用）。
  void recordDecodeFailure(Uri url) {
    final key = url.toString();
    if (!_decodeFailed.add(key)) return;
    _decodeFailures += 1;
    _failures += 1;
    _recordKindFailure(url);
  }

  void _recordKindFailure(Uri url) {
    if (_isAvatar(url)) {
      _avatarFailures += 1;
    } else {
      _imageFailures += 1;
    }
  }

  /// 丢弃某个地址的缓存（图片损坏时重试用）。
  void forget(Uri url) {
    final key = url.toString();
    final removed = _cache.remove(key);
    if (removed != null) _bytesInCache -= removed.length;
    _inflight.remove(key);
  }

  Future<void> _drain() async {
    if (_draining) return;
    _draining = true;
    try {
      while (_queue.isNotEmpty && _active < maxConcurrent && !_closed) {
        final task = _queue.removeAt(0);
        _active += 1;
        unawaited(_run(task));
      }
    } finally {
      _draining = false;
    }
  }

  Future<void> _run(_MediaTask task) async {
    final key = task.url.toString();
    try {
      await _waitForInterval();
      if (_closed) {
        throw const MediaLoadError('图片加载已停止', retryable: false);
      }
      _requests += 1;
      final bytes = await _fetch(task.url);
      _remember(key, bytes);
      _successes += 1;
      if (!task.completer.isCompleted) task.completer.complete(bytes);
    } catch (error) {
      _failures += 1;
      _recordKindFailure(task.url);
      if (error is TimeoutException) {
        _timeoutFailures += 1;
      } else if (error is HandshakeException || error is SocketException) {
        _networkFailures += 1;
      }
      if (!task.completer.isCompleted) {
        task.completer.completeError(_asMediaError(error));
      }
    } finally {
      _inflight.remove(key);
      _active -= 1;
      unawaited(_drain());
    }
  }

  Future<void> _waitForInterval() async {
    final last = _lastStart;
    if (last != null) {
      final elapsed = DateTime.now().difference(last);
      if (elapsed < minInterval) {
        await Future<void>.delayed(minInterval - elapsed);
      }
    }
    _lastStart = DateTime.now();
  }

  Future<Uint8List> _fetch(Uri url) async {
    var current = url;
    for (var hop = 0; hop <= 3; hop++) {
      final request = await _client
          .getUrl(current)
          .timeout(const Duration(seconds: 20));
      request.followRedirects = false;
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      if (_isRedirect(response.statusCode)) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        await response.drain<void>();
        final next = location == null ? null : current.resolve(location);
        if (next == null || !MediaPolicy.isAllowedRedirect(current, next)) {
          throw const MediaLoadError('图片地址已失效');
        }
        _redirects += 1;
        current = next;
        continue;
      }
      if (response.statusCode == 429) {
        await response.drain<void>();
        throw const MediaLoadError('图片请求过于频繁，稍后再试');
      }
      if (response.statusCode >= 400) {
        await response.drain<void>();
        throw MediaLoadError(
          response.statusCode >= 500 ? '站点暂时无法提供这张图片' : '这张图片已不存在',
          retryable: response.statusCode >= 500,
        );
      }
      final type = response.headers.contentType?.mimeType ?? '';
      if (!type.startsWith('image/')) {
        await response.drain<void>();
        throw const MediaLoadError('返回的内容不是图片', retryable: false);
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        if (builder.length + chunk.length > maxBytes) {
          throw const MediaLoadError('图片太大，无法在正文中显示');
        }
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      if (bytes.isEmpty) {
        throw const MediaLoadError('图片内容为空');
      }
      return bytes;
    }
    throw const MediaLoadError('图片地址跳转次数过多');
  }

  void _remember(String key, Uint8List bytes) {
    final previous = _cache.remove(key);
    if (previous != null) _bytesInCache -= previous.length;
    _cache[key] = bytes;
    _bytesInCache += bytes.length;
    while (_cache.length > cacheEntries || _bytesInCache > cacheBytes) {
      final oldest = _cache.keys.first;
      final removed = _cache.remove(oldest);
      if (removed != null) _bytesInCache -= removed.length;
    }
  }

  static bool _isRedirect(int status) =>
      status == 301 ||
      status == 302 ||
      status == 303 ||
      status == 307 ||
      status == 308;

  static MediaLoadError _asMediaError(Object error) {
    if (error is MediaLoadError) return error;
    if (error is TimeoutException) {
      return const MediaLoadError('图片加载超时，请重试');
    }
    if (error is HandshakeException || error is SocketException) {
      return const MediaLoadError('图片所在域名在当前网络无法连接，可尝试切换网络');
    }
    return const MediaLoadError('图片加载失败');
  }

  void close() {
    if (_closed) return;
    _closed = true;
    for (final task in _queue) {
      if (!task.completer.isCompleted) {
        task.completer.completeError(
          const MediaLoadError('图片加载已停止', retryable: false),
        );
      }
    }
    _queue.clear();
    _inflight.clear();
    _client.close(force: true);
  }
}

final class _MediaTask {
  _MediaTask(this.url);

  final Uri url;
  final Completer<Uint8List> completer = Completer<Uint8List>();
}
