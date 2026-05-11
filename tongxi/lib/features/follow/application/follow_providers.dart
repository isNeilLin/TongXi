import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/follow/data/follow_repository.dart';
import 'package:tong_xi/features/session/application/session_providers.dart';
import 'package:tong_xi/features/session/data/session_model.dart';

/// 当前用户是否关注了 hostId。未登录时恒为 false。Reactive：auth 状态变化时重建。
final isFollowingProvider =
    FutureProvider.family<bool, String>((ref, hostId) async {
  ref.watch(currentAuthUserProvider); // 登录状态变化时重算
  return ref.watch(followRepositoryProvider).isFollowing(hostId);
});

/// hostId 的粉丝数。
final followerCountProvider =
    FutureProvider.family<int, String>((ref, hostId) async {
  return ref.watch(followRepositoryProvider).followerCount(hostId);
});

/// userId 关注的人数（following）。
final followingCountProvider =
    FutureProvider.family<int, String>((ref, userId) async {
  return ref.watch(followRepositoryProvider).followingCount(userId);
});

/// hostId 的全部粉丝 user_id。
final followersOfProvider =
    FutureProvider.family<List<String>, String>((ref, hostId) async {
  return ref.watch(followRepositoryProvider).followersOf(hostId);
});

/// userId 关注的 host_id 列表。
final followingOfProvider =
    FutureProvider.family<List<String>, String>((ref, userId) async {
  return ref.watch(followRepositoryProvider).followingOf(userId);
});

/// 当前用户关注的所有 host_id。未登录返回空列表。
final hostsIFollowProvider = FutureProvider<List<String>>((ref) async {
  ref.watch(currentAuthUserProvider); // 登录状态变化时重算
  return ref.watch(followRepositoryProvider).hostsIFollow();
});

/// 我关注的 hosts 今天（本地日历日）内还未开始的 sessions，按 start_at 升序。
/// 未登录或无关注 host 或无 upcoming session → 返回空列表。
final followedHostsUpcomingSessionsProvider =
    FutureProvider<List<Session>>((ref) async {
  final hostIds = await ref.watch(hostsIFollowProvider.future);
  if (hostIds.isEmpty) return const [];

  final now = DateTime.now();
  final startOfTomorrow =
      DateTime(now.year, now.month, now.day).add(const Duration(days: 1));

  // 并行拉每个 host 的 sessions（MVP 关注数不多，避免做 server-side in 查询跟 Plan 3 repo 耦合）
  final lists = await Future.wait([
    for (final id in hostIds) ref.watch(sessionsByHostProvider(id).future),
  ]);

  final merged = <Session>[
    for (final list in lists)
      ...list.where((s) =>
          s.status == SessionStatus.scheduled &&
          s.startAt.isAfter(now) &&
          s.startAt.isBefore(startOfTomorrow)),
  ];
  merged.sort((a, b) => a.startAt.compareTo(b.startAt));
  return merged;
});
