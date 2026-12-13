/// 正文字排版：默认字号、行距、段距与随字号档位缩放。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/core/app_settings.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/features/article/article_renderer.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../support/fake_media_loader.dart';

Future<void> _pump(WidgetTester tester, {double scale = 1}) async {
  tester.view.physicalSize = const Size(420, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: ArticleBody(
            blocks: <ContentBlock>[
              HeadingBlock(
                level: 2,
                inlines: <InlineContent>[const TextInline(text: '章节标题')],
              ),
              ParagraphBlock(
                inlines: <InlineContent>[const TextInline(text: '段落正文')],
              ),
              ParagraphBlock(
                inlines: <InlineContent>[const TextInline(text: '第二段正文')],
              ),
            ],
            fontFamily: ReadingFontFamily.serif,
            scale: scale,
            lineHeight: AppSettings.defaults.readingLineHeight.factor,
            media: FakeMediaLoader(),
            onInternalLink: (_) {},
            onExternalLink: (_) {},
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  test('默认阅读设置为宋体、标准字号与 1.75 行距', () {
    const settings = AppSettings.defaults;
    expect(settings.readingFont, ReadingFont.serif);
    expect(settings.readingScale.factor, 1);
    expect(settings.readingLineHeight.factor, 1.75);
  });

  testWidgets('正文使用 16 号字并保留中文行高', (WidgetTester tester) async {
    await _pump(tester);
    final paragraph = _styleOf(tester, '段落正文');
    expect(paragraph?.fontSize, closeTo(16 + 1.2, 0.01));
    expect(paragraph?.height, 1.75);
    expect(paragraph?.fontFamilyFallback, contains('Songti SC'));

    // 首段略大，其后段落回到 16 号。
    final second = _styleOf(tester, '第二段正文');
    expect(second?.fontSize, 16);

    final padding = tester.widget<Padding>(
      find
          .ancestor(of: find.text('段落正文'), matching: find.byType(Padding))
          .first,
    );
    expect((padding.padding as EdgeInsets).bottom, 16);
  });

  testWidgets('标题与段距随字号档位一起放大', (WidgetTester tester) async {
    await _pump(tester, scale: 1.3);
    final heading = _styleOf(tester, '章节标题');
    expect(heading?.fontSize, closeTo(18 * 1.3, 0.01));

    final padding = tester.widget<Padding>(
      find
          .ancestor(of: find.text('段落正文'), matching: find.byType(Padding))
          .first,
    );
    expect((padding.padding as EdgeInsets).bottom, closeTo(16 * 1.3, 0.01));
  });
}

/// 取指定文字所在行内片段的有效样式。
TextStyle? _styleOf(WidgetTester tester, String text) {
  final rich = tester.widget<RichText>(
    find
        .byWidgetPredicate(
          (Widget widget) =>
              widget is RichText && widget.text.toPlainText().contains(text),
        )
        .first,
  );
  TextStyle? found;
  void walk(InlineSpan span) {
    if (found != null || span is! TextSpan) return;
    if (span.text == text) {
      found = span.style;
      return;
    }
    for (final child in span.children ?? const <InlineSpan>[]) {
      walk(child);
    }
  }

  walk(rich.text);
  return found;
}
