import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tong_xi/core/supabase_client.dart';
import 'package:tong_xi/features/replay/data/replay_model.dart';

class ReplayRepository {
  const ReplayRepository();

  /// 取场次的回放；无则 null。
  Future<Replay?> fetchBySession(String sessionId) async {
    final row = await supabase
        .from('replays')
        .select()
        .eq('session_id', sessionId)
        .maybeSingle();
    if (row == null) return null;
    return Replay.fromMap(row);
  }

  /// 文字总结：直接 upsert（session_id UNIQUE）。
  Future<Replay> upsertText(String sessionId, String markdown) async {
    final row = await supabase
        .from('replays')
        .upsert({
          'session_id': sessionId,
          'type': ReplayType.text.toDb(),
          'url_or_content': markdown,
        }, onConflict: 'session_id')
        .select()
        .single();
    return Replay.fromMap(row);
  }

  Future<Replay> uploadVideo(String sessionId, File file) async {
    return _uploadMedia(
      sessionId: sessionId,
      file: file,
      type: ReplayType.video,
      ext: 'mp4',
      contentType: 'video/mp4',
    );
  }

  Future<Replay> uploadAudio(String sessionId, File file) async {
    final lower = file.path.toLowerCase();
    final (ext, mime) = switch (true) {
      _ when lower.endsWith('.m4a') => ('m4a', 'audio/mp4'),
      _ when lower.endsWith('.wav') => ('wav', 'audio/wav'),
      _ => ('mp3', 'audio/mpeg'),
    };
    return _uploadMedia(
      sessionId: sessionId,
      file: file,
      type: ReplayType.audio,
      ext: ext,
      contentType: mime,
    );
  }

  Future<Replay> _uploadMedia({
    required String sessionId,
    required File file,
    required ReplayType type,
    required String ext,
    required String contentType,
  }) async {
    final path = '$sessionId/replay.$ext';
    await supabase.storage.from('replays').upload(
          path,
          file,
          fileOptions: FileOptions(upsert: true, contentType: contentType),
        );
    final publicUrl = supabase.storage.from('replays').getPublicUrl(path);

    final row = await supabase
        .from('replays')
        .upsert({
          'session_id': sessionId,
          'type': type.toDb(),
          'url_or_content': publicUrl,
        }, onConflict: 'session_id')
        .select()
        .single();
    return Replay.fromMap(row);
  }

  /// 同时删 Storage 文件（若是媒体）和表行。
  Future<void> delete(String sessionId) async {
    final existing = await fetchBySession(sessionId);
    if (existing == null) return;

    if (existing.type != ReplayType.text) {
      final ext = existing.type == ReplayType.video
          ? 'mp4'
          : _audioExtFromUrl(existing.urlOrContent);
      try {
        await supabase.storage
            .from('replays')
            .remove(['$sessionId/replay.$ext']);
      } on StorageException {
        // ignore: 表行删除更关键
      }
    }

    await supabase.from('replays').delete().eq('session_id', sessionId);
  }

  String _audioExtFromUrl(String url) {
    final lower = url.toLowerCase();
    if (lower.endsWith('.m4a')) return 'm4a';
    if (lower.endsWith('.wav')) return 'wav';
    return 'mp3';
  }
}

final replayRepositoryProvider = Provider<ReplayRepository>((ref) {
  return const ReplayRepository();
});

final replayBySessionProvider =
    FutureProvider.family<Replay?, String>((ref, sessionId) async {
  return ref.watch(replayRepositoryProvider).fetchBySession(sessionId);
});
