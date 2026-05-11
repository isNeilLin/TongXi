import 'package:flutter_test/flutter_test.dart';
import 'package:tong_xi/features/comment/data/comment_repository.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockSupabaseClient extends Mock implements SupabaseClient {}
class _MockAuth extends Mock implements GoTrueClient {}

class _StubUser extends Fake implements User {
  _StubUser(this.id);
  @override
  final String id;
}

void main() {
  late _MockSupabaseClient client;
  late _MockAuth auth;
  late CommentRepository repo;

  setUp(() {
    client = _MockSupabaseClient();
    auth = _MockAuth();
    when(() => client.auth).thenReturn(auth);
    repo = CommentRepository(client: client);
  });

  test('add throws when user is not authenticated', () async {
    when(() => auth.currentUser).thenReturn(null);
    when(() => auth.currentUser).thenReturn(null);
    expect(
      () => repo.add(sessionId: 's-1', content: 'hi'),
      throwsStateError,
    );
  });

  test('add throws on empty content', () async {
    when(() => auth.currentUser).thenReturn(_StubUser('u-1'));
    expect(
      () => repo.add(sessionId: 's-1', content: '   '),
      throwsArgumentError,
    );
  });

  test('add throws when content exceeds 1000 chars', () async {
    when(() => auth.currentUser).thenReturn(_StubUser('u-1'));
    expect(
      () => repo.add(sessionId: 's-1', content: 'a' * 1001),
      throwsArgumentError,
    );
  });
}
