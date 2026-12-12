/// 渲染器覆盖：全部 ContentBlock 与 InlineContent 都必须有真实渲染或显式降级。
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/features/article/article_renderer.dart';
import 'package:lmwiki_app/features/article/media/media_loader.dart';
import 'package:lmwiki_app/features/article/media/video_embed.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../support/fake_media_loader.dart';

Future<void> _pump(
  WidgetTester tester,
  List<ContentBlock> blocks, {
  ValueChanged<String>? onInternalLink,
  ValueChanged<Uri>? onExternalLink,
  ValueChanged<int>? onFootnoteTap,
  MediaLoader? media,
  EmbedPlayerBuilder? embedPlayerBuilder,
}) async {
  tester.view.physicalSize = const Size(420, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: ArticleBody(
            blocks: blocks,
            fontFamily: ReadingFontFamily.serif,
            scale: 1,
            media: media ?? FakeMediaLoader(),
            embedPlayerBuilder: embedPlayerBuilder,
            onInternalLink: onInternalLink ?? (_) {},
            onExternalLink: onExternalLink ?? (_) {},
            onFootnoteTap: onFootnoteTap,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('全部内容块类型都有真实渲染', (WidgetTester tester) async {
    final blocks = <ContentBlock>[
      HeadingBlock(
        level: 2,
        inlines: <InlineContent>[TextInline(text: '章节标题')],
      ),
      ParagraphBlock(inlines: <InlineContent>[TextInline(text: '段落正文')]),
      ListBlock(
        ordered: false,
        items: <ListItem>[
          ListItem(
            inlines: <InlineContent>[TextInline(text: '列表项一')],
            children: <ContentBlock>[
              ListBlock(
                ordered: true,
                items: <ListItem>[
                  ListItem(inlines: <InlineContent>[TextInline(text: '嵌套列表项')]),
                ],
              ),
            ],
          ),
        ],
      ),
      QuoteBlock(
        variant: 'error',
        blocks: <ContentBlock>[
          ParagraphBlock(inlines: <InlineContent>[TextInline(text: '引用内容')]),
        ],
      ),
      const CodeBlock(text: 'print("hi")'),
      const DividerBlock(),
      ImageBlock(
        src: 'https://lostmedia.wikidot.com/local--files/x/a.png',
        alt: '示意图',
        gate: const ImageGate(
          kind: 'adult',
          title: '内容提示',
          message: '需要前往原文查看',
        ),
      ),
      GalleryBlock(
        images: <GalleryImage>[const GalleryImage(src: 'x', alt: '画廊图一')],
        collapseLabel: '展开全部',
      ),
      TableBlock(
        rows: <List<List<InlineContent>>>[
          <List<InlineContent>>[
            <InlineContent>[const TextInline(text: '表头A')],
            <InlineContent>[const TextInline(text: '表头B')],
          ],
          <List<InlineContent>>[
            <InlineContent>[const TextInline(text: '单元格A')],
            <InlineContent>[const TextInline(text: '单元格B')],
          ],
        ],
        headerRows: 1,
      ),
      FoundRecordBlock(
        headers: const <String>['日期', '内容'],
        rows: <Map<String, String>>[
          <String, String>{'日期': '2020', '内容': '寻回'},
        ],
      ),
      FootnotesBlock(
        title: '脚注',
        items: <FootnoteItem>[
          FootnoteItem(
            index: 1,
            inlines: <InlineContent>[const TextInline(text: '脚注内容')],
          ),
        ],
      ),
      CollapsibleBlock(
        label: '折叠标题',
        blocks: <ContentBlock>[
          ParagraphBlock(
            inlines: <InlineContent>[const TextInline(text: '折叠内容')],
          ),
        ],
      ),
      TabViewBlock(
        tabs: <TabItem>[
          TabItem(
            label: '标签一',
            blocks: <ContentBlock>[
              ParagraphBlock(
                inlines: <InlineContent>[const TextInline(text: '页一内容')],
              ),
            ],
          ),
          TabItem(
            label: '标签二',
            blocks: <ContentBlock>[
              ParagraphBlock(
                inlines: <InlineContent>[const TextInline(text: '页二内容')],
              ),
            ],
          ),
        ],
      ),
      const EmbedBlock(
        provider: 'bilibili',
        src: '//player.bilibili.com/player.html?bvid=BV1m3oZBJEu6',
        title: '视频标题',
        embedUrl: 'https://player.bilibili.com/player.html?bvid=BV1m3oZBJEu6&autoplay=0',
        canonicalUrl: 'https://www.bilibili.com/video/BV1m3oZBJEu6',
        videoId: 'BV1m3oZBJEu6',
        mediaType: 'video',
        availability: 'available',
      ),
      UnsupportedBlock(
        element: 'div',
        classes: const <String>['custom-widget'],
        text: '未支持文本',
        htmlExcerpt: '<div/>',
      ),
    ];

    Uri? opened;
    await _pump(
      tester,
      blocks,
      onExternalLink: (Uri uri) => opened = uri,
      embedPlayerBuilder: (BuildContext context, EmbedPlayback playback) =>
          const Text('STUB_PLAYER'),
    );

    expect(find.text('章节标题'), findsOneWidget);
    expect(find.text('段落正文'), findsOneWidget);
    expect(find.text('列表项一'), findsOneWidget);
    expect(find.text('嵌套列表项'), findsOneWidget);
    expect(find.text('引用内容'), findsOneWidget);
    expect(find.text('print("hi")'), findsOneWidget);
    // 内容警告默认折叠：先给提示，不请求图片。
    expect(find.text('内容提示'), findsOneWidget);
    expect(find.text('需要前往原文查看'), findsOneWidget);
    expect(find.text('画廊图一'), findsOneWidget);
    expect(find.text('展开全部'), findsOneWidget);
    expect(find.text('表头A'), findsOneWidget);
    expect(find.text('单元格B'), findsOneWidget);
    expect(find.text('寻回'), findsOneWidget);
    expect(find.text('脚注内容'), findsOneWidget);
    expect(find.text('折叠内容'), findsNothing);
    expect(find.text('页一内容'), findsOneWidget);
    expect(find.text('页二内容'), findsNothing);
    expect(find.text('视频标题'), findsOneWidget);
    expect(find.text('在哔哩哔哩观看'), findsOneWidget);
    expect(find.text('未支持文本'), findsOneWidget);

    await tester.tap(find.text('折叠标题'));
    await tester.pumpAndSettle();
    expect(find.text('折叠内容'), findsOneWidget);

    await tester.tap(find.text('标签二'));
    await tester.pumpAndSettle();
    expect(find.text('页二内容'), findsOneWidget);

    await tester.tap(find.text('在哔哩哔哩观看'));
    expect(opened?.host, 'www.bilibili.com');

    // 点击海报才开始加载播放器。
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pump();
    expect(find.text('STUB_PLAYER'), findsOneWidget);
  });

  testWidgets('全部行内类型都有真实渲染', (WidgetTester tester) async {
    String? internal;
    Uri? external;
    final blocks = <ContentBlock>[
      ParagraphBlock(
        inlines: <InlineContent>[
          const TextInline(text: '粗体', marks: <String>['bold']),
          const TextInline(text: '斜体', marks: <String>['italic']),
          const LinkInline(href: '/kang', text: '站内链接', internal: true),
          const LinkInline(
            href: 'https://example.org/x',
            text: '外部链接',
            internal: false,
          ),
          const LinkInline(
            href: 'javascript:alert(1)',
            text: '脚本链接',
            internal: false,
          ),
          const UserInline(name: 'BillWGong'),
          const ImageInline(src: 'x', alt: '示意图'),
          const FootnoteRefInline(index: 1),
        ],
      ),
    ];
    int? footnote;
    await _pump(
      tester,
      blocks,
      onInternalLink: (String slug) => internal = slug,
      onExternalLink: (Uri uri) => external = uri,
      onFootnoteTap: (int index) => footnote = index,
    );

    final rich = tester.widget<RichText>(
      find
          .descendant(
            of: find.byType(ArticleBody),
            matching: find.byType(RichText),
          )
          .first,
    );
    final spans = <TextSpan>[];
    void walk(InlineSpan span) {
      if (span is TextSpan) {
        spans.add(span);
        for (final child in span.children ?? const <InlineSpan>[]) {
          walk(child);
        }
      }
    }

    walk(rich.text);
    final bold = spans.firstWhere((TextSpan span) => span.text == '粗体');
    expect(bold.style?.fontWeight, FontWeight.w600);
    final italic = spans.firstWhere((TextSpan span) => span.text == '斜体');
    expect(italic.style?.fontStyle, FontStyle.italic);

    final link = spans.firstWhere((TextSpan span) => span.text == '站内链接');
    expect(link.recognizer, isA<TapGestureRecognizer>());
    (link.recognizer! as TapGestureRecognizer).onTap!();
    expect(internal, '/kang');

    // 可信 HTTPS 外链直接交给系统浏览器；脚本协议一律不可点击。
    final outbound = spans.firstWhere((TextSpan span) => span.text == '外部链接');
    expect(outbound.recognizer, isA<TapGestureRecognizer>());
    (outbound.recognizer! as TapGestureRecognizer).onTap!();
    expect(external?.host, 'example.org');

    final unsafe = spans.firstWhere((TextSpan span) => span.text == '脚本链接');
    expect(unsafe.recognizer, isNull);

    expect(spans.any((TextSpan span) => span.text == 'BillWGong'), isTrue);
    expect(spans.any((TextSpan span) => span.text == '［图片：示意图］'), isTrue);

    await tester.tap(find.byKey(const ValueKey<String>('footnote-ref-1')));
    await tester.pump();
    expect(footnote, 1);
  });
}
