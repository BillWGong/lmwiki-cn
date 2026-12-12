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
    ConnectionFailedError() => '无法连接到站点，请稍后重试。',
    RequestTimeoutError() => '连接超时，请稍后重试。',
    RateLimitedError() => '访问过于频繁，请稍后再试。',
    BudgetExhaustedError() => '今天暂时无法加载更多内容，明天再试。',
    HttpStatusError(:final statusCode) => switch (statusCode) {
      404 => '这个页面可能已被删除或改名。',
      >= 500 => '站点暂时不可用，请稍后再试。',
      _ => '未能取得内容，请稍后再试。',
    },
    ParseFailureError() => '这篇词条暂时无法显示，请前往原文阅读。',
    UpstreamStructureChangedError() => '站点页面有变化，暂时无法同步，请稍后再试。',
    RestrictedContentError() => '这个词条含内容警告，应用内不提供正文。',
    DatabaseError() => '本地数据暂时无法读取，请重试。',
    InvalidInputError(:final message) => message,
    RequestCancelledError() => '操作已取消。',
    ProviderDisposedException() => '操作已取消。',
    _ => '出了点问题，请稍后重试。',
  };
}

/// 是否为「设备离线」导致的错误。
///
/// 只有明确没有可用网络时才算离线：
/// - 5xx 是**站点故障**，不是设备离线；
/// - 超时只说明这一次请求没完成，可能是弱网或站点缓慢；
/// - 连接失败说明设备有网络但连不上站点。
/// 三者若都显示「离线」，会误导用户去检查网络并掩盖上游异常。
bool isOfflineError(Object error) {
  final unwrapped = unwrapError(error);
  return unwrapped is NetworkUnavailableError;
}

/// 是否为当日请求预算耗尽。
///
/// 预算耗尽不是网络故障：不应提供「重试」，也不应隐藏本地已有内容。
bool isBudgetExhausted(Object error) {
  return unwrapError(error) is BudgetExhaustedError;
}
