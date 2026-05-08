import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/app.dart';
import 'package:mighty_rabbit/config/env.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!Env.isConfigured) {
    throw StateError(
        'Missing SUPABASE_URL / SUPABASE_ANON_KEY. Run with --dart-define=... .');
  }

  await initSupabase(url: Env.supabaseUrl, anonKey: Env.supabaseAnonKey);

  runApp(const ProviderScope(child: MightyRabbitApp()));
}
