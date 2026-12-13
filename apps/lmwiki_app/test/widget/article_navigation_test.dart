/// 目录跳转、脚注双向跳转与阅读位置恢复。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_app/bootstrap/app_bootstrap.dart';
import 'package:lmwiki_app/bootstrap/app_environment.dart';
import 'package:lmwiki_app/bootstrap/app_providers.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/features/article/article_controller.dart';
import 'package:lmwiki_app/features/article/article_page.dart';
import 'package:lmwiki_app/features/article/media/image_viewer.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../support/fake_media_loader.dart';
import '../support/memory_settings_store.dart';
import '../support/test_env.dart';

ArticleDocument _longDocument() {
  final blocks = <ContentBlock>[
    HeadingBlock(
      level: 2,
      inlines: <InlineContent>[const TextInline(text: '第一节')],
    ),
    for (var i = 1; i <= 30; i++)
      ParagraphBlock(
        inlines: <InlineContent>[TextInline(text: '第一节的正文段落 $i，用来制造足够的滚动高度。')],
      ),
    ParagraphBlock(
      inlines: <InlineContent>[
        const TextInline(text: '引用开始'),
        const FootnoteRefInline(index: 1),
        const TextInline(text: '中间'),
        const FootnoteRefInline(index: 1),
        const TextInline(text: '结束'),
      ],
    ),
    ImageBlock(
      src: 'https://lostmedia.wdfiles.com/local--files/doc/a.png',
      alt: '历史截图',
      caption: <InlineContent>[const TextInline(text: '截图说明')],
    ),
    HeadingBlock(
      level: 2,
      inlines: <InlineContent>[const TextInline(text: '第二节')],
    ),
    for (var i = 1; i <= 30; i++)
      ParagraphBlock(
        inlines: <InlineContent>[TextInline(text: '第二节的正文段落 $i。')],
      ),
    FootnotesBlock(
      title: '脚注',
      items: <FootnoteItem>[
        FootnoteItem(
          index: 1,
          inlines: <InlineContent>[const TextInline(text: '这是一条脚注说明')],
        ),
      ],
    ),
  ];
  return ArticleDocument(
    slug: '/doc',
    url: 'https://lostmedia.wikidot.com/doc',
    title: '脚注词条',
    tags: const <String>['原创'],
    blocks: blocks,
    metadata: ArticleMetadata(
      createdAt: DateTime.utc(2026, 11, 29),
      createdBy: 'BillWGong',
      lastEditedAt: DateTime.utc(2026, 12, 6),
      lastEditedBy: 'BillWGong',
    ),
    // 视为刚刚抓取，避免测试中触发在线验证。
    fetchedAt: DateTime.now().toUtc(),
    contentHash: 'hash-doc',
  );
}

AppEnvironment _environment() => createTestEnvironment(
  index: <ArticleIndexEntry>[
    sampleEntry(slug: '/doc', title: '脚注词条', tags: <String>['原创']),
  ],
  documents: <ArticleDocument>[_longDocument()],
);

