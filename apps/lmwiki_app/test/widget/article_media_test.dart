/// 正文图片：加载、失败重试、长图折叠、图库查看器与缩放。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/features/article/article_renderer.dart';
import 'package:lmwiki_app/features/article/media/article_image.dart';
import 'package:lmwiki_app/features/article/media/image_viewer.dart';
import 'package:lmwiki_app/features/article/media/media_loader.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../support/fake_media_loader.dart';

const String _imageUrl =
    'https://lostmedia.wdfiles.com/local--files/demo/a.png';

Future<void> _pump(
  WidgetTester tester,
  List<ContentBlock> blocks,
  FakeMediaLoader media,
) async {
  tester.view.physicalSize = const Size(420, 1600);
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
            media: media,
            onInternalLink: (_) {},
            onExternalLink: (_) {},
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

ImageBlock _image({
  String src = _imageUrl,
  ImageGate? gate,
  List<InlineContent> caption = const <InlineContent>[],
}) {
  return ImageBlock(src: src, alt: '示例图', caption: caption, gate: gate);
}

void main() {
  testWidgets('图片加载成功后显示图片与图注', (WidgetTester tester) async {
    final media = FakeMediaLoader();
    await _pump(tester, <ContentBlock>[
      _image(caption: <InlineContent>[const TextInline(text: '一张历史截图')]),
    ], media);

    expect(media.requests, hasLength(1));
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('一张历史截图'), findsOneWidget);
  });

  testWidgets('加载失败显示重试，重试成功后显示图片', (WidgetTester tester) async {
    final media = FakeMediaLoader(error: const MediaLoadError('图片没有加载出来'));
    await _pump(tester, <ContentBlock>[_image()], media);

    expect(find.text('图片没有加载出来'), findsOneWidget);
    expect(find.byType(Image), findsNothing);

    media.error = null;
    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(Image), findsOneWidget);
    expect(find.text('重试'), findsNothing);
  });

  testWidgets('长图默认折叠，展开才请求并可以再次收起', (WidgetTester tester) async {
    final media = FakeMediaLoader();
    await _pump(tester, <ContentBlock>[
      _image(
        gate: const ImageGate(
          kind: 'long',
          title: '图片过长',
          message: '本图因过长而影响排版，默认将其折叠。 部分长图可能由于过大，导致展开后的缩略图非常模糊。',
          revealLabel: '点击展开长图',
        ),
      ),
    ], media);

    expect(find.text('图片过长'), findsOneWidget);
    expect(find.textContaining('本图因过长而影响排版'), findsOneWidget);
    expect(find.text('点击展开长图'), findsOneWidget);
    expect(media.requests, isEmpty, reason: '折叠状态下不请求图片');

    await tester.tap(find.text('点击展开长图'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));

    expect(media.requests, hasLength(1));
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('收起长图'), findsOneWidget);

    await tester.pumpAndSettle();
    await tester.tap(find.text('收起长图'));
    await tester.pump();

    expect(find.byType(Image), findsNothing);
    expect(find.text('点击展开长图'), findsOneWidget);
  });

  testWidgets('内容警告展开后才请求图片', (WidgetTester tester) async {
    final media = FakeMediaLoader();
    await _pump(tester, <ContentBlock>[
      _image(
        gate: const ImageGate(
          kind: 'adult',
          title: '成人内容',
          message: '本图包含成人内容。',
          revealLabel: '点击显示',
        ),
      ),
    ], media);

    expect(media.requests, isEmpty);
    await tester.tap(find.text('点击显示'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(media.requests, hasLength(1));
  });

  testWidgets('图库缩略图在可见时才请求', (WidgetTester tester) async {
    final media = FakeMediaLoader();
    await _pump(tester, <ContentBlock>[
      GalleryBlock(
        images: <GalleryImage>[
          const GalleryImage(src: _imageUrl, alt: '图一'),
          const GalleryImage(src: _imageUrl, alt: '图二'),
        ],
      ),
    ], media);
    await tester.pump(const Duration(milliseconds: 50));

    expect(media.requests, hasLength(2));
    expect(find.byType(Image), findsNWidgets(2));

    // 真实解码完成后，缩略图应画出像素而不是占位图标。
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pump();
    final painted = tester
        .widgetList<RawImage>(find.byType(RawImage))
        .where((RawImage image) => image.image != null);
    expect(painted, isNotEmpty);
  });

  testWidgets('图库打开多图查看器并可切换与缩放', (WidgetTester tester) async {
    final media = FakeMediaLoader();
    await _pump(tester, <ContentBlock>[
      GalleryBlock(
        images: <GalleryImage>[
          const GalleryImage(src: _imageUrl, alt: '图一'),
          const GalleryImage(src: _imageUrl, alt: '图二'),
          const GalleryImage(src: _imageUrl, alt: '图三'),
        ],
      ),
    ], media);

    expect(find.byType(ArticleImage), findsNWidgets(3));

    await tester.tap(find.byKey(const ValueKey<String>('gallery-tile-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byType(ImageViewerPage), findsOneWidget);
    expect(find.text('2 / 3'), findsOneWidget);
    expect(find.text('图二'), findsWidgets);

    // 双击放大。
    final viewer = find.byType(InteractiveViewer);
    expect(viewer, findsOneWidget);
    expect(tester.getSize(viewer), const Size(420, 1600));
    await tester.tap(viewer);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(viewer);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 250));
    final controller = tester
        .widget<InteractiveViewer>(viewer)
        .transformationController!;
    expect(controller.value.getMaxScaleOnAxis(), greaterThan(1.2));

    await tester.tap(find.byTooltip('关闭'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byType(ImageViewerPage), findsNothing);
  });

  testWidgets('单张图片点击进入全屏查看器', (WidgetTester tester) async {
    final media = FakeMediaLoader();
    await _pump(tester, <ContentBlock>[_image()], media);
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.byType(Image).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byType(ImageViewerPage), findsOneWidget);
  });

  testWidgets('只请求视口附近的图片，不批量预取', (WidgetTester tester) async {
    final media = FakeMediaLoader();
    await _pump(tester, <ContentBlock>[
      for (var i = 0; i < 30; i++)
        _image(src: 'https://lostmedia.wdfiles.com/local--files/demo/p-$i.png'),
    ], media);
    await tester.pump(const Duration(milliseconds: 50));

    expect(media.requests, isNotEmpty);
    expect(media.requests.length, lessThan(30), reason: '远低于屏幕的图片不应请求');
  });

  testWidgets('滚动到图片附近后才发起请求', (WidgetTester tester) async {
    final media = FakeMediaLoader();
    await _pump(tester, <ContentBlock>[
      for (var i = 0; i < 30; i++)
        _image(src: 'https://lostmedia.wdfiles.com/local--files/demo/p-$i.png'),
    ], media);
    await tester.pump(const Duration(milliseconds: 50));
    final initial = media.requests.length;
    expect(initial, lessThan(30));

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -1800),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(media.requests.length, greaterThan(initial));
  });

  testWidgets('站外图片地址不发起请求', (WidgetTester tester) async {
    final media = FakeMediaLoader();
    await _pump(tester, <ContentBlock>[
      _image(src: 'https://evil.example/a.png'),
    ], media);

    expect(media.requests, isEmpty);
    expect(find.text('这张图片无法在应用内显示'), findsOneWidget);
  });
}
