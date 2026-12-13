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

    notifier.report(
      SessionProbeResult.fromRaw('{"state":"unknown"}'),
    );
    expect(state().status, OfficialSessionStatus.unavailable);
    expect(state().identity?.name, 'H_W', reason: '无法确认不丢失已确认身份');

    notifier.report(
      SessionProbeResult.fromRaw('{"state":"signed_out","evidence":"login-form"}'),
    );
    expect(state().status, OfficialSessionStatus.expired);

    notifier.requestVerification();
    expect(state().status, OfficialSessionStatus.unverified);
    expect(state().identity, isNull);

    notifier.report(
      SessionProbeResult.fromRaw('{"state":"signed_out","evidence":"login-form"}'),
    );
    expect(state().status, OfficialSessionStatus.signedOut);
  });
}
