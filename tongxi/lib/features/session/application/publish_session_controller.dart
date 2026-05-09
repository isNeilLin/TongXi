import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/features/session/application/session_providers.dart';
import 'package:tong_xi/features/session/data/session_model.dart';
import 'package:tong_xi/features/session/data/session_repository.dart';

class PublishSessionController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<Session?> createSession({
    required String hostId,
    required String bookTitle,
    File? coverFile,
    String? bookCoverUrl,
    required String topic,
    String? description,
    required DateTime startAt,
    required int durationMin,
    required String externalUrl,
    required String category,
    SessionRecurrence recurrence = SessionRecurrence.none,
    DateTime? recurrenceEnd,
  }) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard<Session>(() async {
      final repo = ref.read(sessionRepositoryProvider);
      final created = await repo.create(
        hostId: hostId,
        bookTitle: bookTitle,
        // If a local file was picked we'll overwrite below; otherwise the
        // caller may have supplied a remote URL from book search.
        bookCoverUrl: coverFile == null ? bookCoverUrl : null,
        topic: topic,
        description: description,
        startAt: startAt,
        durationMin: durationMin,
        externalUrl: externalUrl,
        category: category,
        recurrence: recurrence,
        recurrenceEnd: recurrenceEnd,
      );
      if (coverFile != null) {
        final url = await repo.uploadCover(
          hostId: hostId,
          sessionId: created.id,
          file: coverFile,
        );
        return repo.update(created.id, {'book_cover_url': url});
      }
      return created;
    });
    state = result.hasError
        ? AsyncError(result.error!, result.stackTrace ?? StackTrace.current)
        : const AsyncData(null);
    if (result.hasError) return null;
    ref.invalidate(upcomingSessionsProvider);
    return result.value;
  }

  Future<Session?> updateSession({
    required String id,
    required String hostId,
    required String bookTitle,
    File? coverFile,
    String? bookCoverUrl,
    required String topic,
    String? description,
    required DateTime startAt,
    required int durationMin,
    required String externalUrl,
    required String category,
    SessionRecurrence recurrence = SessionRecurrence.none,
    DateTime? recurrenceEnd,
  }) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard<Session>(() async {
      final repo = ref.read(sessionRepositoryProvider);
      final patch = <String, dynamic>{
        'book_title': bookTitle,
        'topic': topic,
        'description': description,
        'start_at': startAt.toUtc().toIso8601String(),
        'duration_min': durationMin,
        'external_url': externalUrl,
        'category': category,
        'recurrence': recurrence.name,
        'recurrence_end': recurrence == SessionRecurrence.none
            ? null
            : recurrenceEnd?.toIso8601String().substring(0, 10),
      };
      if (coverFile != null) {
        final url = await repo.uploadCover(
          hostId: hostId,
          sessionId: id,
          file: coverFile,
        );
        patch['book_cover_url'] = url;
      } else if (bookCoverUrl != null) {
        patch['book_cover_url'] = bookCoverUrl;
      }
      return repo.update(id, patch);
    });
    state = result.hasError
        ? AsyncError(result.error!, result.stackTrace ?? StackTrace.current)
        : const AsyncData(null);
    if (result.hasError) return null;
    ref.invalidate(sessionByIdProvider(id));
    ref.invalidate(upcomingSessionsProvider);
    return result.value;
  }
}

final publishSessionControllerProvider =
    AsyncNotifierProvider<PublishSessionController, void>(
        PublishSessionController.new);
