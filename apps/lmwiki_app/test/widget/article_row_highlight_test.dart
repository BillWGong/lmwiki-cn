/// 搜索标题高亮：只改变命中片段颜色，不改变标题完整性。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/design_system/components/article_row.dart';

Future<void> _pump(WidgetTester tester, {String? highlight}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(serifBody: false),
      home: Scaffold(
        body: ArticleRow(
          title: 'KANG虚拟机（2019）',
          highlight: highlight,
          onTap: () {},
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('命中片段使用强调色，标题保持完整', (WidgetTester tester) async {
    await _pump(tester, highlight: 'kang');
    final text = tester.widget<Text>(find.byType(Text).first);
    final span = text.textSpan! as TextSpan;
    final children = span.children;
    expect(children, isNotNull);
    final highlighted = children!
        .whereType<TextSpan>()
        .where((TextSpan item) => item.style?.color != null)
        .toList(growable: false);
    expect(highlighted, hasLength(1));
    expect(highlighted.first.text, 'KANG');
    final plain = children
        .whereType<TextSpan>()
        .map((TextSpan item) => item.text ?? '')
        .join();
    expect(plain, 'KANG虚拟机（2019）');
  });

  testWidgets('没有命中时不创建富文本，标题保持原样', (WidgetTester tester) async {
    await _pump(tester, highlight: '不存在');
    final text = tester.widget<Text>(find.byType(Text).first);
    expect(text.data, 'KANG虚拟机（2019）');
  });
}
