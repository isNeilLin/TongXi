import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/rsvp/application/rsvp_providers.dart';
import 'package:tong_xi/features/rsvp/presentation/widgets/rsvp_button.dart';

void main() {
  testWidgets('未预约时按钮显示"预约"', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isSignedInProvider.overrideWith((_) => true),
          isReservedProvider('s1').overrideWith((_) async => false),
        ],
        child: const MaterialApp(
          home: Scaffold(body: RsvpButton(sessionId: 's1')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('预约'), findsOneWidget);
  });

  testWidgets('已预约时按钮显示"已预约"', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isSignedInProvider.overrideWith((_) => true),
          isReservedProvider('s1').overrideWith((_) async => true),
        ],
        child: const MaterialApp(
          home: Scaffold(body: RsvpButton(sessionId: 's1')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('已预约'), findsOneWidget);
  });

  testWidgets('未登录时按钮显示"登录后预约"', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isSignedInProvider.overrideWith((_) => false),
        ],
        child: const MaterialApp(
          home: Scaffold(body: RsvpButton(sessionId: 's1')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('登录后预约'), findsOneWidget);
  });
}
