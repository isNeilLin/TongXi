import 'package:flutter_test/flutter_test.dart';
import 'package:tong_xi/features/follow/data/follow_repository.dart';

void main() {
  group('FollowRepository signature contract', () {
    test('exposes expected async methods', () {
      // 纯签名校验，避免在单测里真连 Supabase；E2E 在 Task 10 的 integration test 里覆盖
      const repo = FollowRepository();
      expect(repo.follow, isA<Function>());
      expect(repo.unfollow, isA<Function>());
      expect(repo.isFollowing, isA<Function>());
      expect(repo.followerCount, isA<Function>());
      expect(repo.hostsIFollow, isA<Function>());
    });
  });
}
