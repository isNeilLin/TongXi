import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/features/auth/data/auth_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Stream of auth state changes. Starts with current value.
final authStateChangesProvider = StreamProvider<AuthState>((ref) {
  final repo = ref.watch(authRepositoryProvider);
  return repo.authStateChanges();
});

/// The current Supabase auth user, null if signed out. Reactive.
final currentAuthUserProvider = Provider<User?>((ref) {
  final state = ref.watch(authStateChangesProvider).valueOrNull;
  return state?.session?.user ?? ref.watch(authRepositoryProvider).currentUser;
});

/// Convenience boolean: is someone signed in?
final isSignedInProvider = Provider<bool>((ref) {
  return ref.watch(currentAuthUserProvider) != null;
});
