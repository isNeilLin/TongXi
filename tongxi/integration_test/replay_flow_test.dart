import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tong_xi/core/supabase_client.dart';
import 'package:tong_xi/features/replay/data/replay_model.dart';
import 'package:tong_xi/features/replay/data/replay_repository.dart';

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
    'host 上传文字回放 → fetchBySession 拿到；登出游客也能读',
    (tester) async {
      const replayRepo = ReplayRepository();

      await supabase.auth.signOut();

      // Host 登录 + 建一场 ended 场次
      await _loginAsDev('+8613800000002');
      await _ensureUserRow('Host');
      final hostId = supabase.auth.currentUser!.id;

      final sessionRow = await supabase
          .from('sessions')
          .insert({
            'host_id': hostId,
            'book_title': '回放测试之书',
            'topic': '回放 e2e',
            'start_at': DateTime.now()
                .subtract(const Duration(hours: 3))
                .toIso8601String(),
            'duration_min': 60,
            'external_url': 'https://meet.example.com/replay-test',
            'category': '社科',
            'status': 'scheduled',
            'session_type': 'external',
          })
          .select()
          .single();
      final sessionId = sessionRow['id'] as String;

      // host 自己把 status 置 ended（RLS sessions_update_host 允许）
      await supabase
          .from('sessions')
          .update({'status': 'ended'}).eq('id', sessionId);

      // --- upsertText ---
      final r1 = await replayRepo.upsertText(
        sessionId,
        '# 今日要点\n\n- 第一章 读完\n- 第二章 下次再讲',
      );
      expect(r1.type, ReplayType.text);
      expect(r1.urlOrContent, contains('今日要点'));

      // 再 upsert 一次：应覆盖（session_id UNIQUE + on_conflict）
      final r2 = await replayRepo.upsertText(sessionId, '# 换了个总结');
      expect(r2.id, r1.id);
      expect(r2.urlOrContent, contains('换了'));

      // 退出到游客态
      await supabase.auth.signOut();

      // 游客仍能 fetch（replays_read_all）
      final visible = await replayRepo.fetchBySession(sessionId);
      expect(visible, isNotNull);
      expect(visible!.urlOrContent, contains('换了'));
      expect(visible.type, ReplayType.text);

      // 不做 delete cleanup：Supabase OTP 有 4s 节流，二次登录会被拒；
      // 留下的 replay + session 行对后续 run 无影响（upsertText 幂等）
    },
  );
}
