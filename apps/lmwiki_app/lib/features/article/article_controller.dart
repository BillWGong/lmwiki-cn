/// 词条读取状态与收藏。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../app/app_errors.dart';
import '../../bootstrap/app_providers.dart';
import '../../core/app_settings.dart';
import '../../core/sync_status.dart';

/// 词条阅读位置（应用内会话级，不落库）。
///
/// 只记录滚动偏移，用于「返回词条」与脚注返回；进程重启后从顶部开始，
/// 避免把上一台设备/上一次会话的位置误当成当前进度。
final readingPositionsProvider =
    NotifierProvider<ReadingPositionsController, Map<String, double>>(
      ReadingPositionsController.new,
      name: 'readingPositions',
    );

class ReadingPositionsController extends Notifier<Map<String, double>> {
  static const int _maxEntries = 100;

  @override
  Map<String, double> build() => const <String, double>{};

  double? offsetFor(String slug) => state[slug];

  void save(String slug, double offset) {
    if (!offset.isFinite || offset <= 0) {
      forget(slug);
      return;
    }
    final next = Map<String, double>.of(state)..[slug] = offset;
    while (next.length > _maxEntries) {
      next.remove(next.keys.first);
    }
    state = next;
  }

  void forget(String slug) {
    if (!state.containsKey(slug)) return;
    state = Map<String, double>.of(state)..remove(slug);
  }
}

final articleProvider = AsyncNotifierProvider.autoDispose
    .family<ArticleController, ArticleView, String>(
      ArticleController.new,
      name: 'article',
      retry: (int retryCount, Object error) => null,
    );

/// 收藏列表：受限词条不展示（Phase 3 第 9.4 节）。
final bookmarksProvider =
    AsyncNotifierProvider<BookmarksController, List<BookmarkView>>(
      BookmarksController.new,
      name: 'bookmarks',
      retry: (int retryCount, Object error) => null,
    );

class ArticleController extends AsyncNotifier<ArticleView> {
  ArticleController(this.slug);

  final String slug;

  /// 同一页面只允许一个验证请求；静默刷新与下拉刷新共享。
  bool _refreshing = false;

  @override
  Future<ArticleView> build() async {
    final repository = await ref.watch(repositoryProvider.future);
    // 已知离线时直接读缓存，避免无意义的请求与预算消耗。
    final offline = ref.read(networkStatusProvider);
    try {
      final view = await repository.openArticle(slug, offline: offline);
      // 用户可能在加载中退出页面，此时 provider 已销毁，不能再读其他 provider。
      if (!ref.mounted) return view;
      final network = ref.read(networkStatusProvider.notifier);
      if (view is FullArticleView) {
        if (!view.cached) {
          // 只有真正完成一次在线抓取才能认定网络恢复。
          network.markOnline();
          _evictOverflow(repository);
        } else if (view.errorCode == 'network_unavailable') {
          network.markOffline();
        }
      } else if (view is MissingArticleView &&
          view.degraded &&
          view.errorCode == 'network_unavailable') {
        // 只有明确的断网才展示离线条；超时、连接失败与站点故障各自提示。
        network.markOffline();
      }
      return view;
    } catch (error) {
      if (ref.mounted && isOfflineError(error)) {
        ref.read(networkStatusProvider.notifier).markOffline();
      }
      rethrow;
    }
  }

  /// 验证缓存是否过期并更新页面。
  ///
  /// [force] 用于下拉刷新与从官方编辑页返回；否则只在缓存新鲜度、
  /// sitemap 水位或首页最近编辑表明需要验证时才发请求。
  /// 失败时保留当前内容，不把已读页面清空。
  Future<void> refresh({bool force = false}) async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final repository = await ref.read(repositoryProvider.future);
      final fresh = await repository.revalidateArticle(slug, force: force);
      if (!ref.mounted) return;
      final current = state.value;
      if (fresh is FullArticleView) {
        if (!fresh.cached) {
          ref.read(networkStatusProvider.notifier).markOnline();
          _evictOverflow(repository);
        }
        if (_shouldReplace(current, fresh)) {
          state = AsyncData<ArticleView>(fresh);
        }
        return;
      }
      // 上游确认删除 / 不可访问：必须让旧正文从界面消失。
      if (fresh is MissingArticleView && current is FullArticleView) {
        state = AsyncData<ArticleView>(fresh);
      }
    } catch (_) {
      // 网络或站点故障不覆盖已展示内容；页面仍保留缓存与来源信息。
    } finally {
      _refreshing = false;
    }
  }

  static bool _shouldReplace(ArticleView? current, FullArticleView fresh) {
    if (current is! FullArticleView) return true;
    if (current.contentHash != fresh.contentHash) return true;
    if (current.title != fresh.title) return true;
    if (current.tags.join('\u0001') != fresh.tags.join('\u0001')) return true;
    if (current.stale != fresh.stale) return true;
    if (current.errorCode != fresh.errorCode) return true;
    if (current.discussionCount != fresh.discussionCount) return true;
    return false;
  }

  /// 正文落库后按设置上限淘汰最久未读的缓存；收藏词由数据层豁免。
  void _evictOverflow(LmWikiRepository repository) {
    final limit =
        ref.read(settingsProvider).value?.cacheLimit ??
        AppSettings.defaults.cacheLimit;
    final removed = repository.evictCache(maxDocuments: limit);
    if (removed > 0 && ref.mounted) {
      ref.read(syncStatusProvider.notifier).refreshCounters();
    }
  }

  Future<void> retry() async {
    ref.invalidateSelf();
    await future;
  }
}

class BookmarksController extends AsyncNotifier<List<BookmarkView>> {
  @override
  Future<List<BookmarkView>> build() async {
    final repository = await ref.watch(repositoryProvider.future);
    // 受限词条可以保留在收藏里：只展示标题与标签，不展示摘要（CP-1）。
    return repository.listBookmarks();
  }

  Future<bool> toggle(String slug) async {
    final repository = await ref.read(repositoryProvider.future);
    final bookmarked = repository.toggleBookmark(slug);
    ref.invalidateSelf();
    await ref.read(syncStatusProvider.notifier).refreshCounters();
    return bookmarked;
  }
}
