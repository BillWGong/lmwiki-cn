/// P5.1-07 正式展示层截图（仅本地生成）。
///
/// 运行：
/// `UX_SCREENSHOTS=1 flutter test test/screenshots/phase5_1_cplus_test.dart --update-goldens`
///
/// 截图使用真实页面夹具与正式 Flutter 组件，不连接生产站点。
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
import 'package:lmwiki_app/navigation/app_router.dart';
import 'package:lmwiki_app/navigation/routes.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../support/fake_media_loader.dart';
import '../support/memory_settings_store.dart';
import '../support/test_env.dart';
import '../support/ui.dart';

const String _communityDir = '../../research/fixtures/community';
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
  await _loadFont('SF Mono', '$_fontDir/NotoSansCJK-Regular.ttc');
  await _loadFont('MaterialIcons', _materialIcons);
}

/// 截图时让官方头像走占位首字母，避免 1×1 测试图片被放大成空白圆。
class _ScreenshotMediaLoader extends FakeMediaLoader {
  @override
  Future<Uint8List> load(Uri url) {
    if (url.host == 'www.wikidot.com' && url.path == '/avatar.php') {
      return Future<Uint8List>.error(StateError('avatar placeholder'));
    }
    return super.load(url);
  }
}

class _CompositeTransport implements HttpTransport {
  @override
  Future<HttpResponseData> send(
    HttpRequestSpec spec, {
    CancelToken? cancelToken,
  }) async {
    final path = spec.url.path;
    final String? file;
    if (path == '/forum/start') {
      file = 'forum_start.html';
    } else if (path.startsWith('/forum/c-')) {
      file = 'forum_category.html';
    } else if (path.startsWith('/forum/t-')) {
      file = 'forum_thread.html';
    } else if (path == '/system:members' || path.startsWith('/user:info/')) {
      file = 'user_info.html';
    } else if (path == '/' || path.isEmpty) {
      file = '../../packages/lmwiki_core/test/fixtures/home_start.html';
    } else {
      file = null;
    }
    if (file == null) {
      return HttpResponseData(
        statusCode: 404,
        headers: const <String, String>{},
        bodyBytes: const <int>[],
        finalUrl: spec.url,
      );
    }
    final resolved = file.startsWith('../../')
        ? File(file).readAsStringSync()
        : File('$_communityDir/$file').readAsStringSync();
    return HttpResponseData(
      statusCode: 200,
      headers: const <String, String>{
        'content-type': 'text/html; charset=utf-8',
      },
      bodyBytes: utf8.encode(resolved),
      finalUrl: spec.url,
    );
  }

  @override
  void close() {}
}

ArticleDocument _article() {
  final blocks = <ContentBlock>[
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
    HeadingBlock(
      level: 2,
      inlines: <InlineContent>[const TextInline(text: '背景')],
    ),
    for (var i = 1; i <= 5; i++)
      ParagraphBlock(
        inlines: <InlineContent>[
          TextInline(
            text: switch (i % 3) {
              0 => '有网友回忆，短片全长约四分钟，片头是一段手绘风格的片名动画，配乐使用了当时流行的电子音色。',
              1 => '此后几年，陆续有人在论坛声称保存过副本，但都没有提供可以验证的文件或完整的播放记录。',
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
    FootnotesBlock(
      title: '脚注',
      items: <FootnoteItem>[
        FootnoteItem(
          index: 1,
          inlines: <InlineContent>[
            const TextInline(text: '公开讨论帖发布于 2017 年，原帖现已不可访问。'),
          ],
        ),
      ],
    ),
  ];
  return ArticleDocument(
    slug: '/long',
    url: 'https://lostmedia.wikidot.com/long',
    title: '失传的动画短片（2013 年前后短暂出现的动画；部分发现）',
    tags: const <String>['部分发现', '动画', 'cn'],
    blocks: blocks,
    metadata: ArticleMetadata(
      createdAt: DateTime.utc(2026, 11, 20),
      createdBy: 'BillWGong',
      lastEditedAt: DateTime.utc(2026, 12, 8),
      lastEditedBy: 'H_W',
    ),
    fetchedAt: DateTime.utc(2026, 12, 12),
    contentHash: 'hash-long',
    plainText: '失传的动画短片',
  );
}

AppEnvironment _environment() => createTestEnvironment(
  enableHomeModules: true,
  transportFactory: () => _CompositeTransport(),
  index: <ArticleIndexEntry>[
    sampleEntry(
      slug: '/long',
      title: '失传的动画短片（2013 年前后短暂出现的动画；部分发现）',
      tags: <String>['部分发现', '动画', 'cn'],
    ),
    sampleEntry(slug: '/kang', title: 'KANG虚拟机', tags: <String>['发现', '应用']),
  ],
  documents: <ArticleDocument>[_article()],
);

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  AppSettings settings = AppSettings.defaults,
  bool article = false,
}) async {
  tester.view.physicalSize = const Size(1236, 2745);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  if (article) {
    final router = GoRouter(
      initialLocation: '/article/long',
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
          settingsStoreProvider.overrideWithValue(
            MemorySettingsStore(settings),
          ),
          mediaLoaderProvider.overrideWithValue(_ScreenshotMediaLoader()),
        ],
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(serifBody: true),
          darkTheme: AppTheme.dark(serifBody: true),
          themeMode: settings.theme == ThemePreference.dark
              ? ThemeMode.dark
              : ThemeMode.light,
          routerConfig: router,
        ),
      ),
    );
  } else {
    final container = ProviderContainer(
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(_environment()),
        settingsStoreProvider.overrideWithValue(
          MemorySettingsStore(settings),
        ),
        mediaLoaderProvider.overrideWithValue(_ScreenshotMediaLoader()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const LmWikiApp()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    return container;
  }
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
  return ProviderContainer();
}

Future<void> _shot(String name) async {
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('../../../../docs/screenshots/phase5_1_ui/$name.png'),
  );
}

