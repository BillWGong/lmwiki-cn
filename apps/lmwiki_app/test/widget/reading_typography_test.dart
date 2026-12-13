/// 正文字排版：默认字号、行距、段距与随字号档位缩放。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/core/app_settings.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/design_system/app_typography.dart';
import 'package:lmwiki_app/features/article/article_renderer.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../support/fake_media_loader.dart';

Future<void> _pump(
  WidgetTester tester, {
  double scale = 1,
  ReadingFontFamily fontFamily = ReadingFontFamily.sans,
  List<ContentBlock>? blocks,
}) async {
  tester.view.physicalSize = const Size(420, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(serifBody: fontFamily == ReadingFontFamily.serif),
      home: Scaffold(
        body: SingleChildScrollView(
          child: ArticleBody(
            blocks: blocks ??
                <ContentBlock>[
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
                  ParagraphBlock(
                    inlines: <InlineContent>[
                      const TextInline(text: '加粗正文', marks: <String>['bold']),
                    ],
                  ),
                  QuoteBlock(
                    variant: '',
                    blocks: <ContentBlock>[
                      ParagraphBlock(
                        inlines: <InlineContent>[
                          const TextInline(text: '引用正文'),
                        ],
                      ),
                    ],
                  ),
                ],
            fontFamily: fontFamily,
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
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await _loadFont('NotoSansVI', const <String>[
      'assets/fonts/NotoSansVI-Regular.ttf',
      'assets/fonts/NotoSansVI-Bold.ttf',
    ]);
    await _loadFont('NotoSerifVI', const <String>[
      'assets/fonts/NotoSerifVI-Regular.ttf',
      'assets/fonts/NotoSerifVI-Bold.ttf',
    ]);
  });

  test('多语言回退包含内置拉丁/越南语子集', () {
    expect(AppFontFamilies.ui, contains('NotoSansVI'));
    expect(AppFontFamilies.serif, contains('NotoSerifVI'));
    expect(AppFontFamilies.serif.indexOf('NotoSerifVI'),
        lessThan(AppFontFamilies.serif.indexOf('serif')));
  });

  testWidgets('越南语预组合与分解附加符号都有可用回退', (WidgetTester tester) async {
    const composed = 'Bẽ bàng — Món ngon ngày xuân — Trò chuyện với chú chó trắng';
    // e + U+0303（组合波浪号）与 a + U+0300，验证不依赖 NFC 归一化。
    const decomposed = 'Be\u0303 ba\u0300ng — Mo\u0301n ngon';
    await _pump(
      tester,
      blocks: <ContentBlock>[
        ParagraphBlock(
          inlines: <InlineContent>[const TextInline(text: composed)],
        ),
        ParagraphBlock(
          inlines: <InlineContent>[const TextInline(text: decomposed)],
        ),
      ],
    );
    final style = _styleOf(tester, composed);
    expect(style?.fontFamilyFallback, contains('NotoSansVI'));
    expect(style?.fontWeight, FontWeight.w400);
    expect(tester.takeException(), isNull);
  });

  test('默认阅读设置为黑体、标准字号与 1.75 行距', () {
    const settings = AppSettings.defaults;
    expect(settings.readingFont, ReadingFont.sans);
    expect(settings.readingScale.factor, 1);
    expect(settings.readingLineHeight.factor, 1.75);
  });

  testWidgets('正文使用 16 号常规字重并保留中文行高', (WidgetTester tester) async {
    await _pump(tester);
    final paragraph = _styleOf(tester, '段落正文');
    expect(paragraph?.fontSize, closeTo(16 + 1.2, 0.01));
    expect(paragraph?.fontWeight, FontWeight.w400);
    expect(paragraph?.height, 1.75);
    expect(paragraph?.fontFamilyFallback, contains('PingFang SC'));

    // 首段略大，其后段落回到 16 号。
    final second = _styleOf(tester, '第二段正文');
    expect(second?.fontSize, 16);
    expect(second?.fontWeight, FontWeight.w400);

    final padding = tester.widget<Padding>(
      find
          .ancestor(of: find.text('段落正文'), matching: find.byType(Padding))
          .first,
    );
    expect((padding.padding as EdgeInsets).bottom, 16);
  });

  testWidgets('宋体选项保留常规字重', (WidgetTester tester) async {
    await _pump(tester, fontFamily: ReadingFontFamily.serif);
    final paragraph = _styleOf(tester, '段落正文');
    expect(paragraph?.fontWeight, FontWeight.w400);
    expect(paragraph?.fontFamilyFallback, contains('Songti SC'));
  });

  testWidgets('正文保留真实粗体，引用层级更轻', (WidgetTester tester) async {
    await _pump(tester);
    final bold = _styleOf(tester, '加粗正文');
    expect(bold?.fontWeight, FontWeight.w600);

    final quote = _styleOf(tester, '引用正文');
    expect(quote?.fontWeight, FontWeight.w400);
    expect(quote?.fontSize, closeTo(16 * 0.96, 0.01));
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

/// 把随包字体注册到测试引擎，便于做真实字形覆盖回归。
Future<void> _loadFont(String family, List<String> assets) async {
  final loader = FontLoader(family);
  for (final asset in assets) {
    loader.addFont(rootBundle.load(asset));
  }
  await loader.load();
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
