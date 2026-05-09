import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/features/session/data/session_model.dart';
import 'package:tong_xi/features/session/data/session_repository.dart';

final sessionByIdProvider =
    FutureProvider.family<Session?, String>((ref, id) async {
  return ref.watch(sessionRepositoryProvider).readById(id);
});

/// Expands recurring sessions into one virtual [Session] per occurrence
/// inside the discover window, so the list shows every scheduled instance of
/// a book — not just the series root. Virtual occurrences share the original
/// session's `id`, so tapping any of them opens the same detail page.
final upcomingSessionsProvider = FutureProvider<List<Session>>((ref) async {
  const window = Duration(days: 30);
  final now = DateTime.now();
  final windowEnd = now.add(window);
  final rows =
      await ref.watch(sessionRepositoryProvider).listUpcoming(window: window);
  final expanded = <Session>[];
  for (final s in rows) {
    if (s.recurrence == SessionRecurrence.none) {
      expanded.add(s);
      continue;
    }
    for (final occ in s.occurrencesBetween(now, windowEnd)) {
      expanded.add(s.copyWith(startAt: occ));
    }
  }
  expanded.sort((a, b) => a.startAt.compareTo(b.startAt));
  return expanded;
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
