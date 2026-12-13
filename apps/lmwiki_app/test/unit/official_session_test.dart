/// 官方会话状态模型：只依据官方页面证据，不冒充登录。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/features/community/official_session.dart';

void main() {
  test('解析页面返回的 JSON 证据', () {
    final signedIn = SessionProbeResult.fromRaw(
      '{"state":"signed_in","name":"H_W","profileUrl":"https://www.wikidot.com/user:info/h-w",'
      '"avatarUrl":"https://www.wikidot.com/avatar.php?userid=1","evidence":"login-status-user"}',
    );
    expect(signedIn.status, OfficialSessionStatus.signedIn);
    expect(signedIn.identity?.name, 'H_W');
    expect(signedIn.identity?.profileUrl, contains('user:info/h-w'));
    expect(signedIn.evidence, 'login-status-user');

    final signedOut = SessionProbeResult.fromRaw(
      '{"state":"signed_out","evidence":"login-form"}',
    );
    expect(signedOut.status, OfficialSessionStatus.signedOut);

    // 未知 / 非 JSON / 空值一律「暂时无法确认」，不能当作未登录。
    expect(
      SessionProbeResult.fromRaw('{"state":"unknown"}').status,
      OfficialSessionStatus.unavailable,
    );
    expect(
      SessionProbeResult.fromRaw('not-json').status,
      OfficialSessionStatus.unavailable,
    );
    expect(
      SessionProbeResult.fromRaw(null).status,
      OfficialSessionStatus.unavailable,
    );
  });

  test('身份字段只接受 https，拒绝脚本与用户信息', () {
    final result = SessionProbeResult.fromRaw(
      '{"state":"signed_in","name":"A",'
      '"profileUrl":"javascript:alert(1)",'
      '"avatarUrl":"https://user:pass@evil.example/a.png"}',
    );
    expect(result.status, OfficialSessionStatus.signedIn);
    expect(result.identity?.profileUrl, isNull);
    expect(result.identity?.avatarUrl, isNull);
  });

  test('账号菜单只确认已登录，没有用户名时不伪造身份', () {
    final result = SessionProbeResult.fromRaw(
      '{"state":"signed_in","name":"","profileUrl":"",'
      '"avatarUrl":"https://www.wikidot.com/avatar.php?userid=1",'
      '"evidence":"account-menu"}',
    );
    expect(result.status, OfficialSessionStatus.signedIn);
    expect(result.identity, isNull);
    expect(result.evidence, 'account-menu');
  });

  test('状态迁移：登录、过期、无法确认与重新验证', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(officialSessionProvider.notifier);
    OfficialSessionState state() => container.read(officialSessionProvider);

    expect(state().status, OfficialSessionStatus.unverified);

    notifier.report(
      SessionProbeResult.fromRaw(
        '{"state":"signed_in","name":"H_W",'
        '"profileUrl":"https://www.wikidot.com/user:info/h-w",'
        '"evidence":"login-status-user"}',
      ),
    );
    expect(state().status, OfficialSessionStatus.signedIn);
    expect(state().identity?.name, 'H_W');

    // 只看到退出入口时仍确认已登录，但没有用户名也不伪造。
    notifier.report(
      SessionProbeResult.fromRaw(
        '{"state":"signed_in","name":"","evidence":"logout-link"}',
      ),
    );
    expect(state().status, OfficialSessionStatus.signedIn);
    expect(state().identity?.name, 'H_W', reason: '保留上次已确认的身份');

    notifier.report(SessionProbeResult.fromRaw('{"state":"unknown"}'));
    expect(state().status, OfficialSessionStatus.unavailable);
    expect(state().identity?.name, 'H_W', reason: '无法确认不丢失已确认身份');

    notifier.report(
      SessionProbeResult.fromRaw(
        '{"state":"signed_out","evidence":"login-form"}',
      ),
    );
    expect(state().status, OfficialSessionStatus.expired);
    expect(state().identity?.name, 'H_W', reason: '保留上次确认的身份用于说明');
    expect(state().identityCached, isTrue);

    notifier.requestVerification();
    expect(state().status, OfficialSessionStatus.unverified);
    expect(state().identity?.name, 'H_W', reason: '重新验证期间保留缓存身份');

    notifier.report(
      SessionProbeResult.fromRaw(
        '{"state":"signed_out","evidence":"login-form"}',
      ),
    );
    expect(state().status, OfficialSessionStatus.expired);
    expect(state().identity?.name, 'H_W');
  });

  test('冷启动恢复：先展示缓存身份，复验失败不退出登录', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(officialSessionProvider.notifier);
    OfficialSessionState state() => container.read(officialSessionProvider);

    notifier.restore(
      identity: const OfficialIdentity(
        name: 'H_W',
        profileUrl: 'https://www.wikidot.com/user:info/h-w',
        avatarUrl: 'https://www.wikidot.com/avatar.php?userid=1',
      ),
      verifiedAt: DateTime.utc(2026, 12, 13, 8),
    );
    expect(state().status, OfficialSessionStatus.unverified);
    expect(state().identity?.name, 'H_W');
    expect(state().identityCached, isTrue);
    expect(state().hasCachedIdentity, isTrue);

    notifier.report(
      const SessionProbeResult(
        status: OfficialSessionStatus.unavailable,
        evidence: 'timeout',
        message: '验证超时',
      ),
    );
    expect(state().status, OfficialSessionStatus.unavailable);
    expect(state().identity?.name, 'H_W');
    expect(state().identityCached, isTrue, reason: '网络失败不等于退出登录');

    notifier.report(
      SessionProbeResult.fromRaw(
        '{"state":"signed_in","name":"H_W","evidence":"user-link"}',
      ),
    );
    expect(state().status, OfficialSessionStatus.signedIn);
    expect(state().identityCached, isFalse, reason: '本次已验证');

    notifier.report(
      SessionProbeResult.fromRaw(
        '{"state":"signed_out","evidence":"login-form"}',
      ),
    );
    notifier.report(
      SessionProbeResult.fromRaw(
        '{"state":"signed_out","evidence":"login-form"}',
      ),
    );
    expect(
      state().status,
      OfficialSessionStatus.expired,
      reason: '已有身份时明确未登录显示为会话结束',
    );
  });

  test('没有缓存身份时明确未登录保持 signedOut', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(officialSessionProvider.notifier);
    notifier.report(
      SessionProbeResult.fromRaw(
        '{"state":"signed_out","evidence":"login-form"}',
      ),
    );
    expect(
      container.read(officialSessionProvider).status,
      OfficialSessionStatus.signedOut,
    );
  });
}
