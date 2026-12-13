/// 隐藏会话验证：必须有超时，失败不当作未登录。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/features/community/official_session.dart';
import 'package:lmwiki_app/features/community/session_probe.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import '../support/fake_webview_platform.dart';

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  required Duration timeout,
  required FakeWebViewPlatform platform,
}) async {
  WebViewPlatform.instance = platform;
  final container = ProviderContainer();
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(body: SessionProbe(timeout: timeout)),
      ),
    ),
  );
  await tester.pump();
  return container;
}

void main() {
  testWidgets('页面无响应时按超时结束，不无限显示正在获取', (WidgetTester tester) async {
    final container = await _pump(
      tester,
      timeout: const Duration(milliseconds: 100),
      platform: FakeWebViewPlatform(),
    );
    expect(
      container.read(officialSessionProvider).status,
      OfficialSessionStatus.unverified,
    );

    await tester.pump(const Duration(milliseconds: 140));
    final state = container.read(officialSessionProvider);
    expect(state.status, OfficialSessionStatus.unavailable);
    expect(state.message, contains('验证超时'));
  });

  testWidgets('页面没有登录标记时降级为无法确认', (WidgetTester tester) async {
    final platform = FakeWebViewPlatform();
    final container = await _pump(
      tester,
      timeout: const Duration(seconds: 5),
      platform: platform,
    );
    final delegate =
        platform.lastController?.navigationDelegate as FakeNavigationDelegate?;
    delegate?.onPageFinished?.call('https://www.wikidot.com/account/activity');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    final state = container.read(officialSessionProvider);
    expect(state.status, OfficialSessionStatus.unavailable);
    expect(state.status, isNot(OfficialSessionStatus.signedOut));
  });
}
