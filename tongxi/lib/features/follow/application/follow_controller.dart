import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/follow/application/follow_providers.dart';
import 'package:tong_xi/features/follow/data/follow_repository.dart';

/// 负责 follow/unfollow 的 toggle；成功后 invalidate 相关 family。
class FollowController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  /// Toggle 关注状态。返回是否最终处于"已关注"。
  Future<bool> toggle(String hostId) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      final repo = ref.read(followRepositoryProvider);
      final already = await repo.isFollowing(hostId);
      if (already) {
        await repo.unfollow(hostId);
        return false;
      } else {
        await repo.follow(hostId);
        return true;
      }
    });
    if (result.hasError) {
      state = AsyncError(result.error!, result.stackTrace ?? StackTrace.current);
      return false;
    }
    // 成功：刷新该 host 的关注状态、粉丝数、粉丝列表，当前用户的关注列表/计数，以及发现页 section
    ref.invalidate(isFollowingProvider(hostId));
    ref.invalidate(followerCountProvider(hostId));
    ref.invalidate(followersOfProvider(hostId));
    ref.invalidate(hostsIFollowProvider);
    ref.invalidate(followedHostsUpcomingSessionsProvider);
    final meId = ref.read(currentAuthUserProvider)?.id;
    if (meId != null) {
      ref.invalidate(followingCountProvider(meId));
      ref.invalidate(followingOfProvider(meId));
    }
    state = const AsyncData(null);
    return result.value ?? false;
  }
}

final followControllerProvider =
    AsyncNotifierProvider<FollowController, void>(FollowController.new);
