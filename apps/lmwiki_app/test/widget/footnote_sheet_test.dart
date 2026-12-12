/// 脚注弹层：宽度、最大高度、滚动与极端内容。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/features/article/article_page.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

FootnoteItem _item(List<InlineContent> inlines) =>
    FootnoteItem(index: 1, inlines: inlines);

Future<void> _openSheet(
  WidgetTester tester,
  FootnoteItem item, {
  Size size = const Size(400, 800),
  double textScale = 1,
  int referenceCount = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (BuildContext context, Widget? child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(textScaler: TextScaler.linear(textScale)),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => showFootnoteSheet(
              context,
              index: 1,
              item: item,
              referenceCount: referenceCount,
              onInternalLink: (_) {},
              onExternalLink: (_) {},
            ),
            child: const Text('打开脚注'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开脚注'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('短脚注高度自适应且铺满宽度', (WidgetTester tester) async {
    await _openSheet(
      tester,
      _item(<InlineContent>[const TextInline(text: '公开讨论帖发布于 2017 年。')]),
    );

    expect(tester.takeException(), isNull);
    final size = tester.getSize(find.byType(FootnoteSheet));
    expect(size.width, closeTo(400, 1));
    expect(size.height, lessThan(400));
    expect(find.text('在文末定位'), findsOneWidget);
  });

  testWidgets('长脚注限制在可用高度的 75% 并可滚动', (WidgetTester tester) async {
    final long = <InlineContent>[
      for (var i = 1; i <= 12; i++)
        TextInline(text: '第 $i 段脚注内容，用于验证长文本在弹层内部滚动，而不是把操作区挤出屏幕。'),
    ];
    await _openSheet(tester, _item(long));

    expect(tester.takeException(), isNull);
    final size = tester.getSize(find.byType(FootnoteSheet));
    expect(size.height, lessThanOrEqualTo(800 * 0.75 + 1));
    expect(find.text('在文末定位'), findsOneWidget);

    // 弹层内部滚动后仍能看到后面的段落。
    await tester.drag(
      find.descendant(
        of: find.byType(FootnoteSheet),
        matching: find.byType(SingleChildScrollView),
      ),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('第 12 段'), findsOneWidget);
  });

  testWidgets('超长 URL 不会横向溢出', (WidgetTester tester) async {
    final url = 'https://lostmedia.wikidot.com/${'a' * 180}';
    await _openSheet(
      tester,
      _item(<InlineContent>[TextInline(text: '来源：$url')]),
    );

    expect(tester.takeException(), isNull);
    final sheet = tester.getSize(find.byType(FootnoteSheet));
    expect(sheet.width, closeTo(400, 1));
    final text = tester.getSize(find.textContaining('来源：'));
    expect(text.width, lessThanOrEqualTo(sheet.width));
  });

  testWidgets('系统特大字号下弹层仍可读且不溢出', (WidgetTester tester) async {
    await _openSheet(
      tester,
      _item(<InlineContent>[const TextInline(text: '这是一条在特大字号下检查排版的脚注说明。')]),
      textScale: 2,
    );

    expect(tester.takeException(), isNull);
    expect(find.text('脚注 1'), findsOneWidget);
    expect(find.text('在文末定位'), findsOneWidget);
    final size = tester.getSize(find.byType(FootnoteSheet));
    expect(size.height, lessThanOrEqualTo(800 * 0.75 + 1));
  });

  testWidgets('小屏幕与横屏下宽度跟随屏幕', (WidgetTester tester) async {
    await _openSheet(
      tester,
      _item(<InlineContent>[const TextInline(text: '小屏幕脚注。')]),
      size: const Size(640, 360),
    );

    expect(tester.takeException(), isNull);
    final size = tester.getSize(find.byType(FootnoteSheet));
    expect(size.width, closeTo(640, 1));
    expect(size.height, lessThanOrEqualTo(360 * 0.75 + 1));
    expect(find.text('在文末定位'), findsOneWidget);
  });

  testWidgets('多引用提示与操作区同时可见', (WidgetTester tester) async {
    await _openSheet(
      tester,
      _item(<InlineContent>[const TextInline(text: '多引用脚注。')]),
      referenceCount: 3,
    );

    expect(find.text('正文中引用 3 处'), findsOneWidget);
    expect(find.text('在文末定位'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
