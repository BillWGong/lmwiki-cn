/// 结构化错误。
///
/// 所有对外错误都携带稳定的 `code`，便于 UI 呈现与诊断日志聚合；
/// 日志只记录 code、状态码与计数，不记录正文或标题。
library;

/// 数据引擎错误基类。
sealed class LmWikiError implements Exception {
  const LmWikiError(this.code, this.message, {this.details});

  final String code;
  final String message;
  final Map<String, Object?>? details;

  @override
  String toString() =>
      '$runtimeType($code): $message${details == null ? '' : ' $details'}';
}

/// 无网络或 DNS 失败。
final class NetworkUnavailableError extends LmWikiError {
  const NetworkUnavailableError({String? message, super.details})
      : super('network_unavailable', message ?? '网络不可用');
}

/// 请求超时。
///
/// 超时只说明这一次请求没有在限定时间内完成，**不等于设备离线**：
/// 弱网、站点缓慢、链路中断都可能超时，UI 不得据此显示断网状态。
final class RequestTimeoutError extends LmWikiError {
  const RequestTimeoutError({String? message, super.details})
      : super('timeout', message ?? '请求超时');
}

/// 连接失败（域名可达但连接被拒绝、重置或 TLS 握手失败）。
///
/// 与 [NetworkUnavailableError] 区分：后者表示设备侧没有可用网络，
/// 本错误表示设备有网络但没能建立到站点的连接。
final class ConnectionFailedError extends LmWikiError {
  const ConnectionFailedError({String? message, super.details})
      : super('connection_failed', message ?? '无法连接到站点');
}

/// 非 2xx 响应。4xx 不重试，`retryAfter` 仅对 429/503 有意义。
final class HttpStatusError extends LmWikiError {
  const HttpStatusError(
    this.statusCode, {
    this.uri,
    this.retryAfter,
    super.details,
  }) : super('http_$statusCode', 'HTTP $statusCode');

  final int statusCode;
  final Uri? uri;
  final Duration? retryAfter;
}

/// 429 限流。
final class RateLimitedError extends LmWikiError {
  const RateLimitedError({this.retryAfter, super.details})
      : super('rate_limited', '被上游限流');

  final Duration? retryAfter;
}

/// 当日预算耗尽。
final class BudgetExhaustedError extends LmWikiError {
  const BudgetExhaustedError(this.day, this.limit)
      : super('budget_exhausted', '当日请求预算已用尽（$limit 次，UTC $day）');

  final String day;
  final int limit;
}

/// 解析失败。保留旧缓存，不推进 lastmod。
final class ParseFailureError extends LmWikiError {
  const ParseFailureError({String? message, super.details})
      : super('parse_failure', message ?? '正文解析失败');
}

/// 上游结构变化（索引页、sitemap、页面骨架）。
final class UpstreamStructureChangedError extends LmWikiError {
  const UpstreamStructureChangedError(String message, {super.details})
      : super('upstream_structure_changed', message);
}

/// 受限内容被数据层拦截。
final class RestrictedContentError extends LmWikiError {
  RestrictedContentError(
      {required this.slug, List<String> reasons = const <String>[]})
      : super(
          'restricted_content',
          '受限词条不提供正文',
          details: <String, Object?>{'slug': slug, 'reasons': reasons},
        );

  final String slug;
}

/// pageId 合并冲突：两行的 pageId 不一致或缺失。
final class IdentityMergeConflictError extends LmWikiError {
  const IdentityMergeConflictError(String message, {super.details})
      : super('identity_merge_conflict', message);
}

/// 数据库操作失败。
final class DatabaseError extends LmWikiError {
  const DatabaseError(String message, {super.details})
      : super('database_error', message);
}

/// 输入不合法（查询为空、slug 非法、参数缺失）。
final class InvalidInputError extends LmWikiError {
  const InvalidInputError(String message) : super('invalid_input', message);
}

/// 请求被取消。不视为错误展示，仅用于区分。
final class RequestCancelledError extends LmWikiError {
  const RequestCancelledError() : super('cancelled', '请求已取消');
}
