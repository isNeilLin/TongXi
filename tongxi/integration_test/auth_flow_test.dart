import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/app.dart';
import 'package:tong_xi/core/supabase_client.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // 本地 Supabase 的 [auth.sms.test_otp] 映射了 13812345678 → 123456。
  // 本测试仅断言路由闭环，不真正走 OTP。

  testWidgets('未登录冷启动 → 直接落在 /login 页', (tester) async {
    await initSupabase(
      url: const String.fromEnvironment('SUPABASE_URL'),
      anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
    );
    await supabase.auth.signOut();

    await tester.pumpWidget(const ProviderScope(child: TongXiApp()));
    await tester.pumpAndSettle();

    // LoginPage 标志性元素
    expect(find.text('获取验证码'), findsOneWidget);
    expect(find.text('+86'), findsOneWidget);
  });
}
