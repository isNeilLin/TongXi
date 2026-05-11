import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/features/replay/data/replay_model.dart';
import 'package:tong_xi/features/replay/data/replay_repository.dart';

class ReplayUploadState {
  const ReplayUploadState({
    this.progress = 0.0,
    this.uploading = false,
    this.error,
    this.lastUploaded,
  });

  final double progress;
  final bool uploading;
  final Object? error;
  final Replay? lastUploaded;

  ReplayUploadState copyWith({
    double? progress,
    bool? uploading,
    Object? error,
    Replay? lastUploaded,
    bool clearError = false,
  }) =>
      ReplayUploadState(
        progress: progress ?? this.progress,
        uploading: uploading ?? this.uploading,
        error: clearError ? null : (error ?? this.error),
        lastUploaded: lastUploaded ?? this.lastUploaded,
      );
}

class ReplayUploadController extends AsyncNotifier<ReplayUploadState> {
  @override
  Future<ReplayUploadState> build() async => const ReplayUploadState();

  Future<Replay?> uploadText(String sessionId, String markdown) async {
    return _run(() =>
        ref.read(replayRepositoryProvider).upsertText(sessionId, markdown));
  }

  Future<Replay?> uploadVideoFromFile(String sessionId, File file) async {
    return _run(() =>
        ref.read(replayRepositoryProvider).uploadVideo(sessionId, file));
  }

  Future<Replay?> uploadAudioFromFile(String sessionId, File file) async {
    return _run(() =>
        ref.read(replayRepositoryProvider).uploadAudio(sessionId, file));
  }

  Future<Replay?> _run(Future<Replay> Function() op) async {
    state = AsyncData(const ReplayUploadState()
        .copyWith(uploading: true, progress: 0.1, clearError: true));
    try {
      final r = await op();
      ref.invalidate(replayBySessionProvider(r.sessionId));
      state = AsyncData(ReplayUploadState(
        uploading: false,
        progress: 1.0,
        lastUploaded: r,
      ));
      return r;
    } catch (e, st) {
      state = AsyncError(e, st);
      return null;
    }
  }
}

final replayUploadControllerProvider =
    AsyncNotifierProvider<ReplayUploadController, ReplayUploadState>(
        ReplayUploadController.new);
