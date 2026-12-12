/// 用户可见文案：不暴露开发术语，错误分类正确。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/app/app_errors.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

void main() {
  test('常见错误都有具体、可执行的中文文案', () {
    final samples = <Object>[
      const NetworkUnavailableError(message: 'offline'),
      const RequestTimeoutError(message: 'timeout'),
      const RateLimitedError(retryAfter: Duration(seconds: 30)),
      const BudgetExhaustedError('2026-12-11', 120),
      HttpStatusError(404, uri: Uri.parse('https://lostmedia.wikidot.com/x')),
      HttpStatusError(503, uri: Uri.parse('https://lostmedia.wikidot.com/x')),
      const ParseFailureError(message: 'missing page content'),
      UpstreamStructureChangedError('索引结构变化'),
      RestrictedContentError(slug: '/x', reasons: <String>['adult']),
    ];
    for (final error in samples) {
      final message = userMessageFor(error);
      expect(message, isNotEmpty);
      expect(message, endsWith('。'));
      for (final term in <String>[
        'SQLite',
        'FTS5',
        'FTS',
        'HTTP',
        'tier',
        'pageId',
        'Repository',
        'null',
        'Exception',
      ]) {
        expect(
          message.contains(term),
          isFalse,
          reason: '文案不应包含开发术语 $term：$message',
        );
      }
    }
  });

  test('未知错误给通用文案而不是堆栈', () {
    final message = userMessageFor(StateError('boom'));
    expect(message, '出了点问题，请稍后重试。');
  });

  test('离线错误可被识别', () {
    expect(
      isOfflineError(const NetworkUnavailableError(message: 'offline')),
      isTrue,
    );
    // 超时与 5xx 对用户同样意味着「现在拿不到上游内容」，展示离线条。
    expect(
      isOfflineError(const RequestTimeoutError(message: 'timeout')),
      isTrue,
    );
    expect(
      isOfflineError(
        HttpStatusError(503, uri: Uri.parse('https://lostmedia.wikidot.com/x')),
      ),
      isTrue,
    );
    expect(
      isOfflineError(
        HttpStatusError(404, uri: Uri.parse('https://lostmedia.wikidot.com/x')),
      ),
      isFalse,
    );
    expect(isOfflineError(StateError('x')), isFalse);
  });

  test('已取消的请求不进入错误展示', () {
    expect(isStaleAsyncError(const RequestCancelledError()), isTrue);
    expect(isStaleAsyncError(StateError('x')), isFalse);
  });
}
