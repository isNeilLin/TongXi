import 'package:flutter_test/flutter_test.dart';
import 'package:tong_xi/features/replay/data/replay_model.dart';

void main() {
  group('ReplayType', () {
    test('fromDb maps every db value', () {
      expect(ReplayType.fromDb('video'), ReplayType.video);
      expect(ReplayType.fromDb('audio'), ReplayType.audio);
      expect(ReplayType.fromDb('text'), ReplayType.text);
    });

    test('fromDb throws on unknown', () {
      expect(() => ReplayType.fromDb('xxx'), throwsArgumentError);
    });

    test('toDb round-trips', () {
      for (final t in ReplayType.values) {
        expect(ReplayType.fromDb(t.toDb()), t);
      }
    });
  });

  group('Replay', () {
    test('fromMap parses all fields', () {
      final r = Replay.fromMap({
        'id': 'r-1',
        'session_id': 's-1',
        'type': 'video',
        'url_or_content': 'https://cdn/replays/s-1/replay.mp4',
        'created_at': '2026-06-12T10:00:00Z',
      });
      expect(r.id, 'r-1');
      expect(r.sessionId, 's-1');
      expect(r.type, ReplayType.video);
      expect(r.urlOrContent, 'https://cdn/replays/s-1/replay.mp4');
    });

    test('fromMap handles text replay', () {
      final r = Replay.fromMap({
        'id': 'r-2',
        'session_id': 's-2',
        'type': 'text',
        'url_or_content': '# 今日总结\n讲了三章',
        'created_at': '2026-06-12T10:00:00Z',
      });
      expect(r.type, ReplayType.text);
      expect(r.urlOrContent, startsWith('# 今日总结'));
    });
  });
}
