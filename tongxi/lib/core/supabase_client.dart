import 'package:supabase_flutter/supabase_flutter.dart';

bool _initialized = false;

/// Initialize the Supabase singleton. Idempotent — safe to call multiple times.
Future<void> initSupabase({required String url, required String anonKey}) async {
  if (_initialized) return;
  await Supabase.initialize(url: url, anonKey: anonKey, debug: false);
  _initialized = true;
}

/// The Supabase client. Call [initSupabase] before accessing this.
SupabaseClient get supabase => Supabase.instance.client;
