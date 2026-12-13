/// 词条正文适配器：抓取 + 解析 + 元信息。
///
/// 不执行脚本、不加载第三方资源；抓取前由调用方确认分级允许。
library;

import 'dart:convert';

import '../models/article_document.dart';
import '../models/enums.dart';
import '../models/errors.dart';
import '../network/cancel_token.dart';
import '../network/clock.dart';
import '../network/http_transport.dart';
import '../network/request_scheduler.dart';
import '../parser/article_html_parser.dart';

class ArticleAdapter {
  ArticleAdapter({
    required RequestScheduler scheduler,
    required Uri baseUrl,
    ArticleHtmlParser parser = const ArticleHtmlParser(),
    Clock clock = const SystemClock(),
  })  : _scheduler = scheduler,
        _baseUrl = baseUrl,
        _parser = parser,
        _clock = clock;

  final RequestScheduler _scheduler;
  final Uri _baseUrl;
  final ArticleHtmlParser _parser;
  final Clock _clock;

  Uri urlFor(String slug) {
    final normalized = slug.startsWith('/') ? slug : '/$slug';
    return _baseUrl.resolve(normalized);
  }

  /// 抓取并解析词条。404 会抛 [HttpStatusError]，由同步层标记 missing。
  Future<ArticleDocument> fetch(
    String slug, {
    RequestPriority priority = RequestPriority.userInteractive,
    CancelToken? cancelToken,
  }) async {
    final url = urlFor(slug);
    final response = await _scheduler.fetch(
      HttpRequestSpec(
        url: url,
        kind: ResourceKind.article,
        maxBytes: 8 * 1024 * 1024,
      ),
      priority: priority,
      cancelToken: cancelToken,
    );
    final contentType = response.headers['content-type'] ?? '';
    if (contentType.isNotEmpty && !contentType.toLowerCase().contains('html')) {
      throw ParseFailureError(
        message: '词条响应不是 HTML',
        details: <String, Object?>{'contentType': contentType},
      );
    }
    final html = utf8.decode(response.bodyBytes, allowMalformed: true);
    return _parser.parsePage(html, url: url, fetchedAt: _clock.now().toUtc());
  }

  /// 离线解析（测试 / 重放）。
  ArticleDocument parse(String html, Uri url) =>
      _parser.parsePage(html, url: url, fetchedAt: _clock.now().toUtc());
}