void main() {
  final enabled = Platform.environment['UX_SCREENSHOTS'] == '1';
  setUpAll(() async {
    if (enabled) await _loadFonts();
  });
  setUp(() async => AppBootstrap.shutdown());
  tearDown(() async => AppBootstrap.shutdown());

  testWidgets('首页与探索', (WidgetTester tester) async {
    await _pump(tester);
    await _shot('01_home_light');
    await tapNav(tester, '社区');
    await _shot('02_community_light');
    await tapNav(tester, '探索');
    await _shot('03_explore_light');
  }, skip: !enabled);

  testWidgets('词条', (WidgetTester tester) async {
    await _pump(tester, article: true);
    await _shot('04_article_light');
  }, skip: !enabled);

  testWidgets('论坛与主题', (WidgetTester tester) async {
    final container = await _pump(tester);
    await tapNav(tester, '社区');
    await tester.tap(find.text('论坛'));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 2));
    }
    await _shot('05_forum_light');
    await tester.tap(find.text('代码及维基使用求助').first);
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 2));
    }
    await _shot('06_category_light');
    await tester.tap(find.text('Wikit搜索的问题').first);
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 2));
    }
    await _shot('07_thread_light');
    expect(container, isNotNull);
  }, skip: !enabled);

  testWidgets('用户主页', (WidgetTester tester) async {
    final container = await _pump(tester);
    container.read(routerProvider).push(
      AppRoutes.user(
        name: 'H_W',
        profileUrl: 'https://www.wikidot.com/user:info/h-w',
      ),
    );
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 2));
    }
    await _shot('08_profile_light');
  }, skip: !enabled);

  testWidgets('收藏、我的与设置', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1236, 2745);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final environment = _environment();
    final services = await AppBootstrap.ensureStarted(environment);
    services.repository.toggleBookmark('/long');
    final container = ProviderContainer(
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(environment),
        settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
        mediaLoaderProvider.overrideWithValue(_ScreenshotMediaLoader()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const LmWikiApp()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tapNav(tester, '收藏');
    await _shot('09_bookmarks_light');
    await tapNav(tester, '我的');
    await _shot('10_me_light');
    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    await _shot('11_settings_light');
  }, skip: !enabled);

  testWidgets('深色核心页面', (WidgetTester tester) async {
    await _pump(tester, settings: const AppSettings(theme: ThemePreference.dark));
    await _shot('12_home_dark');
    await tapNav(tester, '社区');
    await _shot('13_community_dark');
    await tapNav(tester, '收藏');
    await _shot('20_bookmarks_dark');
    await tapNav(tester, '我的');
    await _shot('14_me_dark');
    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    await _shot('19_settings_dark');
  }, skip: !enabled);

  testWidgets('深色词条', (WidgetTester tester) async {
    await _pump(
      tester,
      article: true,
      settings: const AppSettings(theme: ThemePreference.dark),
    );
    await _shot('15_article_dark');
  }, skip: !enabled);

  testWidgets('搜索结果与本地编辑器', (WidgetTester tester) async {
    final container = await _pump(tester);
    await tapNav(tester, '探索');
    await tester.enterText(find.byType(TextField).first, '失传');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 300));
    await _shot('21_search_light');
    container.read(routerProvider).push(
      AppRoutes.editorPage(slug: 'long', title: '失传的动画短片'),
    );
    await tester.pumpAndSettle();
    await _shot('22_editor_light');
  }, skip: !enabled);

  testWidgets('深色论坛、主题与用户', (WidgetTester tester) async {
    final container = await _pump(
      tester,
      settings: const AppSettings(theme: ThemePreference.dark),
    );
    await tapNav(tester, '社区');
    await tester.tap(find.text('论坛'));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 2));
    }
    await _shot('16_forum_dark');
    await tester.tap(find.text('代码及维基使用求助').first);
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 2));
    }
    await tester.tap(find.text('Wikit搜索的问题').first);
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 2));
    }
    await _shot('17_thread_dark');
    container.read(routerProvider).push(
      AppRoutes.user(
        name: 'H_W',
        profileUrl: 'https://www.wikidot.com/user:info/h-w',
      ),
    );
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 2));
    }
    await _shot('18_profile_dark');
  }, skip: !enabled);
}
