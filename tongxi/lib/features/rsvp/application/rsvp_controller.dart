import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/features/rsvp/application/rsvp_providers.dart';
import 'package:tong_xi/features/rsvp/data/rsvp_repository.dart';

/// 控制预约/取消预约动作的状态机。
/// UI 层监听 state.isLoading / state.hasError 即可。
class RsvpController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  /// 预约；成功时返回 true（UI 层据此弹"加入日历？"）。
  Future<bool> reserve(String sessionId) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await ref.read(rsvpRepositoryProvider).reserve(sessionId);
    });
    state = result;
    if (!result.hasError) {
      ref.invalidate(isReservedProvider(sessionId));
      ref.invalidate(myUpcomingReservedProvider);
      return true;
    }
    return false;
  }

  /// 取消预约。
  Future<bool> cancel(String sessionId) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await ref.read(rsvpRepositoryProvider).cancelReservation(sessionId);
    });
    state = result;
    if (!result.hasError) {
      ref.invalidate(isReservedProvider(sessionId));
      ref.invalidate(myUpcomingReservedProvider);
      return true;
    }
    return false;
  }
}

final rsvpControllerProvider =
    AsyncNotifierProvider<RsvpController, void>(RsvpController.new);