Future<ProviderContainer> _container(AppEnvironment environment) async {
  final container = ProviderContainer(
    overrides: <Override>[
      appEnvironmentProvider.overrideWithValue(environment),
      settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
      mediaLoaderProvider.overrideWithValue(FakeMediaLoader()),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Future<GoRouter> _pumpArticle(
  WidgetTester tester,
  ProviderContainer container,
) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/article/doc',
    routes: <RouteBase>[
      GoRoute(
        path: '/article/:slug',
        builder: (BuildContext context, GoRouterState state) =>
            ArticlePage(slug: '/${state.pathParameters['slug']}'),
      ),
    ],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
  return router;
}

ScrollPosition _position(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable).first).position;

void main() {
  setUp(() async => AppBootstrap.shutdown());
  tearDown(() async {
    await AppBootstrap.shutdown();
  });

  testWidgets('目录可跳转到章节', (WidgetTester tester) async {
    final container = await _container(_environment());
    await _pumpArticle(tester, container);

    expect(_position(tester).pixels, 0);
    final beforeDy = tester.getTopLeft(find.text('第二节')).dy;
    expect(beforeDy, greaterThan(800), reason: '第二节初始在视口之外');
    await tester.tap(find.text('目录'));
    await tester.pumpAndSettle();
    expect(find.text('第二节'), findsNWidgets(2), reason: '正文与目录各一处');

    await tester.tap(find.text('第二节').last);
    await tester.pumpAndSettle();

    expect(_position(tester).pixels, greaterThan(0));
    expect(find.text('第二节'), findsOneWidget, reason: '章节标题已滚入视口');
    final dy = tester.getTopLeft(find.text('第二节')).dy;
    expect(dy, lessThan(300), reason: '跳转后章节标题应靠近顶部');
  });

  testWidgets('脚注：先弹层看内容，可再去文末并返回引用', (WidgetTester tester) async {
    final container = await _container(_environment());
    await _pumpArticle(tester, container);

    await tester.scrollUntilVisible(find.textContaining('引用开始'), 320);
    await tester.pumpAndSettle();
    final before = _position(tester).pixels;
    expect(before, greaterThan(0));

    final refs = find.byKey(const ValueKey<String>('footnote-ref-1'));
    expect(refs, findsNWidgets(2));
    await tester.tap(refs.first);
    await tester.pumpAndSettle();

    // 弹层里直接给出脚注正文，读者不需要先滚到文末。
    expect(find.text('脚注 1'), findsOneWidget);
    expect(find.text('这是一条脚注说明'), findsWidgets);
    expect(find.text('正文中引用 2 处'), findsWidgets);

    await tester.tap(find.text('在文末定位'));
    await tester.pumpAndSettle();

    expect(find.text('在文末定位'), findsNothing);
    expect(find.text('返回引用'), findsOneWidget);
    expect(_position(tester).pixels, greaterThan(before));

    await tester.tap(find.text('返回引用'));
    await tester.pumpAndSettle();

    expect(find.text('返回引用'), findsNothing);
    expect(_position(tester).pixels, closeTo(before, 2));
  });

  testWidgets('词条图片加载后可进入全屏查看器', (WidgetTester tester) async {
    final container = await _container(_environment());
    await _pumpArticle(tester, container);

    // 图片按可见区域懒加载：先滚动到图注，触发真正的加载。
    await tester.scrollUntilVisible(
      find.text('截图说明'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    final image = find.byType(Image);
    expect(image, findsOneWidget);
    await tester.ensureVisible(image);
    await tester.pumpAndSettle();

    await tester.tap(image);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(ImageViewerPage), findsOneWidget);

    await tester.tap(find.byTooltip('关闭'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(ImageViewerPage), findsNothing);
    expect(find.byType(Image), findsWidgets);
  });

  testWidgets('离开后重新进入恢复阅读位置', (WidgetTester tester) async {
    final container = await _container(_environment());
    await _pumpArticle(tester, container);

    await tester.drag(find.byType(ListView), const Offset(0, -420));
    await tester.pumpAndSettle();
    final saved = container.read(readingPositionsProvider)['/doc'];
    expect(saved, isNotNull);
    expect(saved!, greaterThan(0));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await _pumpArticle(tester, container);

    expect(_position(tester).pixels, closeTo(saved, 2));
  });

  testWidgets('词条顶部展示创建者与最后编辑者署名，文末保留来源', (WidgetTester tester) async {
    final container = await _container(_environment());
    await _pumpArticle(tester, container);

    expect(find.textContaining('创建'), findsWidgets);
    expect(find.textContaining('最近编辑'), findsWidgets);
    expect(find.text('BillWGong'), findsWidgets);

    await tester.scrollUntilVisible(find.text('来源与授权'), 400);
    await tester.pumpAndSettle();
    expect(find.text('查看原文'), findsOneWidget);
  });
}
