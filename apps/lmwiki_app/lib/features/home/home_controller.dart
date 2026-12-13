/// 首页模块状态（P4-01）。
///
/// 首页只发一次请求；成功后把快照写入本地，预算耗尽或离线时继续展示。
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

/// 当前首页内容的来源，用于区分「实时」「缓存」「预算耗尽」「离线」。
enum HomeFeedOrigin { none, live, cache, budget, offline, stale }

final homeFeedOriginProvider =
    NotifierProvider<HomeFeedOriginController, HomeFeedOrigin>(
      HomeFeedOriginController.new,
      name: 'homeFeedOrigin',
    );

class HomeFeedOriginController extends Notifier<HomeFeedOrigin> {
  @override
  HomeFeedOrigin build() => HomeFeedOrigin.none;

  void mark(HomeFeedOrigin origin) {
    if (state != origin) state = origin;
  }
}

/// 首页刷新节流（`PRODUCT_SPEC.md` 3.3）：30 分钟；剩余预算 <20 时跳过。
const Duration kHomeRefreshInterval = Duration(minutes: 30);
const int kHomeRefreshMinBudget = 20;

/// 是否应重新请求首页模块。
bool shouldRefreshHome({
  required DateTime now,
  DateTime? lastFetchedAt,
  required int remainingBudget,
}) {
  if (remainingBudget < kHomeRefreshMinBudget) return false;
  if (lastFetchedAt == null) return true;
  return now.difference(lastFetchedAt) >= kHomeRefreshInterval;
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
    final repository = await ref.watch(repositoryProvider.future);
    final cached = _restore(repository);

    if (ref.read(networkStatusProvider)) {
      _markOrigin(HomeFeedOrigin.offline);
      return cached;
    }

    final remaining = _remainingBudget(repository);
    if (cached != null &&
        !shouldRefreshHome(
          now: DateTime.now(),
          lastFetchedAt: cached.fetchedAt,
          remainingBudget: remaining,
        )) {
      // 缓存仍新鲜，或预算已不足以继续请求：不重复请求上游。
      _markOrigin(
        remaining < kHomeRefreshMinBudget
            ? HomeFeedOrigin.budget
            : HomeFeedOrigin.cache,
      );
      return cached;
    }

    if (remaining <= 0) {
      _markOrigin(HomeFeedOrigin.budget);
      return cached;
    }

    return _load(repository, fallback: cached);
  }

  /// 下拉刷新：手动意图绕过 30 分钟节流，但继续遵守请求预算。
  ///
  /// 返回是否真正发起了请求；预算不足时保留当前内容，由界面提示。
  Future<bool> refresh() async {
    if (state.isLoading) return false;
    final previous = state.value ?? ref.read(homeCacheProvider);
    final repository = await ref.read(repositoryProvider.future);
    final remaining = _remainingBudget(repository);
    if (remaining <= 0 ||
        (remaining < kHomeRefreshMinBudget && previous != null)) {
      _markOrigin(HomeFeedOrigin.budget);
      return false;
    }
    final snapshot = await _load(repository, fallback: previous);
    if (!ref.mounted) return true;
    state = AsyncData(snapshot);
    return true;
  }

  HomeSnapshot? _restore(LmWikiRepository repository) {
    final cached = repository.cachedHome();
    if (cached != null) {
      ref.read(homeCacheProvider.notifier).remember(cached);
    }
    return cached;
  }

  Future<HomeSnapshot?> _load(
    LmWikiRepository repository, {
    HomeSnapshot? fallback,
  }) async {
    try {
      final snapshot = await repository.fetchHome();
      if (snapshot != null && !snapshot.isEmpty) {
        repository.saveHome(snapshot);
        ref.read(homeCacheProvider.notifier).remember(snapshot);
        _markOrigin(HomeFeedOrigin.live);
        return snapshot;
      }
      _markOrigin(HomeFeedOrigin.cache);
      final cachedNow = fallback ?? ref.read(homeCacheProvider);
      return cachedNow;
    } catch (error) {
      if (isOfflineError(error)) {
        ref.read(networkStatusProvider.notifier).markOffline();
        _markOrigin(HomeFeedOrigin.offline);
        return fallback ?? _restore(repository);
      }
      if (isBudgetExhausted(error)) {
        _markOrigin(HomeFeedOrigin.budget);
        return fallback ?? _restore(repository);
      }
      if (fallback != null) {
        // 站点故障或超时不把整页清空：继续显示上次成功内容。
        _markOrigin(HomeFeedOrigin.stale);
        return fallback;
      }
      rethrow;
    }
  }

  void _markOrigin(HomeFeedOrigin origin) {
    ref.read(homeFeedOriginProvider.notifier).mark(origin);
  }

  int _remainingBudget(LmWikiRepository repository) {
    // 直接读仓库诊断快照，避免 syncStatusProvider 尚未就绪时误判为满预算。
    final stats = repository.stats();
    int asInt(Object? value) =>
        value is int ? value : (value is num ? value.toInt() : 0);
    final enabled = stats['budgetEnabled'] != false;
    if (!enabled) return 1 << 30;
    final used = asInt(stats['budgetUsed']);
    final limit = asInt(stats['budgetLimit']);
    if (limit <= 0) return 120;
    final remaining = limit - used;
    return remaining < 0 ? 0 : remaining;
  }
}
