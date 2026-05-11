import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/core/supabase_client.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/messages/data/messages_repository.dart';

final messagesRepositoryProvider = Provider<MessagesRepository>((ref) {
  return MessagesRepository(client: supabase);
});

/// 当前用户的消息收件箱。未登录时直接返回空。
final inboxProvider = FutureProvider<List<InboxEntry>>((ref) async {
  final me = ref.watch(currentAuthUserProvider);
  if (me == null) return const [];
  return ref.watch(messagesRepositoryProvider).inbox(me.id);
});
