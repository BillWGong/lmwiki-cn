/// 首页模块状态（P4-01）。
///
/// 首页只发一次请求；离线或请求失败时返回 null，不阻塞本地资料库区块。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../app/app_errors.dart';
import '../../bootstrap/app_providers.dart';

/// 最近一次成功的首页快照（应用内缓存，随 ProviderScope 生命周期）。
final homeCacheProvider = NotifierProvider<HomeCacheController, HomeSnapshot?>(
  HomeCacheController.new,
  name: 'homeCache',
);

class HomeCacheController extends Notifier<HomeSnapshot?> {
  @override
  HomeSnapshot? build() => null;

  void remember(HomeSnapshot snapshot) => state = snapshot;
}

final homeFeedProvider =
    AsyncNotifierProvider<HomeFeedController, HomeSnapshot?>(
      HomeFeedController.new,
      name: 'homeFeed',
      retry: (int retryCount, Object error) => null,
    );

class HomeFeedController extends AsyncNotifier<HomeSnapshot?> {
  @override
  Future<HomeSnapshot?> build() async {
    if (!ref.read(appEnvironmentProvider).enableHomeModules) return null;
    if (ref.read(networkStatusProvider)) return ref.read(homeCacheProvider);
    final repository = await ref.watch(repositoryProvider.future);
    return _load(repository);
  }

  /// 下拉刷新：重新取一次首页模块；失败时保留上次成功数据。
  Future<void> refresh() async {
    if (state.isLoading) return;
    final previous = state.value ?? ref.read(homeCacheProvider);
    state = await AsyncValue.guard(() async {
      final repository = await ref.read(repositoryProvider.future);
      final snapshot = await _load(repository);
      return snapshot ?? previous;
    });
  }

  Future<HomeSnapshot?> _load(LmWikiRepository repository) async {
    try {
      final snapshot = await repository.fetchHome();
      if (snapshot != null && !snapshot.isEmpty) {
        ref.read(homeCacheProvider.notifier).remember(snapshot);
      }
      final cached = ref.read(homeCacheProvider);
      return snapshot ?? cached;
    } catch (error) {
      if (isOfflineError(error)) {
        ref.read(networkStatusProvider.notifier).markOffline();
        return ref.read(homeCacheProvider);
      }
      rethrow;
    }
  }
}
