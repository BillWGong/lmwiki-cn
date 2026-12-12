/// 公开用户资料（只读、内存缓存、TTL 1 小时）。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../app/app_errors.dart';
import '../../bootstrap/app_providers.dart';

typedef UserProfileArgs = ({
  String name,
  String? profileUrl,
  String? avatarUrl,
});

final userProfileProvider = AsyncNotifierProvider.autoDispose
    .family<UserProfileController, UserProfile, UserProfileArgs>(
      UserProfileController.new,
      name: 'userProfile',
      retry: (int retryCount, Object error) => null,
    );

class UserProfileController extends AsyncNotifier<UserProfile> {
  UserProfileController(this.args);

  final UserProfileArgs args;

  UserReference get _reference => UserReference(
    name: args.name,
    profileUrl: args.profileUrl,
    avatarUrl: args.avatarUrl,
    avatarKind: args.avatarUrl == null
        ? UserAvatarKind.missing
        : UserAvatarKind.unknown,
    source: 'user_info',
  );

  @override
  Future<UserProfile> build() async {
    // 没有官方主页地址：不发起请求，也不猜测地址（UP-2）。
    if (args.profileUrl == null || args.profileUrl!.isEmpty) {
      return UserProfile(ref: _reference, fetchedAt: DateTime.now().toUtc());
    }
    final community = await ref.watch(communityProvider.future);
    final offline = ref.read(networkStatusProvider);
    try {
      final profile = await community.loadUserProfile(
        _reference,
        offline: offline,
      );
      if (ref.mounted &&
          !profile.ref.hasProfileLink &&
          _reference.hasProfileLink) {
        // 解析失败时保留入口地址，避免页面变成不可返回的空白。
        return profile.copyWith(ref: _reference);
      }
      return profile;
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
