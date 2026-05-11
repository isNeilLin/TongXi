import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/core/supabase_client.dart';
import 'package:tong_xi/features/auth/data/auth_repository.dart';
import 'package:tong_xi/features/session/data/session_model.dart';

/// RSVP（预约）与 Attendance（入场记录）的唯一数据入口。
class RsvpRepository {
  const RsvpRepository();

  /// 预约场次（当前登录用户）。非幂等——unique(session_id,user_id) 冲突会抛；
  /// 上层 Controller 会先 isReserved 检查再调用。
  Future<void> reserve(String sessionId) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) {
      throw StateError('must sign in before rsvp');
    }
    await supabase.from('rsvps').insert({
      'session_id': sessionId,
      'user_id': uid,
    });
  }

  /// 取消预约。未登录或未预约时静默返回。
  Future<void> cancelReservation(String sessionId) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return;
    await supabase
        .from('rsvps')
        .delete()
        .eq('session_id', sessionId)
        .eq('user_id', uid);
  }

  /// 当前用户是否已预约此场次。未登录返回 false。
  Future<bool> isReserved(String sessionId) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return false;
    final row = await supabase
        .from('rsvps')
        .select('id')
        .eq('session_id', sessionId)
        .eq('user_id', uid)
        .maybeSingle();
    return row != null;
  }

  /// 我预约的未来场次（status=scheduled 且 start_at > now），按 start_at 升序。
  Future<List<Session>> myUpcomingReserved() async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return const [];
    final rows = await supabase
        .from('rsvps')
        .select('sessions!inner(*)')
        .eq('user_id', uid)
        .gte('sessions.start_at', DateTime.now().toUtc().toIso8601String())
        .order('start_at', referencedTable: 'sessions', ascending: true);
    return [
      for (final r in rows as List)
        Session.fromMap((r as Map<String, dynamic>)['sessions']
            as Map<String, dynamic>),
    ];
  }

  /// 当前用户是否有这场的 attendance 记录。未登录返回 false。
  Future<bool> hasAttended(String sessionId) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return false;
    final row = await supabase
        .from('attendances')
        .select('id')
        .eq('session_id', sessionId)
        .eq('user_id', uid)
        .maybeSingle();
    return row != null;
  }

  /// 记录入场。幂等：同一 user 多次点入场，冲突时忽略（attendances 只记录"是否来过"）。
  /// 用 ignoreDuplicates 避免触发 UPDATE 分支——attendances 表 RLS 未授权 UPDATE。
  Future<void> recordAttendance(String sessionId) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) {
      throw StateError('must sign in before attend');
    }
    await supabase.from('attendances').upsert(
      {'session_id': sessionId, 'user_id': uid},
      onConflict: 'session_id,user_id',
      ignoreDuplicates: true,
    );
  }
}

final rsvpRepositoryProvider = Provider<RsvpRepository>((ref) {
  // 通过 ref.watch(authRepositoryProvider) 确保 auth 层存在
  ref.watch(authRepositoryProvider);
  return const RsvpRepository();
});
