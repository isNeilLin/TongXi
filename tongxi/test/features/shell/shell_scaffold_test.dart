import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/features/shell/shell_scaffold.dart';

void main() {
  testWidgets('ShellScaffold shows 5 bottom nav items', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ShellScaffold(
          currentIndex: 0,
          onTap: (_) {},
          child: const SizedBox(),
        ),
      ),
    );

    expect(find.text('发现'), findsOneWidget);
    expect(find.text('搜索'), findsOneWidget);
    expect(find.text('发布'), findsOneWidget);
    expect(find.text('消息'), findsOneWidget);
    expect(find.text('我的'), findsOneWidget);
  });

  testWidgets('ShellScaffold invokes onTap with correct index', (tester) async {
    int? tapped;
    await tester.pumpWidget(
      MaterialApp(
        home: ShellScaffold(
          currentIndex: 0,
          onTap: (i) => tapped = i,
          child: const SizedBox(),
        ),
      ),
    );

    await tester.tap(find.text('我的'));
    await tester.pump();
    expect(tapped, 4);
  });
}
