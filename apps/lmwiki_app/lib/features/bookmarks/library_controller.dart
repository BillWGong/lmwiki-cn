/// 收藏页的阅读历史与已缓存列表（P4-05）。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../bootstrap/app_providers.dart';

final historyProvider =
    AsyncNotifierProvider<HistoryController, List<HistoryView>>(
      HistoryController.new,
      name: 'history',
      retry: (int retryCount, Object error) => null,
    );

final cachedArticlesProvider =
    AsyncNotifierProvider<CachedArticlesController, List<ArticleIndexEntry>>(
      CachedArticlesController.new,
      name: 'cachedArticles',
      retry: (int retryCount, Object error) => null,
    );

class HistoryController extends AsyncNotifier<List<HistoryView>> {
  @override
  Future<List<HistoryView>> build() async {
    final repository = await ref.watch(repositoryProvider.future);
    return repository.listHistory(limit: 200);
  }

  Future<void> clear() async {
    final repository = await ref.read(repositoryProvider.future);
    repository.clearHistory();
    state = const AsyncData<List<HistoryView>>(<HistoryView>[]);
  }
}

class CachedArticlesController extends AsyncNotifier<List<ArticleIndexEntry>> {
  @override
  Future<List<ArticleIndexEntry>> build() async {
    final repository = await ref.watch(repositoryProvider.future);
    return repository.listCached(limit: 200);
  }

  Future<void> refresh() async {
    final repository = await ref.read(repositoryProvider.future);
    state = AsyncData<List<ArticleIndexEntry>>(
      repository.listCached(limit: 200),
    );
  }
}
