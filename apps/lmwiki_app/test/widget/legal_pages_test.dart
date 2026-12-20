/// 应用内法律文本阅读页：许可证、第三方声明、隐私政策与内容授权。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/features/settings/legal_page.dart';

Future<void> _pumpDocument(
  WidgetTester tester,
  LegalDocument document,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: LegalDocumentPage(document: document),
    ),
  );
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('软件许可证页展示 BPL-1.0 状态与全文入口', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1236, 2745);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await _pumpDocument(tester, LegalDocument.appLicense);
    expect(find.text('BillW Public License 1.0'), findsOneWidget);
    expect(find.textContaining('LicenseRef-BillW-1.0'), findsOneWidget);
    expect(find.textContaining('不是 OSI'), findsOneWidget);
    expect(find.text('查看授权范围说明'), findsOneWidget);
    expect(find.text('查看历史版本 GPL-3.0 全文'), findsOneWidget);
    expect(find.textContaining('Covered Software'), findsOneWidget);
  });

  testWidgets('第三方许可证页展示真实依赖与字体声明', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1236, 2745);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await _pumpDocument(tester, LegalDocument.thirdParty);
    expect(find.textContaining('第三方组件与许可证声明'), findsOneWidget);
    expect(find.textContaining('SIL Open Font License 1.1'), findsWidgets);
    expect(find.textContaining('AndroidX Core'), findsOneWidget);
  });

  testWidgets('隐私政策页渲染列表与说明', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1236, 2745);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await _pumpDocument(tester, LegalDocument.privacy);
    expect(find.text('LMWiki CN 隐私政策'), findsOneWidget);
    expect(find.textContaining('不会上传'), findsOneWidget);
    expect(find.textContaining('并非完全匿名'), findsOneWidget);
    expect(find.textContaining('90 天'), findsWidgets);
  });

  testWidgets('Wiki 内容授权页说明 CC BY-SA 4.0 与媒体例外', (
    WidgetTester tester,
  ) async {
    await _pumpDocument(tester, LegalDocument.contentLicense);
    expect(find.text('CC BY-SA 4.0'), findsOneWidget);
    expect(find.textContaining('不是官方'), findsNothing);
    expect(find.textContaining('非官方第三方客户端'), findsOneWidget);
    expect(find.text('查看 CC BY-SA 4.0 许可条款'), findsOneWidget);
    expect(find.text('访问原文站点'), findsOneWidget);
  });
}
