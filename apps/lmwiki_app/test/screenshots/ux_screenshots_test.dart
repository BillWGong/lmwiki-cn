/// UI/UX 审查截图（仅本地生成，默认跳过 CI）。
///
/// 运行：
/// `UX_SCREENSHOTS=1 flutter test test/screenshots/ux_screenshots_test.dart --update-goldens`
///
/// 输出到 `docs/screenshots/phase5_2/current/`（历史 Phase 5.1 在 `ux/`）。
/// 需要 macOS 上的 Noto Sans CJK 与宋体字体；截图用于人工视觉审查，
/// 最终仍以 Android 真机为准。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_app/app/app.dart';
import 'package:lmwiki_app/bootstrap/app_bootstrap.dart';
import 'package:lmwiki_app/bootstrap/app_environment.dart';
import 'package:lmwiki_app/bootstrap/app_providers.dart';
import 'package:lmwiki_app/core/app_settings.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/features/article/article_page.dart';
import 'package:lmwiki_app/features/article/media/media_loader.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../support/fake_media_loader.dart';
import '../support/memory_settings_store.dart';
import '../support/test_env.dart';
import '../support/ui.dart';

final String _fontDir = '${Platform.environment['HOME']}/development/noto-cjk';
const String _songti = '/System/Library/Fonts/Supplemental/Songti.ttc';
final String _materialIcons =
    '${Platform.environment['HOME']}/development/flutter-sdk/bin/cache/'
    'artifacts/material_fonts/MaterialIcons-Regular.otf';

Future<void> _loadFont(String family, String path) async {
  final file = File(path);
  if (!file.existsSync()) return;
  final bytes = file.readAsBytesSync();
  final loader = FontLoader(family)
    ..addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
  await loader.load();
}

Future<void> _loadFonts() async {
  await _loadFont('PingFang SC', '$_fontDir/NotoSansCJK-Regular.ttc');
  await _loadFont('Songti SC', _songti);
  // 宋体缺字（如 en dash）时回退到可用的 CJK 字体，避免截图出现豆腐块。
  await _loadFont('Noto Serif SC', '$_fontDir/NotoSansCJK-Regular.ttc');
  // 测试环境没有 SF Mono，用 CJK 字体顶替，避免编号显示成方块。
  await _loadFont('SF Mono', '$_fontDir/NotoSansCJK-Regular.ttc');
  await _loadFont('MaterialIcons', _materialIcons);
}

class _FixtureTransport implements HttpTransport {
  _FixtureTransport(this.body);

  final String body;

  @override
  Future<HttpResponseData> send(
    HttpRequestSpec spec, {
    CancelToken? cancelToken,
  }) async {
    // 社区脉搏需要论坛首页；截图里使用真实夹具，不伪造板块与用户。
    final isForum = spec.url.path == '/forum/start';
    final html = isForum
        ? File('../../research/fixtures/community/forum_start.html')
              .readAsStringSync()
        : body;
    return HttpResponseData(
      statusCode: 200,
      headers: const <String, String>{
        'content-type': 'text/html; charset=utf-8',
      },
      bodyBytes: utf8.encode(html),
      finalUrl: spec.url,
    );
  }

  @override
  void close() {}
}

/// 上游返回 404，用于截取真实错误态；4xx 不触发调度器重试。
class _ErrorTransport implements HttpTransport {
  const _ErrorTransport();

  @override
  Future<HttpResponseData> send(
    HttpRequestSpec spec, {
    CancelToken? cancelToken,
  }) async {
    return HttpResponseData(
      statusCode: 404,
      headers: const <String, String>{},
      bodyBytes: const <int>[],
      finalUrl: spec.url,
    );
  }

  @override
  void close() {}
}

/// 正文图片用本地示例位图；头像走官方地址时失败，展示真实的首字母降级。
class _ScreenshotMediaLoader extends MediaLoader {
  _ScreenshotMediaLoader(this.bytes);

  final Uint8List bytes;

  @override
  Future<Uint8List> load(Uri url) {
    if (url.path == '/avatar.php') {
      return Future<Uint8List>.error(
        StateError('avatar skipped in screenshot'),
      );
    }
    return Future<Uint8List>.value(bytes);
  }

  @override
  void forget(Uri url) {}

  @override
  void close() {}
}

String _homeHtml() =>
    File('../../packages/lmwiki_core/test/fixtures/home_start.html')
        .readAsStringSync();

