import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tong_xi/features/session/data/session_model.dart';
import 'package:tong_xi/features/session/presentation/widgets/session_card.dart';

void main() {
  testWidgets('SessionCard shows book title, topic, and duration',
      (tester) async {
    final session = Session(
      id: 'id-1',
      hostId: 'host-1',
      bookTitle: '百年孤独',
      bookCoverUrl: null,
      topic: '魔幻现实主义入门',
      description: null,
      startAt: DateTime.now().add(const Duration(hours: 2)),
      durationMin: 60,
      externalUrl: 'https://example.com',
      category: '小说',
      status: SessionStatus.scheduled,
      type: SessionType.external,
      recurrence: SessionRecurrence.none,
      recurrenceEnd: null,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: SessionCard(session: session)),
        ),
      ),
    );

    expect(find.text('百年孤独'), findsOneWidget);
    expect(find.text('魔幻现实主义入门'), findsOneWidget);
    expect(find.textContaining('60 分钟'), findsOneWidget);
  });
}
