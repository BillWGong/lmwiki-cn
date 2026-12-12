/// UI/UX 审查截图（仅本地生成，默认跳过 CI）。
///
/// 运行：
/// `UX_SCREENSHOTS=1 flutter test test/screenshots/ux_screenshots_test.dart --update-goldens`
///
/// 需要 macOS 上的 Noto Sans CJK 与宋体字体；截图用于人工视觉审查，
/// 最终仍以 Android 真机为准。
library;

import 'dart:convert';
import 'dart:io';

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
import 'package:lmwiki_core/lmwiki_core.dart';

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
    return HttpResponseData(
      statusCode: 200,
      headers: const <String, String>{
        'content-type': 'text/html; charset=utf-8',
      },
      bodyBytes: utf8.encode(body),
      finalUrl: spec.url,
    );
  }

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
              '这是一段用于检查中文长文排版与阅读节奏的正文。段落之间保持一个字的间距，'
              '行距取 1.7，正文使用宋体，字号 17。',
        ),
        const FootnoteRefInline(index: 1),
      ],
    ),
    for (var i = 1; i <= 8; i++)
      ParagraphBlock(
        inlines: <InlineContent>[
          TextInline(
            text:
                '第 $i 段继续描述这个词条的发现过程、流传范围与常见误传。'
                '正文应当成为页面的视觉主体，而不是被卡片和说明包围。',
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
    HeadingBlock(
      level: 2,
      inlines: <InlineContent>[const TextInline(text: '相关图片')],
    ),
    GalleryBlock(
      images: <GalleryImage>[
        for (var i = 1; i <= 6; i++) GalleryImage(src: '', alt: '存档截图 $i'),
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

AppEnvironment _environment({bool offline = false}) => createTestEnvironment(
  enableHomeModules: true,
  offline: offline,
  transportFactory: offline ? null : () => _FixtureTransport(_homeHtml()),
  index: <ArticleIndexEntry>[
    sampleEntry(
      slug: '/long',
      title: '失传的动画短片',
      tags: <String>['丢失', '动画', 'cn'],
    ),
    sampleEntry(
      slug: '/kang',
      title: 'KANG虚拟机',
      tags: <String>['发现', '应用', 'cn'],
    ),
    sampleEntry(slug: '/duowei', title: '多维爱眼体操', tags: <String>['部分发现', '音频']),
    sampleEntry(
      slug: '/adult',
      title: '含内容警告的词条',
      tags: <String>['成人内容'],
      tier: ContentTier.restricted,
    ),
  ],
  documents: <ArticleDocument>[_longDocument()],
);

Future<void> _pump(
  WidgetTester tester,
  AppEnvironment environment, {
  AppSettings settings = AppSettings.defaults,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(environment),
        settingsStoreProvider.overrideWithValue(MemorySettingsStore(settings)),
      ],
      child: const LmWikiApp(),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _pumpArticle(WidgetTester tester, String slug) async {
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
      ],
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        routerConfig: router,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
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
      matchesGoldenFile('../../../../docs/screenshots/ux/01_home_light.png'),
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
      matchesGoldenFile('../../../../docs/screenshots/ux/02_home_dark.png'),
    );
  }, skip: !enabled);

  testWidgets('探索（空态与筛选）', (WidgetTester tester) async {
    await _pump(tester, _environment());
    await tapNav(tester, '探索');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../../../docs/screenshots/ux/03_explore_empty.png'),
    );
    await tester.tap(find.text('丢失').first);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../../../docs/screenshots/ux/04_explore_tag.png'),
    );
  }, skip: !enabled);

  testWidgets('词条阅读', (WidgetTester tester) async {
    await _pumpArticle(tester, 'long');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../../../docs/screenshots/ux/05_article.png'),
    );
  }, skip: !enabled);

  testWidgets('目录', (WidgetTester tester) async {
    await _pumpArticle(tester, 'long');
    await tester.tap(find.text('目录'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../../../docs/screenshots/ux/06_article_toc.png'),
    );
  }, skip: !enabled);

  testWidgets('脚注双向', (WidgetTester tester) async {
    await _pumpArticle(tester, 'long');
    await tester.tap(find.byKey(const ValueKey<String>('footnote-ref-1')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(
        '../../../../docs/screenshots/ux/07_article_footnote.png',
      ),
    );
  }, skip: !enabled);

  testWidgets('动态', (WidgetTester tester) async {
    await _pump(tester, _environment());
    await tapNav(tester, '动态');
    await tester.tap(find.text('最新发现'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../../../docs/screenshots/ux/08_activity.png'),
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
      matchesGoldenFile('../../../../docs/screenshots/ux/09_bookmarks.png'),
    );
  }, skip: !enabled);

  testWidgets('我的与设置', (WidgetTester tester) async {
    await _pump(tester, _environment());
    await tapNav(tester, '我的');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../../../docs/screenshots/ux/10_settings.png'),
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
      matchesGoldenFile('../../../../docs/screenshots/ux/11_storage.png'),
    );
  }, skip: !enabled);

  testWidgets('诊断信息', (WidgetTester tester) async {
    await _pump(tester, _environment());
    await tapNav(tester, '我的');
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
      matchesGoldenFile('../../../../docs/screenshots/ux/12_diagnostics.png'),
    );
  }, skip: !enabled);

  testWidgets('受限词条', (WidgetTester tester) async {
    await _pumpArticle(tester, 'adult');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../../../docs/screenshots/ux/13_restricted.png'),
    );
  }, skip: !enabled);

  testWidgets('离线首页', (WidgetTester tester) async {
    await _pump(tester, _environment(offline: true));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../../../docs/screenshots/ux/14_offline.png'),
    );
  }, skip: !enabled);
}
