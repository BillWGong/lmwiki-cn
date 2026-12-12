/// Phase 4 策略：首页刷新节流、阅读位置、分享边界、缓存淘汰与分类映射。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/bootstrap/app_bootstrap.dart';
import 'package:lmwiki_app/bootstrap/app_environment.dart';
import 'package:lmwiki_app/bootstrap/app_providers.dart';
import 'package:lmwiki_app/core/sync_status.dart';
import 'package:lmwiki_app/features/activity/activity_page.dart';
import 'package:lmwiki_app/features/article/article_controller.dart';
import 'package:lmwiki_app/features/article/article_page.dart';
import 'package:lmwiki_app/features/explore/search_controller.dart';
import 'package:lmwiki_app/features/home/home_controller.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../support/memory_settings_store.dart';
import '../support/test_env.dart';

AppEnvironment _environment() => createTestEnvironment(
  index: <ArticleIndexEntry>[
    sampleEntry(slug: '/keep', title: '收藏词条'),
    sampleEntry(slug: '/other', title: '普通词条'),
  ],
  documents: <ArticleDocument>[
    sampleDocument(slug: '/keep', title: '收藏词条'),
    sampleDocument(slug: '/other', title: '普通词条'),
  ],
);

void main() {
  setUp(() async => AppBootstrap.shutdown());
  tearDown(() async => AppBootstrap.shutdown());

  test('首页刷新遵循 30 分钟节流与剩余预算下限', () {
    final now = DateTime.utc(2026, 12, 12, 10);
    expect(
      shouldRefreshHome(now: now, remainingBudget: 100),
      isTrue,
      reason: '没有缓存时应刷新',
    );
    expect(
      shouldRefreshHome(
        now: now,
        lastFetchedAt: now.subtract(const Duration(minutes: 10)),
        remainingBudget: 100,
      ),
      isFalse,
    );
    expect(
      shouldRefreshHome(
        now: now,
        lastFetchedAt: now.subtract(const Duration(minutes: 31)),
        remainingBudget: 100,
      ),
      isTrue,
    );
    expect(
      shouldRefreshHome(
        now: now,
        lastFetchedAt: now.subtract(const Duration(hours: 2)),
        remainingBudget: 19,
      ),
      isFalse,
      reason: '剩余预算低于 20 时不做展示型刷新',
    );
  });

  test('阅读位置最多保留 100 条，回到顶部会清除', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final positions = container.read(readingPositionsProvider.notifier);
    for (var i = 0; i < 105; i++) {
      positions.save('/entry-$i', 100 + i.toDouble());
    }
    expect(container.read(readingPositionsProvider), hasLength(100));
    expect(positions.offsetFor('/entry-0'), isNull);
    expect(positions.offsetFor('/entry-104'), 204);

    positions.save('/entry-104', 0);
    expect(positions.offsetFor('/entry-104'), isNull);
  });

  test('分享文本只包含标题与原文链接，不含正文', () {
    final view = FullArticleView(
      slug: '/secret',
      title: '一个词条',
      tags: const <String>['原创'],
      articleId: 1,
      blocks: <ContentBlock>[
        ParagraphBlock(
          inlines: <InlineContent>[const TextInline(text: '不应出现在分享里的正文')],
        ),
      ],
      cached: false,
      fetchedAt: DateTime.utc(2026, 12, 12),
      sourceUrl: 'https://lostmedia.wikidot.com/secret',
      metadata: ArticleMetadata.empty(),
    );
    final text = articleShareText(view);
    expect(text, contains('一个词条'));
    expect(text, contains('https://lostmedia.wikidot.com/secret'));
    expect(text, isNot(contains('不应出现在分享里的正文')));
  });

  test('动态分类映射与首页「更多」一致', () {
    expect(ActivityPage.tabForCategory('created'), 0);
    expect(ActivityPage.tabForCategory('edits'), 1);
    expect(ActivityPage.tabForCategory('found'), 2);
    expect(ActivityPage.tabForCategory('forum'), 3);
    expect(ActivityPage.tabForCategory(null), 0);
    expect(ActivityPage.tabForCategory('unknown'), 0);
  });

  test('订阅筛选只保留命中标签的条目，空订阅不过滤', () {
    final items = <HomeRecentCreated>[
      const HomeRecentCreated(
        slug: '/a',
        title: '游戏条目',
        url: 'https://lostmedia.wikidot.com/a',
        tags: <String>['丢失', '游戏'],
      ),
      const HomeRecentCreated(
        slug: '/b',
        title: '音频条目',
        url: 'https://lostmedia.wikidot.com/b',
        tags: <String>['发现', '音频'],
      ),
    ];
    expect(filterCreatedBySubscriptions(items, const <String>[]), items);
    expect(
      filterCreatedBySubscriptions(items, const <String>['游戏']).single.slug,
      '/a',
    );
    expect(
      filterCreatedBySubscriptions(items, const <String>['音频', '游戏']),
      hasLength(2),
    );
    expect(filterCreatedBySubscriptions(items, const <String>['电影']), isEmpty);
  });

  test('标签筛选累积与取消：同维度多选保留在状态里', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final subscription = container.listen(searchProvider, (_, _) {});
    addTearDown(subscription.close);
    final controller = container.read(searchProvider.notifier);

    controller.toggleTag('丢失');
    controller.toggleTag('音频');
    expect(container.read(searchProvider).value!.tags, <String>['丢失', '音频']);

    controller.toggleTag('丢失');
    expect(container.read(searchProvider).value!.tags, <String>['音频']);
  });

  test('离线打开缓存词条不会把离线状态误判为在线', () async {
    final environment = createTestEnvironment(
      index: <ArticleIndexEntry>[sampleEntry(slug: '/cached', title: '缓存词条')],
      documents: <ArticleDocument>[
        sampleDocument(slug: '/cached', title: '缓存词条'),
      ],
    );
    final container = ProviderContainer(
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(environment),
        settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
      ],
    );
    addTearDown(container.dispose);
    await container.read(repositoryProvider.future);
    container.read(networkStatusProvider.notifier).markOffline();

    final view = await container.read(articleProvider('/cached').future);

    expect(view, isA<FullArticleView>());
    expect((view as FullArticleView).cached, isTrue);
    expect(container.read(networkStatusProvider), isTrue);
  });

  test('淘汰缓存时收藏词正文豁免，计数同步刷新', () async {
    final environment = _environment();
    final container = ProviderContainer(
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(environment),
        settingsStoreProvider.overrideWithValue(MemorySettingsStore()),
      ],
    );
    addTearDown(container.dispose);
    final repository = await container.read(repositoryProvider.future);
    repository.toggleBookmark('/keep');
    await container.read(syncStatusProvider.future);
    expect(container.read(syncStatusProvider).value!.documents, 2);

    final removed = await container
        .read(syncStatusProvider.notifier)
        .evictCache(maxDocuments: 0);

    expect(removed, 1);
    expect(repository.listCached(), hasLength(1));
    expect(repository.listCached().single.slug, '/keep');
    expect(container.read(syncStatusProvider).value!.documents, 1);
  });
}
