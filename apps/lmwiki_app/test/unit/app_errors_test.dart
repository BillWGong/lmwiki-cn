/// 用户可见文案：不暴露开发术语，错误分类正确。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/app/app_errors.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

void main() {
  test('常见错误都有具体、可执行的中文文案', () {
    final samples = <Object>[
      const NetworkUnavailableError(message: 'offline'),
      const ConnectionFailedError(message: 'refused'),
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

  test('离线错误只包括明确的设备断网', () {
    expect(
      isOfflineError(const NetworkUnavailableError(message: 'offline')),
      isTrue,
    );
    // 超时是弱网或站点缓慢，不等同于设备离线。
    expect(
      isOfflineError(const RequestTimeoutError(message: 'timeout')),
      isFalse,
    );
    // 连接失败说明设备有网络，只是连不上站点。
    expect(
      isOfflineError(const ConnectionFailedError(message: 'refused')),
      isFalse,
    );
    // 5xx 是站点故障，不得判定为设备离线。
    expect(
      isOfflineError(
        HttpStatusError(503, uri: Uri.parse('https://lostmedia.wikidot.com/x')),
      ),
      isFalse,
    );
    expect(
      isOfflineError(
        HttpStatusError(404, uri: Uri.parse('https://lostmedia.wikidot.com/x')),
      ),
      isFalse,
    );
    expect(isOfflineError(StateError('x')), isFalse);
  });

  test('离线、连接失败、超时、站点故障、预算耗尽各有不同文案', () {
    final messages = <String>{
      userMessageFor(const NetworkUnavailableError(message: 'offline')),
      userMessageFor(const ConnectionFailedError(message: 'refused')),
      userMessageFor(const RequestTimeoutError(message: 'timeout')),
      userMessageFor(
        HttpStatusError(503, uri: Uri.parse('https://lostmedia.wikidot.com/x')),
      ),
      userMessageFor(const BudgetExhaustedError('2026-12-12', 120)),
    };
    expect(messages, hasLength(5));
    expect(messages.any((String text) => text.contains('离线')), isFalse);
    expect(messages.any((String text) => text.contains('站点暂时不可用')), isTrue);
  });

  test('已取消的请求不进入错误展示', () {
    expect(isStaleAsyncError(const RequestCancelledError()), isTrue);
    expect(isStaleAsyncError(StateError('x')), isFalse);
  });
}
