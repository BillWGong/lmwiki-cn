/// 论坛动态（P4-06）：只读 `/feed/forum/posts.xml`。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../app/app_errors.dart';
import '../../bootstrap/app_providers.dart';

final forumFeedProvider =
    AsyncNotifierProvider<ForumFeedController, ForumFeedSnapshot?>(
      ForumFeedController.new,
      name: 'forumFeed',
      retry: (int retryCount, Object error) => null,
    );

class ForumFeedController extends AsyncNotifier<ForumFeedSnapshot?> {
  @override
  Future<ForumFeedSnapshot?> build() async {
    if (!ref.read(appEnvironmentProvider).enableHomeModules) return null;
    if (ref.read(networkStatusProvider)) return null;
    final repository = await ref.watch(repositoryProvider.future);
    try {
      return await repository.fetchForumFeed();
    } catch (error) {
      if (isOfflineError(error)) {
        ref.read(networkStatusProvider.notifier).markOffline();
        return null;
      }
      rethrow;
    }
  }

  Future<void> refresh() async {
    if (state.isLoading) return;
    state = await AsyncValue.guard(() async {
      final repository = await ref.read(repositoryProvider.future);
      return repository.fetchForumFeed();
    });
  }
}
