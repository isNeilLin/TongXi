import 'package:flutter_test/flutter_test.dart';
import 'package:tong_xi/features/rating/data/rating_repository.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockSupabaseClient extends Mock implements SupabaseClient {}
class _MockAuth extends Mock implements GoTrueClient {}

void main() {
  late _MockSupabaseClient client;
  late _MockAuth auth;
  late RatingRepository repo;

  setUp(() {
    client = _MockSupabaseClient();
    auth = _MockAuth();
    when(() => client.auth).thenReturn(auth);
    repo = RatingRepository(client: client);
  });

  test('submit throws when user is not authenticated', () async {
    when(() => auth.currentUser).thenReturn(null);
    expect(
      () => repo.submit(sessionId: 's-1', score: 5, comment: null),
      throwsStateError,
    );
  });

  test('myRating returns null when user is not authenticated', () async {
    when(() => auth.currentUser).thenReturn(null);
    expect(await repo.myRating('s-1'), isNull);
  });
}
