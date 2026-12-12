/// 词条读取状态与收藏。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../app/app_errors.dart';
import '../../bootstrap/app_providers.dart';
import '../../core/sync_status.dart';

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
        network.markOnline();
      } else if (view is MissingArticleView && view.degraded && !offline) {
        // 请求失败后仓库降级为「暂时无法取得」：此时应展示离线条，
        // 否则用户只能看到单条提示，不知道全局处于离线状态。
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

  Future<void> retry() async {
    ref.invalidateSelf();
    await future;
  }
}

class BookmarksController extends AsyncNotifier<List<BookmarkView>> {
  @override
  Future<List<BookmarkView>> build() async {
    final repository = await ref.watch(repositoryProvider.future);
    return _visible(repository.listBookmarks());
  }

  /// 受限词条即使已收藏也不展示。
  List<BookmarkView> _visible(List<BookmarkView> items) => items
      .where((BookmarkView item) => !(item.entry?.tier.isBlocked ?? false))
      .toList(growable: false);

  Future<bool> toggle(String slug) async {
    final repository = await ref.read(repositoryProvider.future);
    final bookmarked = repository.toggleBookmark(slug);
    ref.invalidateSelf();
    await ref.read(syncStatusProvider.notifier).refreshCounters();
    return bookmarked;
  }
}