ArticleDocument _longDocument() {
  final blocks = <ContentBlock>[
    HeadingBlock(
      level: 2,
      inlines: <InlineContent>[const TextInline(text: '背景')],
    ),
    ParagraphBlock(
      inlines: <InlineContent>[
        const TextInline(
          text:
              '《星海拾遗》是一部 2013 年前后在多个视频站短暂出现过的动画短片。'
              '上传者账号在两周后注销，原视频随之消失，目前只留下几张低清截图与零散的讨论帖。',
        ),
        const FootnoteRefInline(index: 1),
      ],
    ),
    for (var i = 1; i <= 8; i++)
      ParagraphBlock(
        inlines: <InlineContent>[
          TextInline(
            text: switch (i % 4) {
              0 => '有网友回忆，短片全长约四分钟，片头是一段手绘风格的片名动画，配乐使用了当时流行的电子音色。',
              1 => '此后几年，陆续有人在论坛声称保存过副本，但都没有提供可以验证的文件或完整的播放记录。',
              2 => '2019 年的一次集体搜寻中，参与者比对了三个不同版本的转载，发现画面比例与字幕位置并不一致。',
              _ => '目前可以确认的线索只剩下上传时间、两个失效的播放地址，以及一张分辨率较低的缩略图。',
            },
          ),
        ],
      ),
    HeadingBlock(
      level: 2,
      inlines: <InlineContent>[const TextInline(text: '发现过程')],
    ),
    ParagraphBlock(
      inlines: <InlineContent>[const TextInline(text: '下表整理了公开报道中出现过的版本信息。')],
    ),
    TableBlock(
      rows: <List<List<InlineContent>>>[
        <List<InlineContent>>[
          <InlineContent>[const TextInline(text: '年份')],
          <InlineContent>[const TextInline(text: '来源')],
          <InlineContent>[const TextInline(text: '状态')],
        ],
        <List<InlineContent>>[
          <InlineContent>[const TextInline(text: '2017')],
          <InlineContent>[const TextInline(text: '论坛讨论')],
          <InlineContent>[const TextInline(text: '部分发现')],
        ],
        <List<InlineContent>>[
          <InlineContent>[const TextInline(text: '2021')],
          <InlineContent>[const TextInline(text: '视频存档')],
          <InlineContent>[const TextInline(text: '已找到')],
        ],
      ],
      headerRows: 1,
    ),
    ImageBlock(
      src: 'https://lostmedia.wdfiles.com/local--files/ux/long.png',
      alt: '长截图',
      caption: <InlineContent>[const TextInline(text: '论坛原帖的长截图')],
      gate: const ImageGate(
        kind: 'long',
        title: '图片过长',
        message:
            '本图因过长而影响排版，默认将其折叠。 '
            '部分长图可能由于过大，导致展开后的缩略图非常模糊，若有此类情况，请点击图片以全屏观看。',
        revealLabel: '点击展开长图',
      ),
    ),
    const EmbedBlock(
      provider: 'bilibili',
      src: '//player.bilibili.com/player.html?bvid=BV1m3oZBJEu6',
      title: '现场录像（1998）',
      embedUrl: 'https://player.bilibili.com/player.html?bvid=BV1m3oZBJEu6&autoplay=0',
      canonicalUrl: 'https://www.bilibili.com/video/BV1m3oZBJEu6',
      videoId: 'BV1m3oZBJEu6',
      mediaType: 'video',
      aspectRatio: 16 / 9,
      availability: 'available',
    ),
    HeadingBlock(
      level: 2,
      inlines: <InlineContent>[const TextInline(text: '相关图片')],
    ),
    GalleryBlock(
      images: <GalleryImage>[
        for (var i = 1; i <= 6; i++)
          GalleryImage(
            src: 'https://lostmedia.wdfiles.com/local--files/ux/preview-$i.png',
            alt: '存档截图 $i',
          ),
      ],
    ),
    CollapsibleBlock(
      label: '展开完整时间线',
      blocks: <ContentBlock>[
        ParagraphBlock(
          inlines: <InlineContent>[
            const TextInline(text: '2017 年首次出现相关讨论；2021 年出现可验证的存档。'),
          ],
        ),
      ],
    ),
    TabViewBlock(
      tabs: <TabItem>[
        TabItem(
          label: '版本一',
          blocks: <ContentBlock>[
            ParagraphBlock(
              inlines: <InlineContent>[const TextInline(text: '版本一的说明文字。')],
            ),
          ],
        ),
        TabItem(
          label: '版本二',
          blocks: <ContentBlock>[
            ParagraphBlock(
              inlines: <InlineContent>[const TextInline(text: '版本二的说明文字。')],
            ),
          ],
        ),
      ],
    ),
    FootnotesBlock(
      title: '脚注',
      items: <FootnoteItem>[
        FootnoteItem(
          index: 1,
          inlines: <InlineContent>[
            const TextInline(text: '公开讨论帖发布于 2017 年，原帖现已不可访问。'),
          ],
        ),
        FootnoteItem(
          index: 2,
          inlines: <InlineContent>[const TextInline(text: '另一条脚注。')],
        ),
      ],
    ),
  ];
  return ArticleDocument(
    slug: '/long',
    url: 'https://lostmedia.wikidot.com/long',
    title: '失传的动画短片',
    tags: const <String>['丢失', '动画', 'cn'],
    blocks: blocks,
    metadata: ArticleMetadata(
      createdAt: DateTime.utc(2026, 11, 20),
      createdBy: 'BillWGong',
      lastEditedAt: DateTime.utc(2026, 12, 8),
      lastEditedBy: 'BillWGong',
    ),
    fetchedAt: DateTime.utc(2026, 12, 12),
    contentHash: 'hash-long',
  );
}

