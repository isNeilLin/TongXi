import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tong_xi/core/widgets/empty_view.dart';

void main() {
  Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

  testWidgets('EmptyView shows only the title when no optional fields are set',
      (tester) async {
    await tester.pumpWidget(wrap(const EmptyView(title: '暂无数据')));

    expect(find.text('暂无数据'), findsOneWidget);
    expect(find.byIcon(Icons.inbox_outlined), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('EmptyView renders message and custom icon', (tester) async {
    await tester.pumpWidget(wrap(const EmptyView(
      title: '近一个月暂无场次',
      message: '关注感兴趣的主讲人',
      icon: Icons.event_busy,
    )));

    expect(find.text('近一个月暂无场次'), findsOneWidget);
    expect(find.text('关注感兴趣的主讲人'), findsOneWidget);
    expect(find.byIcon(Icons.event_busy), findsOneWidget);
  });

  testWidgets('EmptyView triggers onAction when button tapped',
      (tester) async {
    var tapped = 0;
    await tester.pumpWidget(wrap(EmptyView(
      title: '暂无订阅的场次',
      actionLabel: '去发现',
      onAction: () => tapped++,
    )));

    await tester.tap(find.text('去发现'));
    await tester.pump();
    expect(tapped, 1);
  });
}
