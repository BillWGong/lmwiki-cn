/// 原生论坛只读控制器（P5-01/P5-02）。
///
/// 全部按需请求：进入板块才加载主题列表，打开主题才加载帖子；
/// 不做预取，不把论坛内容写入数据库或搜索索引。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../app/app_errors.dart';
import '../../bootstrap/app_providers.dart';

final forumIndexProvider =
    AsyncNotifierProvider<ForumIndexController, ForumIndex>(
      ForumIndexController.new,
      name: 'forumIndex',
      retry: (int retryCount, Object error) => null,
    );

typedef ForumCategoryArgs = ({int id, int page});

final forumCategoryProvider = AsyncNotifierProvider.autoDispose
    .family<ForumCategoryController, ForumCategoryPage, ForumCategoryArgs>(
      ForumCategoryController.new,
      name: 'forumCategory',
      retry: (int retryCount, Object error) => null,
    );

final forumThreadProvider = AsyncNotifierProvider.autoDispose
    .family<ForumThreadController, ForumThread, int>(
      ForumThreadController.new,
      name: 'forumThread',
      retry: (int retryCount, Object error) => null,
    );

class ForumIndexController extends AsyncNotifier<ForumIndex> {
  @override
  Future<ForumIndex> build() async {
    final community = await ref.watch(communityProvider.future);
    return _guard(
      () => community.loadForumIndex(offline: ref.read(networkStatusProvider)),
    );
  }

  Future<void> refresh() async {
    if (state.isLoading) return;
    state = await AsyncValue.guard(() async {
      final community = await ref.read(communityProvider.future);
      return _guard(
        () => community.loadForumIndex(force: true),
        markOnlineOnSuccess: true,
      );
    });
  }

  Future<T> _guard<T>(
    Future<T> Function() action, {
    bool markOnlineOnSuccess = false,
  }) async {
    try {
      final result = await action();
      if (markOnlineOnSuccess && ref.mounted) {
        ref.read(networkStatusProvider.notifier).markOnline();
      }
      return result;
    } catch (error) {
      if (ref.mounted && isOfflineError(error)) {
        ref.read(networkStatusProvider.notifier).markOffline();
      }
      rethrow;
    }
  }
}

class ForumCategoryController extends AsyncNotifier<ForumCategoryPage> {
  ForumCategoryController(this.args);

  final ForumCategoryArgs args;

  @override
  Future<ForumCategoryPage> build() async {
    final community = await ref.watch(communityProvider.future);
    return _guard(
      () => community.loadCategory(
        args.id,
        page: args.page,
        offline: ref.read(networkStatusProvider),
      ),
    );
  }

  Future<void> refresh() async {
    if (state.isLoading) return;
    state = await AsyncValue.guard(() async {
      final community = await ref.read(communityProvider.future);
      return _guard(
        () => community.loadCategory(args.id, page: args.page, force: true),
        markOnlineOnSuccess: true,
      );
    });
  }

  Future<T> _guard<T>(
    Future<T> Function() action, {
    bool markOnlineOnSuccess = false,
  }) async {
    try {
      final result = await action();
      if (markOnlineOnSuccess && ref.mounted) {
        ref.read(networkStatusProvider.notifier).markOnline();
      }
      return result;
    } catch (error) {
      if (ref.mounted && isOfflineError(error)) {
        ref.read(networkStatusProvider.notifier).markOffline();
      }
      rethrow;
    }
  }
}

class ForumThreadController extends AsyncNotifier<ForumThread> {
  ForumThreadController(this.threadId);

  final int threadId;

  @override
  Future<ForumThread> build() async {
    final community = await ref.watch(communityProvider.future);
    return _guard(
      () => community.loadThread(
        threadId,
        offline: ref.read(networkStatusProvider),
      ),
    );
  }

  Future<void> refresh() async {
    if (state.isLoading) return;
    state = await AsyncValue.guard(() async {
      final community = await ref.read(communityProvider.future);
      return _guard(
        () => community.loadThread(threadId, force: true),
        markOnlineOnSuccess: true,
      );
    });
  }

  Future<T> _guard<T>(
    Future<T> Function() action, {
    bool markOnlineOnSuccess = false,
  }) async {
    try {
      final result = await action();
      if (markOnlineOnSuccess && ref.mounted) {
        ref.read(networkStatusProvider.notifier).markOnline();
      }
      return result;
    } catch (error) {
      if (ref.mounted && isOfflineError(error)) {
        ref.read(networkStatusProvider.notifier).markOffline();
      }
      rethrow;
    }
  }
}
