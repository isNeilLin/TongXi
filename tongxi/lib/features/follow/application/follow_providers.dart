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

/// 当前用户关注的所有 host_id。未登录返回空列表。
final hostsIFollowProvider = FutureProvider<List<String>>((ref) async {
  ref.watch(currentAuthUserProvider); // 登录状态变化时重算
  return ref.watch(followRepositoryProvider).hostsIFollow();
});

/// 我关注的 hosts 未来 7 天内的 sessions，按 start_at 升序。
/// 未登录或无关注 host 或无 upcoming session → 返回空列表。
final followedHostsUpcomingSessionsProvider =
    FutureProvider<List<Session>>((ref) async {
  final hostIds = await ref.watch(hostsIFollowProvider.future);
  if (hostIds.isEmpty) return const [];

  final now = DateTime.now();
  final weekLater = now.add(const Duration(days: 7));

  // 并行拉每个 host 的 sessions（MVP 关注数不多，避免做 server-side in 查询跟 Plan 3 repo 耦合）
  final lists = await Future.wait([
    for (final id in hostIds) ref.watch(sessionsByHostProvider(id).future),
  ]);

  final merged = <Session>[
    for (final list in lists)
      ...list.where((s) =>
          s.status == SessionStatus.scheduled &&
          s.startAt.isAfter(now) &&
          s.startAt.isBefore(weekLater)),
  ];
  merged.sort((a, b) => a.startAt.compareTo(b.startAt));
  return merged;
});
