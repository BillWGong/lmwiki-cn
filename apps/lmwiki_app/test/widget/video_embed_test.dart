/// 媒体嵌入：海报、点击播放、失效降级与外链。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/features/article/media/video_embed.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

EmbedBlock _bilibili({String title = '失传的动画短片'}) {
  const src = '//player.bilibili.com/player.html?bvid=BV1m3oZBJEu6';
  final resolved = EmbedPolicy.resolveEmbed(src);
  return EmbedBlock(
    provider: 'bilibili',
    src: src,
    title: title,
    embedUrl: resolved.embedUrl?.toString(),
    canonicalUrl: resolved.canonicalUrl?.toString(),
    videoId: resolved.videoId,
    mediaType: 'video',
    aspectRatio: 16 / 9,
    availability: resolved.availability,
  );
}

Future<void> _pump(
  WidgetTester tester,
  EmbedBlock block, {
  ValueChanged<Uri>? onOpen,
  EmbedPlayerBuilder? playerBuilder,
}) async {
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: MediaEmbed(
            block: block,
            onOpenExternal: onOpen ?? (_) {},
            playerBuilder: playerBuilder,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('默认只显示海报，点击后才创建播放器', (WidgetTester tester) async {
    var built = 0;
    await _pump(
      tester,
      _bilibili(),
      playerBuilder: (BuildContext context, EmbedPlayback playback) {
        built += 1;
        return const ColoredBox(
          color: Colors.black,
          child: Center(child: Text('PLAYER')),
        );
      },
    );

    expect(find.text('PLAYER'), findsNothing);
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    expect(find.text('失传的动画短片'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(built, 1);
    expect(find.text('PLAYER'), findsOneWidget);
    expect(find.byTooltip('全屏播放'), findsOneWidget);
  });

  testWidgets('点击播放不会打开外部浏览器', (WidgetTester tester) async {
    Uri? opened;
    await _pump(
      tester,
      _bilibili(),
      onOpen: (Uri uri) => opened = uri,
      playerBuilder: (BuildContext context, EmbedPlayback playback) =>
          const ColoredBox(color: Colors.black),
    );

    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(opened, isNull, reason: '播放应在应用内进行，不得跳转浏览器');
  });

  testWidgets('原视频入口打开哔哩哔哩页面', (WidgetTester tester) async {
    Uri? opened;
    await _pump(tester, _bilibili(), onOpen: (Uri uri) => opened = uri);

    await tester.tap(find.text('在哔哩哔哩观看'));
    expect(opened, Uri.parse('https://www.bilibili.com/video/BV1m3oZBJEu6'));
  });

  testWidgets('两个视频不会同时加载', (WidgetTester tester) async {
    var built = 0;
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: <Widget>[
                for (var i = 0; i < 2; i++)
                  MediaEmbed(
                    block: _bilibili(title: '视频 $i'),
                    onOpenExternal: (_) {},
                    playerBuilder:
                        (BuildContext context, EmbedPlayback playback) {
                          built += 1;
                          return const SizedBox.expand();
                        },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(built, 0);
    await tester.tap(find.byIcon(Icons.play_arrow_rounded).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(built, 1);
  });

  testWidgets('无法内嵌的地址给出真实外链，不显示无效按钮', (WidgetTester tester) async {
    Uri? opened;
    await _pump(
      tester,
      const EmbedBlock(
        provider: 'unknown',
        src: 'https://example.org/widget',
        title: '外部小工具',
        availability: 'unsupported',
      ),
      onOpen: (Uri uri) => opened = uri,
    );

    expect(find.text('外部小工具'), findsOneWidget);
    expect(find.text('此内容无法在应用内播放'), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);

    await tester.tap(find.text('打开'));
    expect(opened?.host, 'example.org');
  });

  testWidgets('没有任何有效地址时不显示打开按钮', (WidgetTester tester) async {
    await _pump(
      tester,
      const EmbedBlock(
        provider: 'bilibili',
        src: '//player.bilibili.com/player.html?bvid=BV1',
        title: '失效视频',
        availability: 'linkOnly',
      ),
    );

    expect(find.text('失效视频'), findsOneWidget);
    expect(find.text('此内容无法在应用内播放'), findsOneWidget);
    expect(find.text('打开'), findsNothing);
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
  });

  testWidgets('音频组件只提供外链', (WidgetTester tester) async {
    await _pump(
      tester,
      const EmbedBlock(
        provider: 'audio',
        src: 'https://lostmedia.cn/component/audio/?url=/a.mp3',
        title: '站内录音',
        url: 'https://lostmedia.cn/a.mp3',
        canonicalUrl: 'https://lostmedia.cn/a.mp3',
        mediaType: 'audio',
        availability: 'linkOnly',
      ),
    );

    expect(find.text('站内录音'), findsOneWidget);
    expect(find.byIcon(Icons.audiotrack_outlined), findsOneWidget);
    expect(find.text('打开'), findsOneWidget);
  });
}
