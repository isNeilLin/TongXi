import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tong_xi/core/supabase_client.dart';
import 'package:tong_xi/features/rsvp/data/rsvp_repository.dart';

/// Logs in via OTP using the local dev send_sms hook (mirrors
/// follow_flow_test.dart).
Future<void> _loginAsDev(String phone) async {
  await supabase.auth.signInWithOtp(phone: phone);
  final normalized = phone.startsWith('+') ? phone.substring(1) : phone;
  String? code;
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final row = await supabase
        .from('dev_otp_log')
        .select('code')
        .eq('phone', normalized)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    if (row != null) {
      code = row['code'] as String?;
      if (code != null && code.length == 6) break;
    }
  }
  if (code == null) throw StateError('dev OTP not captured');
  await supabase.auth.verifyOTP(phone: phone, token: code, type: OtpType.sms);
}

Future<void> _ensureUserRow(String nickname) async {
  final u = supabase.auth.currentUser!;
  await supabase
      .from('users')
      .upsert({'id': u.id, 'nickname': nickname}, onConflict: 'id');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initSupabase(
      url: const String.fromEnvironment('SUPABASE_URL'),
      anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
    );
  });

  testWidgets(
    'UserA 预约 UserB 的场次 → myUpcomingReserved 含该场 → recordAttendance 成功写入',
    (tester) async {
      const repo = RsvpRepository();

      await supabase.auth.signOut();

      // --- UserB: login, ensure user row, publish one future session ---
      await _loginAsDev('+8613800000002');
      await _ensureUserRow('UserB');
      final userBId = supabase.auth.currentUser!.id;

      final startAt =
          DateTime.now().add(const Duration(days: 2)).toIso8601String();
      final inserted = await supabase
          .from('sessions')
          .insert({
            'host_id': userBId,
            'book_title': '预约测试之书',
            'topic': '预约流程验证',
            'start_at': startAt,
            'duration_min': 60,
            'external_url': 'https://meet.example.com/rsvp-test',
            'category': '社科',
            'status': 'scheduled',
            'session_type': 'external',
          })
          .select('id')
          .single();
      final sessionId = inserted['id'] as String;

      await supabase.auth.signOut();

      // --- UserA: login, ensure user row ---
      await _loginAsDev('+8613812345678');
      await _ensureUserRow('UserA');
      final userAId = supabase.auth.currentUser!.id;

      // 清理可能残留的 rsvp（attendances 无 RLS delete policy，靠 upsert 幂等）
      await supabase
          .from('rsvps')
          .delete()
          .eq('session_id', sessionId)
          .eq('user_id', userAId);

      // --- Reserve via repository ---
      expect(await repo.isReserved(sessionId), isFalse);
      await repo.reserve(sessionId);
      expect(await repo.isReserved(sessionId), isTrue);

      // --- myUpcomingReserved 应该包含刚预约的场次 ---
      final upcoming = await repo.myUpcomingReserved();
      expect(
        upcoming.any((s) => s.id == sessionId),
        isTrue,
        reason: 'myUpcomingReserved should include the newly reserved session',
      );

      // --- Cancel then reserve again to verify cancelReservation ---
      await repo.cancelReservation(sessionId);
      expect(await repo.isReserved(sessionId), isFalse);
      await repo.reserve(sessionId);

      // --- Record attendance ---
      await repo.recordAttendance(sessionId);
      final att = await supabase
          .from('attendances')
          .select()
          .eq('session_id', sessionId)
          .eq('user_id', userAId)
          .single();
      expect(att['user_id'], userAId);

      // recordAttendance 是 upsert，重复调用不应报错
      await repo.recordAttendance(sessionId);

      // 清理
      await supabase.from('sessions').delete().eq('id', sessionId);
    },
  );
}
