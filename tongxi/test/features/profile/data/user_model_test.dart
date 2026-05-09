import 'package:flutter_test/flutter_test.dart';
import 'package:tong_xi/features/profile/data/user_model.dart';

void main() {
  group('UserModel', () {
    test('fromMap parses all fields', () {
      final m = {
        'id': '00000000-0000-0000-0000-000000000001',
        'nickname': '读友1234',
        'avatar_url': 'https://x/y.png',
        'bio': 'hello',
        'created_at': '2026-05-08T12:00:00Z',
        'updated_at': '2026-05-08T12:00:00Z',
      };
      final u = UserModel.fromMap(m);
      expect(u.id, '00000000-0000-0000-0000-000000000001');
      expect(u.nickname, '读友1234');
      expect(u.avatarUrl, 'https://x/y.png');
      expect(u.bio, 'hello');
    });

    test('fromMap tolerates null avatar and bio', () {
      final u = UserModel.fromMap({
        'id': 'uuid',
        'nickname': '读友',
        'avatar_url': null,
        'bio': null,
        'created_at': '2026-05-08T12:00:00Z',
        'updated_at': '2026-05-08T12:00:00Z',
      });
      expect(u.avatarUrl, isNull);
      expect(u.bio, isNull);
    });

    test('toMap serializes back', () {
      final u = UserModel(
        id: 'uuid',
        nickname: 'N',
        avatarUrl: null,
        bio: null,
        createdAt: DateTime.parse('2026-05-08T12:00:00Z'),
        updatedAt: DateTime.parse('2026-05-08T12:00:00Z'),
      );
      final m = u.toMap();
      expect(m['id'], 'uuid');
      expect(m['nickname'], 'N');
      expect(m.containsKey('avatar_url'), true);
    });
  });
}
