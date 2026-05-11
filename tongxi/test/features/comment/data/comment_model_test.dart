import 'package:flutter_test/flutter_test.dart';
import 'package:tong_xi/features/comment/data/comment_model.dart';

void main() {
  group('Comment', () {
    final row = <String, dynamic>{
      'id': 'c-1',
      'session_id': 's-1',
      'user_id': 'u-1',
      'parent_id': null,
      'content': 'hi',
      'created_at': '2026-06-15T10:00:00Z',
      'users': {'nickname': '读友', 'avatar_url': null},
    };

    test('fromMap parses nested user join', () {
      final c = Comment.fromMap(row);
      expect(c.id, 'c-1');
      expect(c.parentId, isNull);
      expect(c.authorNickname, '读友');
      expect(c.authorAvatarUrl, isNull);
    });

    test('fromMap tolerates missing user join (returns fallback nickname)', () {
      final r = Map<String, dynamic>.from(row)..remove('users');
      final c = Comment.fromMap(r);
      expect(c.authorNickname, '用户');
    });

    test('isReply reflects parent_id presence', () {
      final reply = Comment.fromMap({...row, 'parent_id': 'c-0'});
      expect(reply.isReply, isTrue);
      expect(Comment.fromMap(row).isReply, isFalse);
    });

    test('toInsertMap excludes id/createdAt/users', () {
      final c = Comment.fromMap(row);
      final payload = c.toInsertMap();
      expect(payload.containsKey('id'), isFalse);
      expect(payload.containsKey('created_at'), isFalse);
      expect(payload.containsKey('users'), isFalse);
      expect(payload['content'], 'hi');
    });
  });
}
