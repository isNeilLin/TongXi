import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tong_xi/core/widgets/error_view.dart';

void main() {
  Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

  testWidgets('ErrorView shows the default title and error message',
      (tester) async {
    await tester.pumpWidget(wrap(const ErrorView(error: 'boom')));

    expect(find.text('加载失败'), findsOneWidget);
    expect(find.text('boom'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('ErrorView renders retry button and triggers callback',
      (tester) async {
    var tapped = 0;
    await tester.pumpWidget(wrap(ErrorView(
      error: Exception('network'),
      onRetry: () => tapped++,
    )));

    expect(find.text('重试'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(tapped, 1);
  });

  testWidgets('ErrorView accepts a custom title', (tester) async {
    await tester.pumpWidget(wrap(const ErrorView(
      error: 'oops',
      title: '场次加载失败',
    )));

    expect(find.text('场次加载失败'), findsOneWidget);
  });
}
