import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tong_xi/app.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/core/supabase_client.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('App boots, shows 发现 tab, bottom nav switches tabs', (tester) async {
    await initSupabase(
      url: const String.fromEnvironment('SUPABASE_URL'),
      anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
    );

    await tester.pumpWidget(const ProviderScope(child: TongXiApp()));
    await tester.pumpAndSettle();

    expect(find.text('发现'), findsWidgets);

    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    expect(find.textContaining('我的'), findsWidgets);
  });
}
