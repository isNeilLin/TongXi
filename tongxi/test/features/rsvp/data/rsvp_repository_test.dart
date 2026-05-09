import 'package:flutter_test/flutter_test.dart';
import 'package:tong_xi/features/rsvp/data/rsvp_repository.dart';

void main() {
  group('RsvpRepository 接口契约', () {
    test('类方法签名存在（编译期校验）', () {
      const repo = RsvpRepository();
      expect(repo.reserve, isA<Function>());
      expect(repo.cancelReservation, isA<Function>());
      expect(repo.isReserved, isA<Function>());
      expect(repo.myUpcomingReserved, isA<Function>());
      expect(repo.recordAttendance, isA<Function>());
    });
  });
}
