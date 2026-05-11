import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tong_xi/features/comment/data/comment_model.dart';
import 'package:tong_xi/features/comment/presentation/widgets/comment_list.dart';

Comment _c(String id, {String? parentId, String content = 'hi'}) => Comment(
      id: id,
      sessionId: 's-1',
      userId: 'u-$id',
      parentId: parentId,
      content: content,
      createdAt: DateTime.now(),
      authorNickname: 'nick-$id',
      authorAvatarUrl: null,
    );

void main() {
  testWidgets('renders top-level + reply grouped together', (tester) async {
    final list = [
      _c('1'),
      _c('2', parentId: '1', content: 'reply'),
      _c('3'),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CommentList(
            comments: list,
            currentUserId: 'u-x',
            onReply: (_) {},
            onDelete: (_) async {},
          ),
        ),
      ),
    );
    expect(find.text('nick-1'), findsOneWidget);
    expect(find.text('nick-2'), findsOneWidget);
    expect(find.text('nick-3'), findsOneWidget);
    expect(find.text('reply'), findsOneWidget);
  });

  testWidgets('empty state shown when no comments', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CommentList(
            comments: const [],
            currentUserId: null,
            onReply: (_) {},
            onDelete: (_) async {},
          ),
        ),
      ),
    );
    expect(find.textContaining('还没有评论'), findsOneWidget);
  });
}
