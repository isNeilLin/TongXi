import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  group('SupabaseBootstrap', () {
    test('initSupabase completes and exposes client', () async {
      await initSupabase(
        url: 'http://127.0.0.1:54321',
        anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.dummy.dummy',
      );
      expect(supabase, isA<SupabaseClient>());
    });

    test('initSupabase is idempotent', () async {
      await initSupabase(
        url: 'http://127.0.0.1:54321',
        anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.dummy.dummy',
      );
      await initSupabase(
        url: 'http://127.0.0.1:54321',
        anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.dummy.dummy',
      );
      expect(supabase, isA<SupabaseClient>());
    });
  });
}
