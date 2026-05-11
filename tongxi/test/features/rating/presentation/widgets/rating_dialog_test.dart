import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tong_xi/features/rating/application/rating_providers.dart';
import 'package:tong_xi/features/rating/data/rating_repository.dart';
import 'package:tong_xi/features/rating/presentation/widgets/rating_dialog.dart';
import 'package:mocktail/mocktail.dart';

class _FakeRepo extends Mock implements RatingRepository {}

void main() {
  testWidgets('submit disabled until user picks a star', (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [ratingRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: _DialogHost(sessionId: 's-1')),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    final submit = find.widgetWithText(FilledButton, '提交');
    final btn = tester.widget<FilledButton>(submit);
    expect(btn.onPressed, isNull);
  });

  testWidgets('counter updates as user types comment', (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [ratingRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: _DialogHost(sessionId: 's-1')),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '很棒');
    await tester.pump();
    expect(find.text('2 / 50'), findsOneWidget);
  });
}

class _DialogHost extends StatelessWidget {
  const _DialogHost({required this.sessionId});
  final String sessionId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Builder(
        builder: (ctx) => Center(
          child: TextButton(
            onPressed: () => showRatingDialog(ctx, sessionId: sessionId),
            child: const Text('打开'),
          ),
        ),
      ),
    );
  }
}
