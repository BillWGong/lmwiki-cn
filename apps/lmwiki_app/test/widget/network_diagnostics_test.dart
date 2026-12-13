/// 网络诊断（NETDIAG-01）：固定探针结果、展开详情与脱敏报告。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/core/network_diagnostics.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/features/settings/network_diagnostics_page.dart';

class _FakeProbe implements NetworkProbe {
  _FakeProbe({this.failHost});

  final String? failHost;
  int calls = 0;

  @override
  Future<EndpointProbeResult> check(EndpointDefinition endpoint) async {
    calls += 1;
    final failed = endpoint.host == failHost;
    return EndpointProbeResult(
      endpoint: endpoint,
      checkedAt: DateTime.utc(2026, 12, 13, 9, 30),
      dnsMs: 3,
      tcpMs: 8,
      tlsMs: 9,
      ttfbMs: 18,
      totalMs: failed ? null : 23,
      statusCode: failed ? null : 200,
      error: failed ? 'timeout' : null,
    );
  }
}

const List<EndpointDefinition> _endpoints = <EndpointDefinition>[
  EndpointDefinition(
    id: 'wiki',
    name: '失传媒体中文维基',
    host: 'lostmedia.wikidot.com',
    path: '/robots.txt',
    kind: EndpointKind.wiki,
  ),
  EndpointDefinition(
    id: 'bilibili',
    name: '哔哩哔哩官方播放器',
    host: 'player.bilibili.com',
    path: '/player.html',
    kind: EndpointKind.player,
  ),
];

Future<void> _pump(WidgetTester tester, NetworkProbe probe) async {
  tester.view.physicalSize = const Size(1080, 1920);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(serifBody: false),
      home: NetworkDiagnosticsPage(probe: probe, endpoints: _endpoints),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('检测全部展示真实耗时并可展开详情', (WidgetTester tester) async {
    final probe = _FakeProbe();
    await _pump(tester, probe);

    expect(find.text('尚未检测'), findsOneWidget);
    await tester.tap(find.text('检测全部'));
    await tester.pump();
    await tester.pump();

    expect(probe.calls, 2);
    expect(find.text('正常'), findsNWidgets(2));
    expect(find.text('23ms'), findsNWidgets(2));
    expect(find.text('已检测 2/2'), findsOneWidget);

    await tester.tap(find.text('失传媒体中文维基'));
    await tester.pump();
    expect(find.text('DNS'), findsOneWidget);
    expect(find.text('3ms'), findsOneWidget);
    expect(find.text('TTFB'), findsOneWidget);
    expect(find.text('18ms'), findsOneWidget);
    expect(find.text('200'), findsOneWidget);
  });

  testWidgets('失败节点显示失败与错误原因，不伪造耗时', (WidgetTester tester) async {
    final probe = _FakeProbe(failHost: 'player.bilibili.com');
    await _pump(tester, probe);

    await tester.tap(find.text('检测全部'));
    await tester.pump();
    await tester.pump();

    expect(find.text('正常'), findsOneWidget);
    expect(find.text('失败'), findsOneWidget);
    expect(find.text('23ms'), findsOneWidget);

    await tester.tap(find.text('哔哩哔哩官方播放器'));
    await tester.pump();
    expect(find.text('错误'), findsOneWidget);
    expect(find.text('timeout'), findsOneWidget);
    expect(find.text('总耗时'), findsOneWidget);
  });

  test('报告只含端点、耗时与状态，不含查询参数或凭据', () {
    final results = <EndpointProbeResult>[
      for (final endpoint in _endpoints)
        EndpointProbeResult(
          endpoint: endpoint,
          checkedAt: DateTime.utc(2026, 12, 13, 9, 30),
          dnsMs: 3,
          tcpMs: 8,
          tlsMs: 9,
          ttfbMs: 18,
          totalMs: 23,
          statusCode: 200,
        ),
    ];
    final report = buildDiagnosticsReport(results);
    expect(report, contains('LMWiki CN 网络诊断'));
    expect(report, contains('失传媒体中文维基'));
    expect(report, contains('状态：正常 HTTP 200'));
    expect(report, contains('TTFB：18ms'));
    expect(report, isNot(contains('Cookie=')));
    expect(report, isNot(contains('token=')));
    expect(report, isNot(contains('?')));
  });

  test('端点注册表覆盖正文、账号、媒体与播放器', () {
    expect(
      defaultEndpoints.map((EndpointDefinition item) => item.kind).toSet(),
      containsAll(<EndpointKind>[
        EndpointKind.wiki,
        EndpointKind.account,
        EndpointKind.media,
        EndpointKind.player,
      ]),
    );
    expect(
      defaultEndpoints.any((EndpointDefinition item) => item.host.isEmpty),
      isFalse,
    );
  });
}
