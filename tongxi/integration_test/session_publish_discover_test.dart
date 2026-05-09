import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tong_xi/app.dart';
import 'package:tong_xi/core/supabase_client.dart';

/// Logs in via OTP using the local dev send_sms hook (see
/// supabase/migrations/20260520000001_dev_sms_hook.sql).
Future<void> _loginAsDev(String phone) async {
  await supabase.auth.signInWithOtp(phone: phone);
  // Poll dev_otp_log for the code the hook captured.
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
  await supabase.auth.verifyOTP(
    phone: phone,
    token: code,
    type: OtpType.sms,
  );
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('signed-in host lands on discover, publish tab reachable',
      (tester) async {
    await initSupabase(
      url: const String.fromEnvironment('SUPABASE_URL'),
      anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
    );
    await supabase.auth.signOut();
    await _loginAsDev('+8613900000001');

    await tester.pumpWidget(const ProviderScope(child: TongXiApp()));
    await tester.pumpAndSettle();

    // Signed-in users should land on /discover.
    expect(find.text('发现'), findsWidgets);

    // Navigate to the publish tab and verify the form skeleton renders.
    await tester.tap(find.text('发布').last);
    await tester.pumpAndSettle();

    expect(find.text('发布场次'), findsWidgets);
    expect(find.text('选择书封面（可选）'), findsOneWidget);
  });
}
