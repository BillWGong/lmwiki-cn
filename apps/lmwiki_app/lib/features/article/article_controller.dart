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
      if (view is FullArticleView) {
        ref.read(networkStatusProvider.notifier).markOnline();
      }
      return view;
    } catch (error) {
      if (isOfflineError(error)) {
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
