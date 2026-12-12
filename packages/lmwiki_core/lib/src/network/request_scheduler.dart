/// 统一请求调度器。
///
/// 职责（`docs/SYNC_SPEC.md` 5.1、5.2）：
/// - 全局单并发；
/// - 请求之间至少 `minInterval`；
/// - 每次实际请求前扣减持久化预算（重试与重定向同样计费）；
/// - 同 URL 合并（single-flight），取消只影响自己的等待者；
/// - 前台交互优先于后台同步；
/// - 429 / 5xx / 超时的有界重试与指数退避；
/// - 日志只记录资源类型、域名、状态码与耗时，不记录路径、正文或标题。
library;

import 'dart:async';
import 'dart:math';

import '../models/enums.dart';
import '../models/errors.dart';
import 'cancel_token.dart';
import 'clock.dart';
import 'http_transport.dart';
import 'request_budget.dart';

/// 脱敏后的请求日志。
final class RequestLogEntry {
  const RequestLogEntry({
    required this.kind,
    required this.host,
    required this.attempt,
    required this.durationMs,
    this.statusCode,
    this.bytes,
    this.errorCode,
  });

  final ResourceKind kind;
  final String host;
  final int attempt;
  final int durationMs;
  final int? statusCode;
  final int? bytes;
  final String? errorCode;

  @override
  String toString() {
    final status = statusCode == null ? '' : ' status=$statusCode';
    final error = errorCode == null ? '' : ' error=$errorCode';
    return 'Request(kind=${kind.name} host=$host attempt=$attempt${status}ms=$durationMs$error)';
  }
}

/// 调度器。
class RequestScheduler {
  RequestScheduler({
    required HttpTransport transport,
    required RequestBudget budget,
    Clock clock = const SystemClock(),
    Sleeper sleeper = const RealSleeper(),
    this.minInterval = const Duration(milliseconds: 1200),
    this.maxRetries = 2,
    this.maxRetryDelay = const Duration(seconds: 30),
    this.logger,
    Random? random,
  })  : _transport = transport,
        _budget = budget,
        _clock = clock,
        _sleeper = sleeper,
        _random = random ?? Random();

  final HttpTransport _transport;
  final RequestBudget _budget;
  final Clock _clock;
  final Sleeper _sleeper;
  final Duration minInterval;
  final int maxRetries;
  final Duration maxRetryDelay;
  final void Function(RequestLogEntry entry)? logger;
  final Random _random;

  final List<_Task> _queue = <_Task>[];
  final Map<String, _Task> _inflight = <String, _Task>{};
  bool _running = false;
  DateTime? _lastAttemptFinished;
  int _sequence = 0;
  int _attempts = 0;
  int _logicalRequests = 0;
  bool _closed = false;

  /// 已实际发出的请求次数（含重试）。
  int get attempts => _attempts;

  /// 逻辑请求数（single-flight 合并后）。与 [attempts] 分开统计，便于诊断重试比例。
  int get logicalRequests => _logicalRequests;

  /// 当前排队中的请求数（诊断用）。
  int get queueLength => _queue.length;

  /// 发起请求。
  Future<HttpResponseData> fetch(
    HttpRequestSpec spec, {
    RequestPriority priority = RequestPriority.userInteractive,
    CancelToken? cancelToken,
  }) {
    if (_closed) throw const NetworkUnavailableError(message: '调度器已关闭');
    if (cancelToken?.isCancelled ?? false) {
      return Future<HttpResponseData>.error(const RequestCancelledError());
    }

    final key = _keyOf(spec);
    _Task? task = _inflight[key];
    if (task != null && !task.started && task.waiters.isNotEmpty) {
      // 已排队但未开始：直接合并。
    } else if (task != null && task.started) {
      // 已开始：合并等待者，不再入队。
    } else {
      task = null;
    }
    if (task == null) {
      task = _Task(
          spec: spec, priority: priority, key: key, sequence: _sequence++);
      _queue.add(task);
      _inflight[key] = task;
    }

    final waiter = Completer<HttpResponseData>();
    task.waiters.add(waiter);
    final ownedTask = task;
    cancelToken?.addListener(() {
      if (waiter.isCompleted) return;
      ownedTask.waiters.remove(waiter);
      waiter.completeError(const RequestCancelledError());
      if (!ownedTask.started && ownedTask.waiters.isEmpty) {
        ownedTask.cancelled = true;
        _queue.remove(ownedTask);
        _inflight.remove(ownedTask.key);
      }
    });

    _pump();
    return waiter.future;
  }

  String _keyOf(HttpRequestSpec spec) {
    final query = Map<String, String>.of(spec.url.queryParameters);
    final keys = query.keys.toList()..sort();
    final normalized =
        StringBuffer('${spec.url.scheme}://${spec.url.host}${spec.url.path}');
    if (keys.isNotEmpty) {
      normalized.write('?');
      normalized
          .write(keys.map((String key) => '$key=${query[key]}').join('&'));
    }
    return normalized.toString();
  }

  void _pump() {
    if (_running) return;
    _running = true;
    unawaited(_drain());
  }

