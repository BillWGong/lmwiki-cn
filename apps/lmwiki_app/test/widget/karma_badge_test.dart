/// Karma 等级组件：中文名称与中性图标一致，不伪造分格或数值。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/features/community/widgets/karma_badge.dart';

Future<void> _pump(
  WidgetTester tester,
  String level, {
  bool dark = false,
  bool showTitle = true,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: dark
          ? AppTheme.dark(serifBody: false)
          : AppTheme.light(serifBody: false),
      home: Scaffold(
        body: Center(
          child: KarmaBadge(level: level, showTitle: showTitle),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  test('等级名称与官方原文对应，未知值原样保留', () {
    expect(KarmaBadge.labelOf('none'), '无');
    expect(KarmaBadge.labelOf('low'), '低');
    expect(KarmaBadge.labelOf('medium'), '中');
    expect(KarmaBadge.labelOf('high'), '高');
    expect(KarmaBadge.labelOf('very high'), '很高');
    expect(KarmaBadge.labelOf('guru'), 'guru');
    expect(KarmaBadge.labelOf('custom'), 'custom');
  });

  testWidgets('浅色与深色主题都显示图标与中文等级', (WidgetTester tester) async {
    await _pump(tester, 'guru');
    expect(find.text('Karma · guru'), findsOneWidget);
    expect(find.byIcon(Icons.workspace_premium_outlined), findsOneWidget);
    expect(find.bySemanticsLabel('Karma 等级：guru'), findsOneWidget);

    await _pump(tester, 'high', dark: true);
    expect(find.text('Karma · 高'), findsOneWidget);
    expect(find.byIcon(Icons.workspace_premium_outlined), findsOneWidget);

    // 行内使用时不重复「Karma」前缀，只显示图标与等级。
    await _pump(tester, 'high', showTitle: false);
    expect(find.text('高'), findsOneWidget);
    expect(find.textContaining('Karma ·'), findsNothing);
    expect(find.bySemanticsLabel('Karma 等级：高'), findsOneWidget);
  });
}