/// 长标题 + 少内容 + 无图片：检查首屏排版与空态，不压缩真实标题。
ArticleDocument _longTitleDocument() {
  return ArticleDocument(
    slug: '/long-title',
    url: 'https://lostmedia.wikidot.com/long-title',
    title: '一段只在深夜电视里出现过的城市监控录像与它的三次重播记录（1996–2001）',
    tags: const <String>['丢失', '视频', 'cn'],
    blocks: <ContentBlock>[
      ParagraphBlock(
        inlines: <InlineContent>[
          const TextInline(
            text:
                '这是一条内容很少的词条：目前只有重播时间和两位观众的回忆，'
                '没有找到可验证的录像带，也没有任何视频站转载记录。',
          ),
        ],
      ),
      HeadingBlock(
        level: 2,
        inlines: <InlineContent>[const TextInline(text: '已知线索')],
      ),
      ParagraphBlock(
        inlines: <InlineContent>[
          const TextInline(text: '重播集中在 1996 年冬天，片头没有台标，只有一段持续数秒的雪花。'),
        ],
      ),
    ],
    metadata: ArticleMetadata(
      createdAt: DateTime.utc(2026, 12, 10),
      createdBy: 'BillWGong',
      lastEditedAt: DateTime.utc(2026, 12, 10),
      lastEditedBy: 'BillWGong',
    ),
    fetchedAt: DateTime.utc(2026, 12, 12),
    contentHash: 'hash-long-title',
  );
}

AppEnvironment _environment({bool offline = false}) => createTestEnvironment(
  enableHomeModules: true,
  offline: offline,
  transportFactory: offline ? null : () => _FixtureTransport(_homeHtml()),
  index: <ArticleIndexEntry>[
    sampleEntry(
      slug: '/long',
      title: '失传的动画短片',
      tags: <String>['丢失', '动画', 'cn'],
      status: MediaStatus.lost,
      type: MediaType.animation,
    ),
    sampleEntry(
      slug: '/kang',
      title: 'KANG虚拟机',
      tags: <String>['发现', '应用', 'cn'],
      status: MediaStatus.found,
      type: MediaType.app,
    ),
    sampleEntry(
      slug: '/duowei',
      title: '多维爱眼体操',
      tags: <String>['部分发现', '音频'],
      status: MediaStatus.partiallyFound,
      type: MediaType.audio,
    ),
    sampleEntry(
      slug: '/long-title',
      title: '一段只在深夜电视里出现过的城市监控录像与它的三次重播记录（1996–2001）',
      tags: <String>['丢失', '视频', 'cn'],
      status: MediaStatus.lost,
      type: MediaType.video,
    ),
    sampleEntry(
      slug: '/adult',
      title: '含内容警告的词条',
      tags: <String>['成人内容'],
      tier: ContentTier.restricted,
    ),
  ],
  documents: <ArticleDocument>[_longDocument(), _longTitleDocument()],
);

