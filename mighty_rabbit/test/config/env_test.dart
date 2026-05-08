import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/config/env.dart';

void main() {
  group('Env', () {
    test('supabaseUrl is read from compile-time define', () {
      expect(Env.supabaseUrl, isA<String>());
      expect(Env.supabaseUrl.isNotEmpty, isTrue,
          reason: 'run tests with --dart-define=SUPABASE_URL=...');
    });

    test('supabaseAnonKey is read from compile-time define', () {
      expect(Env.supabaseAnonKey, isA<String>());
      expect(Env.supabaseAnonKey.isNotEmpty, isTrue,
          reason: 'run tests with --dart-define=SUPABASE_ANON_KEY=...');
    });
  });
}