  Future<void> _drain() async {
    try {
      while (true) {
        _queue.removeWhere(
            (_Task task) => task.cancelled || task.waiters.isEmpty);
        if (_queue.isEmpty) return;
        _queue.sort((_Task a, _Task b) {
          final byPriority = a.priority.rank.compareTo(b.priority.rank);
          return byPriority != 0
              ? byPriority
              : a.sequence.compareTo(b.sequence);
        });
        final task = _queue.removeAt(0);
        task.started = true;
        try {
          final response = await _execute(task);
          for (final waiter in task.waiters) {
            if (!waiter.isCompleted) waiter.complete(response);
          }
        } catch (error, stackTrace) {
          for (final waiter in task.waiters) {
            if (!waiter.isCompleted) waiter.completeError(error, stackTrace);
          }
        } finally {
          _inflight.remove(task.key);
        }
      }
    } finally {
      _running = false;
      if (_queue.isNotEmpty) _pump();
    }
  }

  Future<HttpResponseData> _execute(_Task task) async {
    Object? lastError;
    _logicalRequests += 1;
    for (var attempt = 0; attempt <= maxRetries; attempt++) {
      if (task.waiters.isEmpty) throw const RequestCancelledError();
      // 每次实际发出的网络请求都计入上游预算（重试同样计费，失败不退还）。
      _budget.consume();
      await _waitForInterval();
      _attempts += 1;
      final started = _clock.now();
      try {
        final response = await _transport.send(task.spec);
        _lastAttemptFinished = _clock.now();
        _log(RequestLogEntry(
          kind: task.spec.kind,
          host: task.spec.url.host,
          attempt: attempt,
          durationMs: _clock.now().difference(started).inMilliseconds,
          statusCode: response.statusCode,
          bytes: response.contentLength,
        ));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          return response;
        }
        if (response.statusCode == 429) {
          final delay = _parseRetryAfter(response.headers['retry-after']) ??
              _backoff(attempt);
          if (attempt >= maxRetries) throw RateLimitedError(retryAfter: delay);
          await _sleeper.sleep(_cap(delay));
          continue;
        }
        if (response.statusCode >= 500) {
          lastError = HttpStatusError(response.statusCode, uri: task.spec.url);
          if (attempt >= maxRetries) throw lastError;
          await _sleeper.sleep(_cap(_backoff(attempt)));
          continue;
        }
        throw HttpStatusError(response.statusCode, uri: task.spec.url);
      } on RequestCancelledError {
        _lastAttemptFinished = _clock.now();
        rethrow;
      } on BudgetExhaustedError {
        rethrow;
      } on HttpStatusError catch (error) {
        _lastAttemptFinished = _clock.now();
        if (error.statusCode >= 500 && attempt < maxRetries) {
          lastError = error;
          await _sleeper.sleep(_cap(_backoff(attempt)));
          continue;
        }
        rethrow;
      } on RateLimitedError catch (error) {
        _lastAttemptFinished = _clock.now();
        if (attempt < maxRetries) {
          lastError = error;
          await _sleeper.sleep(_cap(error.retryAfter ?? _backoff(attempt)));
          continue;
        }
        rethrow;
      } on RequestTimeoutError catch (error) {
        _lastAttemptFinished = _clock.now();
        lastError = error;
        // 超时只重试一次：连续超时通常意味着链路不可用。
        if (attempt < 1 && attempt < maxRetries) {
          await _sleeper.sleep(_cap(_backoff(attempt)));
          continue;
        }
        rethrow;
      } on NetworkUnavailableError {
        // 明确断网时不重试：几秒内的重试没有意义，只会消耗预算与电量。
        _lastAttemptFinished = _clock.now();
        rethrow;
      } catch (error) {
        _lastAttemptFinished = _clock.now();
        lastError = error;
        if (attempt < maxRetries) {
          await _sleeper.sleep(_cap(_backoff(attempt)));
          continue;
        }
        rethrow;
      }
    }
    throw lastError is LmWikiError
        ? lastError
        : NetworkUnavailableError(message: '$lastError');
  }

  Future<void> _waitForInterval() async {
    final last = _lastAttemptFinished;
    if (last == null) return;
    final elapsed = _clock.now().difference(last);
    if (elapsed >= minInterval) return;
    await _sleeper.sleep(minInterval - elapsed);
  }

  Duration _backoff(int attempt) {
    final seconds = 2 * pow(2, attempt).toInt();
    final jitter = _random.nextInt(400);
    return Duration(seconds: seconds, milliseconds: jitter);
  }

  Duration _cap(Duration duration) =>
      duration > maxRetryDelay ? maxRetryDelay : duration;

  Duration? _parseRetryAfter(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final seconds = int.tryParse(raw.trim());
    if (seconds != null) return Duration(seconds: seconds);
    try {
      final date = DateTime.parse(raw).toUtc();
      final delta = date.difference(_clock.now());
      return delta.isNegative ? Duration.zero : delta;
    } on FormatException {
      return null;
    }
  }

  void _log(RequestLogEntry entry) => logger?.call(entry);

  void close() {
    if (_closed) return;
    _closed = true;
    for (final task in _queue) {
      for (final waiter in task.waiters) {
        if (!waiter.isCompleted) {
          waiter.completeError(const RequestCancelledError());
        }
      }
    }
    _queue.clear();
    _transport.close();
  }
}

final class _Task {
  _Task({
    required this.spec,
    required this.priority,
    required this.key,
    required this.sequence,
  });

  final HttpRequestSpec spec;
  final RequestPriority priority;
  final String key;
  final int sequence;
  final List<Completer<HttpResponseData>> waiters =
      <Completer<HttpResponseData>>[];
  bool started = false;
  bool cancelled = false;
}
