/// 网络错误分类：设备离线与连接失败必须区分，都不能被当作站点故障。
library;

import 'dart:io';

import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:test/test.dart';

void main() {
  test('域名解析失败与网络不可达归为设备离线', () {
    expect(
      isOfflineSocketError(
        const SocketException(
          'Failed host lookup: lostmedia.wikidot.com',
          osError: OSError('No address associated with hostname', 7),
        ),
      ),
      isTrue,
    );
    expect(
      isOfflineSocketError(
        SocketException('Network is unreachable',
            osError: OSError('Network is unreachable', 101)),
      ),
      isTrue,
    );
    expect(
      isOfflineSocketError(
        SocketException('No route to host',
            osError: OSError('No route to host', 65)),
      ),
      isTrue,
    );
  });

  test('连接被拒绝与连接重置归为连接失败，不是设备离线', () {
    expect(
      isOfflineSocketError(
        SocketException('Connection refused',
            osError: OSError('Connection refused', 61)),
      ),
      isFalse,
    );
    expect(
      isOfflineSocketError(const SocketException('Connection reset by peer')),
      isFalse,
    );
  });

  test('超时与站点故障都有独立错误类型', () {
    expect(const RequestTimeoutError().code, 'timeout');
    expect(const ConnectionFailedError().code, 'connection_failed');
    expect(const NetworkUnavailableError().code, 'network_unavailable');
    expect(
      HttpStatusError(503, uri: Uri.parse('https://lostmedia.wikidot.com/'))
          .statusCode,
      503,
    );
    expect(
        const BudgetExhaustedError('2026-12-12', 120).code, 'budget_exhausted');
  });
}
