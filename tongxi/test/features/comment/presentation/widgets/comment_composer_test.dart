import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tong_xi/features/comment/presentation/widgets/comment_composer.dart';

void main() {
  testWidgets('shows sign-in hint when onSend is null', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: CommentComposer(onSend: null)),
        ),
      ),
    );
    expect(find.text('登录后参与讨论'), findsOneWidget);
  });

  testWidgets('shows reply banner when replyToNickname is provided',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: CommentComposer(
              replyToNickname: '小明',
              onSend: (_) async {},
              onCancelReply: () {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('回复 @小明'), findsOneWidget);
  });
}
