import 'package:flutter_test/flutter_test.dart';
import 'package:tong_xi/features/rating/data/rating_model.dart';

void main() {
  group('Rating', () {
    final mapFromDb = <String, dynamic>{
      'id': 'r-1',
      'session_id': 's-1',
      'user_id': 'u-1',
      'score': 5,
      'comment': '讲得好',
      'created_at': '2026-06-15T10:00:00Z',
    };

    test('fromMap maps all fields correctly', () {
      final r = Rating.fromMap(mapFromDb);
      expect(r.id, 'r-1');
      expect(r.sessionId, 's-1');
      expect(r.userId, 'u-1');
      expect(r.score, 5);
      expect(r.comment, '讲得好');
      expect(r.createdAt.toUtc().toIso8601String(), '2026-06-15T10:00:00.000Z');
    });

    test('fromMap tolerates null comment', () {
      final r = Rating.fromMap({...mapFromDb, 'comment': null});
      expect(r.comment, isNull);
    });

    test('toMap excludes id/createdAt for upsert payload', () {
      final r = Rating.fromMap(mapFromDb);
      final payload = r.toMap();
      expect(payload.containsKey('id'), isFalse);
      expect(payload.containsKey('created_at'), isFalse);
      expect(payload['session_id'], 's-1');
      expect(payload['score'], 5);
    });

    test('copyWith overrides only provided fields', () {
      final r = Rating.fromMap(mapFromDb);
      final updated = r.copyWith(score: 3, comment: null, clearComment: true);
      expect(updated.score, 3);
      expect(updated.comment, isNull);
      expect(updated.id, r.id);
    });
  });
}
