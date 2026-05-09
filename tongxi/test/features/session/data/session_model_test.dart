import 'package:flutter_test/flutter_test.dart';
import 'package:tong_xi/features/session/data/session_model.dart';

void main() {
  group('Session', () {
    final sample = {
      'id': '00000000-0000-0000-0000-000000000010',
      'host_id': '00000000-0000-0000-0000-000000000001',
      'book_title': '百年孤独',
      'book_cover_url': 'https://x/c.jpg',
      'topic': '马尔克斯的魔幻',
      'description': null,
      'start_at': '2026-06-01T20:00:00Z',
      'duration_min': 60,
      'external_url': 'https://meeting.tencent.com/xyz',
      'category': '小说',
      'status': 'scheduled',
      'session_type': 'external',
      'recurrence': 'weekly',
      'recurrence_end': '2026-12-31',
      'price': '0',
      'currency': 'CNY',
      'created_at': '2026-05-20T12:00:00Z',
      'updated_at': '2026-05-20T12:00:00Z',
    };

    test('fromMap parses full row', () {
      final s = Session.fromMap(sample);
      expect(s.id, sample['id']);
      expect(s.bookTitle, '百年孤独');
      expect(s.status, SessionStatus.scheduled);
      expect(s.type, SessionType.external);
      expect(s.startAt.toUtc().hour, 20);
      expect(s.durationMin, 60);
      expect(s.recurrence, SessionRecurrence.weekly);
      expect(s.recurrenceEnd, DateTime.parse('2026-12-31'));
    });

    test('fromMap defaults recurrence to none if missing', () {
      final m = Map<String, dynamic>.from(sample)..remove('recurrence');
      expect(Session.fromMap(m).recurrence, SessionRecurrence.none);
    });

    test('fromMap handles null recurrence_end', () {
      final m = Map<String, dynamic>.from(sample)..['recurrence_end'] = null;
      expect(Session.fromMap(m).recurrenceEnd, isNull);
    });

    test('fromMap handles nullable fields', () {
      final s = Session.fromMap({...sample, 'book_cover_url': null, 'description': null});
      expect(s.bookCoverUrl, isNull);
      expect(s.description, isNull);
    });

    test('toMap round-trips', () {
      final s = Session.fromMap(sample);
      final m = s.toMap();
      expect(m['book_title'], '百年孤独');
      expect(m['status'], 'scheduled');
      expect(m['session_type'], 'external');
    });

    test('copyWith replaces fields', () {
      final s = Session.fromMap(sample).copyWith(status: SessionStatus.cancelled);
      expect(s.status, SessionStatus.cancelled);
      expect(s.bookTitle, '百年孤独');
    });

    test('nextOccurrence: non-recurring returns startAt if future, else null', () {
      final base = Session.fromMap({...sample, 'recurrence': 'none'});
      final future = base.copyWith(startAt: DateTime.now().add(const Duration(hours: 1)));
      expect(future.nextOccurrence(), isNotNull);
      final past = base.copyWith(startAt: DateTime.now().subtract(const Duration(hours: 1)));
      expect(past.nextOccurrence(), isNull);
    });

    test('nextOccurrence: weekly steps by 7 days', () {
      final ref = DateTime(2026, 6, 1, 20); // Monday
      final s = Session.fromMap({...sample, 'recurrence': 'weekly', 'start_at': '2026-05-18T20:00:00Z'});
      final next = s.nextOccurrence(from: ref);
      expect(next, isNotNull);
      expect(next!.day, 1);
      expect(next.month, 6);
    });

    test('nextOccurrence: respects recurrence_end', () {
      final ref = DateTime(2027, 1, 1);
      final s = Session.fromMap({
        ...sample,
        'recurrence': 'daily',
        'recurrence_end': '2026-06-30',
      });
      expect(s.nextOccurrence(from: ref), isNull);
    });

    test('status enum parses all values', () {
      for (final v in ['scheduled', 'live', 'ended', 'cancelled']) {
        expect(SessionStatus.values.byName(v).name, v);
      }
    });
  });
}
