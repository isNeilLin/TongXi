import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/features/session/data/session_model.dart';
import 'package:tong_xi/features/session/data/session_repository.dart';

final sessionByIdProvider =
    FutureProvider.family<Session?, String>((ref, id) async {
  return ref.watch(sessionRepositoryProvider).readById(id);
});

final upcomingSessionsProvider = FutureProvider<List<Session>>((ref) async {
  return ref.watch(sessionRepositoryProvider).listUpcoming();
});

final sessionsByCategoryProvider =
    FutureProvider.family<List<Session>, String>((ref, category) async {
  return ref.watch(sessionRepositoryProvider).listByCategory(category);
});

final sessionsByHostProvider =
    FutureProvider.family<List<Session>, String>((ref, hostId) async {
  return ref.watch(sessionRepositoryProvider).listByHost(hostId);
});

final sessionSearchProvider =
    FutureProvider.family<List<Session>, String>((ref, query) async {
  return ref.watch(sessionRepositoryProvider).searchByText(query);
});
