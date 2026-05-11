import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/rsvp/data/rsvp_repository.dart';
import 'package:tong_xi/features/session/data/session_model.dart';

/// 某场次是否已被当前用户预约。auth 状态变化时重算。
final isReservedProvider =
    FutureProvider.family<bool, String>((ref, sessionId) async {
  ref.watch(currentAuthUserProvider);
  return ref.watch(rsvpRepositoryProvider).isReserved(sessionId);
});

/// 当前用户是否参加过（attended）某场次。auth 状态变化时重算。
final hasAttendedProvider =
    FutureProvider.family<bool, String>((ref, sessionId) async {
  ref.watch(currentAuthUserProvider);
  return ref.watch(rsvpRepositoryProvider).hasAttended(sessionId);
});

/// 我预约的未来场次列表（"我的" Tab 的"我订阅的场次" section 使用）。
final myUpcomingReservedProvider =
    FutureProvider<List<Session>>((ref) async {
  ref.watch(currentAuthUserProvider);
  return ref.watch(rsvpRepositoryProvider).myUpcomingReserved();
});
