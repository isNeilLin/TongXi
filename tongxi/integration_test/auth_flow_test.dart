import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/app.dart';
import 'package:tong_xi/core/supabase_client.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // 本地 Supabase 默认开启 "phone auth with test OTP"：
  // 任何 +8613XXXXXXXXX 号码使用 token 123456 均可通过（见 supabase/config.toml）。
  // 如未开启，本测试仅跑 UI 跳转，登录部分可跳过。

  testWidgets('未登录 → 我的 Tab 显示登录按钮；点击跳 /login', (tester) async {
    await initSupabase(
      url: const String.fromEnvironment('SUPABASE_URL'),
      anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
    );
    await supabase.auth.signOut();

    await tester.pumpWidget(const ProviderScope(child: TongXiApp()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();

    expect(find.text('登录 / 注册'), findsOneWidget);

    await tester.tap(find.text('登录 / 注册'));
    await tester.pumpAndSettle();

    expect(find.text('登录 同席 (TongXi)'), findsOneWidget);
    expect(find.text('获取验证码'), findsOneWidget);
  });
}
