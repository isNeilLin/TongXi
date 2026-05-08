import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/app.dart';
import 'package:tong_xi/config/env.dart';
import 'package:tong_xi/core/supabase_client.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!Env.isConfigured) {
    throw StateError(
        'Missing SUPABASE_URL / SUPABASE_ANON_KEY. Run with --dart-define=... .');
  }

  await initSupabase(url: Env.supabaseUrl, anonKey: Env.supabaseAnonKey);

  runApp(const ProviderScope(child: TongXiApp()));
}