Future<void> _pump(
  WidgetTester tester,
  AppEnvironment environment, {
  AppSettings settings = AppSettings.defaults,
  MediaLoader? media,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(environment),
        settingsStoreProvider.overrideWithValue(MemorySettingsStore(settings)),
        mediaLoaderProvider.overrideWithValue(media ?? FakeMediaLoader()),
      ],
      child: const LmWikiApp(),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _pumpArticle(
  WidgetTester tester,
  String slug, {
  MediaLoader? media,
  bool dark = false,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/article/$slug',
    routes: <RouteBase>[
      GoRoute(
        path: '/article/:slug',
        builder: (BuildContext context, GoRouterState state) =>
            ArticlePage(slug: '/${state.pathParameters['slug']}'),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(_environment()),
        settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
        mediaLoaderProvider.overrideWithValue(media ?? FakeMediaLoader()),
      ],
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        routerConfig: router,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

/// 本地生成的示例位图：不使用站点媒体，仅用于检查布局与图片组件。
Future<Uint8List> _sampleImage(
  WidgetTester tester, {
  Size size = const Size(900, 600),
}) async {
  final bytes = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(size.width, size.height),
        <Color>[const Color(0xFFD9CBB4), const Color(0xFF8C7B63)],
      );
    canvas.drawRect(Offset.zero & size, paint);
    canvas.drawRect(
      Rect.fromLTWH(
        size.width * 0.07,
        size.height * 0.05,
        size.width * 0.33,
        size.height * 0.4,
      ),
      Paint()..color = const Color(0x33FFFFFF),
    );
    for (var i = 0; i < 4; i++) {
      canvas.drawRect(
        Rect.fromLTWH(
          size.width * 0.47,
          size.height * (0.08 + i * 0.12),
          size.width * 0.46,
          size.height * 0.06,
        ),
        Paint()..color = const Color(0x22FFFFFF),
      );
    }
    final image = await recorder.endRecording().toImage(
      size.width.round(),
      size.height.round(),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  });
  return bytes!;
}

/// 预解码示例位图，避免截图停在占位状态。
///
/// 正文图片会带 `cacheWidth` 走 `ResizeImage`，图库缩略图宽度不同，
/// 因此两种解码宽度都要提前放进图片缓存。
Future<void> _primeImages(WidgetTester tester, Uint8List bytes) async {
  final element = tester.element(find.byType(MaterialApp));
  final memory = MemoryImage(bytes);
  await tester.runAsync(() async {
    await precacheImage(memory, element);
    await precacheImage(ResizeImage(memory, width: 960), element);
  });
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// 真实图片解码是引擎侧异步工作，伪异步 `pump` 不会推进它；
/// 截图前用真实等待 + 逐帧渲染，确保图片已经画出。
Future<void> _settleImages(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await tester.pump(const Duration(milliseconds: 60));
  }
}

void main() {
  final enabled = Platform.environment['UX_SCREENSHOTS'] == '1';

  setUpAll(() async {
    if (enabled) await _loadFonts();
  });
  setUp(() async => AppBootstrap.shutdown());
  tearDown(() async => AppBootstrap.shutdown());

  testWidgets('首页（浅色）', (WidgetTester tester) async {
    await _pump(tester, _environment());
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/01_home_light.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('首页（深色）', (WidgetTester tester) async {
    await _pump(
      tester,
      _environment(),
      settings: const AppSettings(theme: ThemePreference.dark),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/02_home_dark.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('探索（本地浏览与筛选）', (WidgetTester tester) async {
    await _pump(
      tester,
      _environment(),
      settings: const AppSettings(
        subscribedTags: <String>['丢失', '音频'],
        recentSearches: <String>['录像', '动画'],
      ),
    );
    await tapNav(tester, '探索');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/03_explore_browse.png',
      ),
    );
    await tester.tap(find.text('丢失').first);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/04_explore_filter.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('探索（按媒体类型浏览）', (WidgetTester tester) async {
    await _pump(
      tester,
      _environment(),
      settings: const AppSettings(
        subscribedTags: <String>['丢失', '音频'],
        recentSearches: <String>['录像', '动画'],
      ),
    );
    await tapNav(tester, '探索');
    await tester.tap(find.byKey(const ValueKey<String>('browse-media-audio')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/24_explore_media.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('词条阅读', (WidgetTester tester) async {
    final bytes = await _sampleImage(tester);
    await _pumpArticle(tester, 'long', media: FakeMediaLoader(bytes: bytes));
    await _primeImages(tester, bytes);
    await _settleImages(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/05_article.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('词条阅读（深色）', (WidgetTester tester) async {
    final bytes = await _sampleImage(tester);
    await _pumpArticle(
      tester,
      'long',
      media: FakeMediaLoader(bytes: bytes),
      dark: true,
    );
    await _primeImages(tester, bytes);
    await _settleImages(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/19_article_dark.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('长标题、少内容、无图词条', (WidgetTester tester) async {
    await _pumpArticle(tester, 'long-title');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/21_article_long_title.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('目录', (WidgetTester tester) async {
    await _pumpArticle(tester, 'long');
    await tester.tap(find.text('目录'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/06_article_toc.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('脚注双向', (WidgetTester tester) async {
    await _pumpArticle(tester, 'long');
    await tester.tap(find.byKey(const ValueKey<String>('footnote-ref-1')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/07_article_footnote.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('社区动态（浅色）', (WidgetTester tester) async {
    await _pump(
      tester,
      _environment(),
      media: _ScreenshotMediaLoader(base64Decode(onePixelPng)),
    );
    await tapNav(tester, '社区');
    // 论坛首页请求受全局 1.2s 间隔约束，等它完成后再截图。
    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('最新发现'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/08_activity.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('社区动态（深色）', (WidgetTester tester) async {
    await _pump(
      tester,
      _environment(),
      settings: const AppSettings(theme: ThemePreference.dark),
      media: _ScreenshotMediaLoader(base64Decode(onePixelPng)),
    );
    await tapNav(tester, '社区');
    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('最新发现'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/20_activity_dark.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('收藏', (WidgetTester tester) async {
    final environment = _environment();
    final services = await AppBootstrap.ensureStarted(environment);
    services.repository.toggleBookmark('/long');
    await _pump(tester, environment);
    await tapNav(tester, '收藏');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/09_bookmarks.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('我的与设置', (WidgetTester tester) async {
    await _pump(tester, _environment());
    await tapNav(tester, '我的');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/10_me.png',
      ),
    );

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/11_settings.png',
      ),
    );

    await tester.dragUntilVisible(
      find.text('存储与缓存'),
      find.byType(ListView).last,
      const Offset(0, -160),
    );
    await tester.pump();
    await tester.tap(find.text('存储与缓存'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/12_storage.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('诊断信息', (WidgetTester tester) async {
    await _pump(tester, _environment());
    await openSettings(tester);
    await tester.dragUntilVisible(
      find.text('诊断信息'),
      find.byType(ListView).last,
      const Offset(0, -160),
    );
    await tester.pump();
    await tester.tap(find.text('诊断信息'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/13_diagnostics.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('受限词条', (WidgetTester tester) async {
    await _pumpArticle(tester, 'adult');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/13_restricted.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('离线首页', (WidgetTester tester) async {
    await _pump(tester, _environment(offline: true));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/14_offline.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('长图折叠与展开', (WidgetTester tester) async {
    final bytes = await _sampleImage(tester, size: const Size(600, 2400));
    final media = FakeMediaLoader(bytes: bytes);
    await _pumpArticle(tester, 'long', media: media);
    await _primeImages(tester, bytes);
    await tester.ensureVisible(find.text('图片过长'));
    await tester.pumpAndSettle();
    await _primeImages(tester, bytes);
    await _settleImages(tester);
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/15_long_image_collapsed.png',
      ),
    );

    await tester.tap(find.text('点击展开长图'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await _settleImages(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/16_long_image_expanded.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('全屏图片查看器', (WidgetTester tester) async {
    final bytes = await _sampleImage(tester, size: const Size(600, 2400));
    await _pumpArticle(tester, 'long', media: FakeMediaLoader(bytes: bytes));
    await _primeImages(tester, bytes);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey<String>('gallery-tile-1')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('gallery-tile-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await _settleImages(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/17_image_viewer.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('视频海报', (WidgetTester tester) async {
    final bytes = await _sampleImage(tester);
    await _pumpArticle(tester, 'long', media: FakeMediaLoader(bytes: bytes));
    await _primeImages(tester, bytes);
    await tester.ensureVisible(find.text('现场录像（1998）'));
    await tester.pumpAndSettle();
    await _settleImages(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/18_video_poster.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('首页加载中', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appEnvironmentProvider.overrideWithValue(_environment()),
          settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
          mediaLoaderProvider.overrideWithValue(FakeMediaLoader()),
        ],
        child: const LmWikiApp(),
      ),
    );
    await tester.pump();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/22_home_loading.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('首页加载失败', (WidgetTester tester) async {
    final environment = createTestEnvironment(
      enableHomeModules: true,
      transportFactory: _ErrorTransport.new,
      index: <ArticleIndexEntry>[sampleEntry(slug: '/long', title: '失传的动画短片')],
    );
    await _pump(tester, environment);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('重试'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/phase5_2/current/23_home_error.png',
      ),
    );
  }, skip: !enabled);
}
