import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tong_xi/core/supabase_client.dart';
import 'package:tong_xi/features/comment/data/comment_repository.dart';
import 'package:tong_xi/features/rating/data/rating_repository.dart';

/// Dev OTP login helper (mirrors follow_flow_test / rsvp_flow_test).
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
    'Host 发场次 → 听众 attended → host 置 ended → 听众评分+评论 → host 聚合评分=5',
    (tester) async {
      final ratingRepo = RatingRepository(client: supabase);
      final commentRepo = CommentRepository(client: supabase);

      await supabase.auth.signOut();

      // --- Host (UserB) 登录 + 发一场次（start_at 已过）---
      await _loginAsDev('+8613800000002');
      await _ensureUserRow('Host');
      final hostId = supabase.auth.currentUser!.id;

      final sessionRow = await supabase
          .from('sessions')
          .insert({
            'host_id': hostId,
            'book_title': '评分测试之书',
            'topic': '评分 + 评论 e2e',
            'start_at': DateTime.now()
                .subtract(const Duration(hours: 2))
                .toIso8601String(),
            'duration_min': 60,
            'external_url': 'https://meet.example.com/rc-test',
            'category': '社科',
            'status': 'scheduled',
            'session_type': 'external',
          })
          .select()
          .single();
      final sessionId = sessionRow['id'] as String;

      // Host 把自己的场次置 ended（RLS 允许 host update 自己的 session）
      await supabase
          .from('sessions')
          .update({'status': 'ended'}).eq('id', sessionId);

      await supabase.auth.signOut();

      // --- Audience (UserA) 登录 + 记录 attendance ---
      await _loginAsDev('+8613812345678');
      await _ensureUserRow('Audience');
      final audienceId = supabase.auth.currentUser!.id;

      // 清理残留
      await supabase
          .from('ratings')
          .delete()
          .eq('session_id', sessionId)
          .eq('user_id', audienceId);

      await supabase.from('attendances').upsert(
        {'session_id': sessionId, 'user_id': audienceId},
        onConflict: 'session_id,user_id',
        ignoreDuplicates: true,
      );

      // --- 提交评分 ---
      final rating = await ratingRepo.submit(
        sessionId: sessionId,
        score: 5,
        comment: '赞',
      );
      expect(rating.score, 5);

      // myRating 应能取回刚才写入的记录
      final mine = await ratingRepo.myRating(sessionId);
      expect(mine, isNotNull);
      expect(mine!.comment, '赞');

      // --- 发一级评论 + 一条回复 ---
      final parent =
          await commentRepo.add(sessionId: sessionId, content: '这场很棒');
      final reply = await commentRepo.add(
        sessionId: sessionId,
        content: '+1',
        parentId: parent.id,
      );
      final list = await commentRepo.list(sessionId);
      final ids = list.map((c) => c.id).toSet();
      expect(ids.contains(parent.id), isTrue);
      expect(ids.contains(reply.id), isTrue);
      expect(list.firstWhere((c) => c.id == reply.id).parentId, parent.id);

      // --- host 聚合评分 ---
      final avg = await ratingRepo.hostAggregateRating(hostId);
      expect(avg, isNotNull);
      expect(avg, closeTo(5.0, 0.01));

      // 清理（ratings/sessions 无 audience 的 delete policy，留给下次 run 覆盖）
      await commentRepo.delete(reply.id);
      await commentRepo.delete(parent.id);
    },
  );
}
