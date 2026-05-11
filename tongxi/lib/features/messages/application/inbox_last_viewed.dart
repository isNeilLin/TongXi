import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/messages/application/messages_providers.dart';

String _storageKey(String userId) => 'inbox_last_viewed_$userId';

/// 用户"上次查看消息 Tab"的时间戳，按 uid 存在 SharedPreferences。
/// null = 从没看过；unread 就算全部条目为新。
class InboxLastViewedController extends AsyncNotifier<DateTime?> {
  @override
  Future<DateTime?> build() async {
    final me = ref.watch(currentAuthUserProvider);
    if (me == null) return null;
    final prefs = await SharedPreferences.getInstance();
    final iso = prefs.getString(_storageKey(me.id));
    return iso == null ? null : DateTime.tryParse(iso);
  }

  /// 把"已查看"时间戳置为 now()；调用后 [unreadInboxCountProvider] 会归零。
  Future<void> markNow() async {
    final me = ref.read(currentAuthUserProvider);
    if (me == null) return;
    final now = DateTime.now().toUtc();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey(me.id), now.toIso8601String());
    state = AsyncData(now);
  }
}

final inboxLastViewedProvider =
    AsyncNotifierProvider<InboxLastViewedController, DateTime?>(
  InboxLastViewedController.new,
);

/// 未读消息数：inbox 里 created_at 晚于"上次查看时间"的条数。
/// 未登录 / inbox 空 → 0；lastViewed 为 null → 全部视为未读。
final unreadInboxCountProvider = Provider<int>((ref) {
  final inbox = ref.watch(inboxProvider).valueOrNull ?? const [];
  if (inbox.isEmpty) return 0;
  final lastViewed = ref.watch(inboxLastViewedProvider).valueOrNull;
  if (lastViewed == null) return inbox.length;
  var count = 0;
  for (final e in inbox) {
    if (e.createdAt.isAfter(lastViewed)) count++;
  }
  return count;
});
