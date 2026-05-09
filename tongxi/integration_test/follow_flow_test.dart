import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tong_xi/app.dart';
import 'package:tong_xi/core/supabase_client.dart';

/// Logs in via OTP using the local dev send_sms hook (mirrors
/// session_publish_discover_test.dart).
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

/// Ensures a users row exists for the current auth user so onboarding doesn't
/// block the test. Uses upsert in case a prior run already created it.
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
    'UserA follows UserB -> UserB posts session -> UserA sees it on discover top',
    (tester) async {
      await supabase.auth.signOut();

      // --- UserB: login, ensure profile, publish one upcoming session ---
      await _loginAsDev('+8613800000002');
      await _ensureUserRow('UserB');
      final userBId = supabase.auth.currentUser!.id;

      final startAt =
          DateTime.now().add(const Duration(days: 2)).toIso8601String();
      await supabase.from('sessions').insert({
        'host_id': userBId,
        'book_title': '被观察者',
        'topic': '测试主题',
        'start_at': startAt,
        'duration_min': 60,
        'external_url': 'https://meet.example.com/abc',
        'category': '社科',
        'status': 'scheduled',
        'session_type': 'external',
      });

      await supabase.auth.signOut();

      // --- UserA: login, ensure profile, follow UserB via DB ---
      await _loginAsDev('+8613812345678');
      await _ensureUserRow('UserA');
      final userAId = supabase.auth.currentUser!.id;

      await supabase.from('follows').upsert(
        {'follower_id': userAId, 'host_id': userBId},
        onConflict: 'follower_id,host_id',
        ignoreDuplicates: true,
      );

      // --- Boot the app as UserA and land on discover ---
      await tester.pumpWidget(const ProviderScope(child: TongXiApp()));
      await tester.pumpAndSettle(const Duration(seconds: 3));

      // Pull to refresh to nudge the provider to resolve.
      final listFinder = find.byType(ListView).first;
      if (listFinder.evaluate().isNotEmpty) {
        await tester.drag(listFinder, const Offset(0, 300));
        await tester.pumpAndSettle(const Duration(seconds: 3));
      }

      expect(find.text('关注的主讲人即将开场'), findsOneWidget);
      // The session may also appear in the main discover list, so at least
      // one occurrence is enough to confirm it rendered.
      expect(find.text('被观察者'), findsWidgets);
    },
  );
}
