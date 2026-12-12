/// 面向用户的错误文案。
///
/// 普通界面不出现 Repository / SQLite / FTS5 / HTTP 状态码等开发术语
/// （`docs/DESIGN_SYSTEM.md` 第 7 节）；详细原因只进诊断日志。
library;

import 'package:flutter_riverpod/misc.dart'
    show ProviderDisposedException, ProviderException;
import 'package:lmwiki_core/lmwiki_core.dart';

/// 去掉 Riverpod 对跨 provider 错误的包装。
Object unwrapError(Object error) {
  var current = error;
  while (current is ProviderException) {
    current = current.exception;
  }
  return current;
}

/// 页面已销毁导致的异步失败：不需要展示。
bool isStaleAsyncError(Object error) {
  final unwrapped = unwrapError(error);
  return unwrapped is ProviderDisposedException ||
      unwrapped is RequestCancelledError;
}

/// 把数据引擎抛出的错误翻译成用户能理解的陈述句。
String userMessageFor(Object error) {
  final unwrapped = unwrapError(error);
  return switch (unwrapped) {
    NetworkUnavailableError() => '网络不可用，请检查连接后重试。',
    RequestTimeoutError() => '请求超时，稍后再试。',
    RateLimitedError() => '访问过于频繁，稍后会自动重试。',
    BudgetExhaustedError() => '今天的访问次数已经用完，明天可以继续同步。',
    HttpStatusError(:final statusCode) => switch (statusCode) {
      404 => '这个词条可能已被删除或改名。',
      >= 500 => '站点暂时不可用，请稍后再试。',
      _ => '未能取得内容，请稍后再试。',
    },
    ParseFailureError() => '正文结构发生变化，暂时无法展示。',
    UpstreamStructureChangedError() => '站点索引结构发生变化，本次同步已停止。',
    RestrictedContentError() => '这个词条不提供正文。',
    DatabaseError() => '本地数据暂时无法读取，请重试。',
    InvalidInputError(:final message) => message,
    RequestCancelledError() => '请求已取消。',
    ProviderDisposedException() => '请求已取消。',
    _ => '出了点问题，请稍后重试。',
  };
}

/// 是否为「离线导致」的错误，用于决定是否展示离线条。
///
/// 除了明确的断网，超时与 5xx 对用户同样意味着「现在拿不到上游内容」，
/// 与离线展示一致（同步失败时尤其需要，否则界面没有任何全局提示）。
bool isOfflineError(Object error) {
  final unwrapped = unwrapError(error);
  return switch (unwrapped) {
    NetworkUnavailableError() => true,
    RequestTimeoutError() => true,
    HttpStatusError(:final statusCode) => statusCode >= 500,
    _ => false,
  };
}
