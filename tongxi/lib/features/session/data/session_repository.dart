import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Session;
import 'package:tong_xi/core/supabase_client.dart';
import 'package:tong_xi/features/session/data/session_model.dart';

class SessionRepository {
  const SessionRepository();

  Future<Session> create({
    required String hostId,
    required String bookTitle,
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
    final row = await supabase
        .from('sessions')
        .insert({
          'host_id': hostId,
          'book_title': bookTitle,
          'book_cover_url': bookCoverUrl,
          'topic': topic,
          'description': description,
          'start_at': startAt.toUtc().toIso8601String(),
          'duration_min': durationMin,
          'external_url': externalUrl,
          'category': category,
          'status': 'scheduled',
          'session_type': 'external',
          'recurrence': recurrence.name,
          if (recurrence != SessionRecurrence.none && recurrenceEnd != null)
            'recurrence_end':
                recurrenceEnd.toIso8601String().substring(0, 10),
        })
        .select()
        .single();
    return Session.fromMap(row);
  }

  Future<Session> update(String id, Map<String, dynamic> patch) async {
    final row = await supabase
        .from('sessions')
        .update(patch)
        .eq('id', id)
        .select()
        .single();
    return Session.fromMap(row);
  }

  Future<void> cancel(String id) async {
    await supabase.from('sessions').update({'status': 'cancelled'}).eq('id', id);
  }

  Future<Session?> readById(String id) async {
    final rows =
        await supabase.from('sessions').select().eq('id', id).limit(1);
    if (rows.isEmpty) return null;
    return Session.fromMap(rows.first);
  }

  Future<List<Session>> listUpcoming({
    Duration window = const Duration(days: 30),
  }) async {
    final now = DateTime.now().toUtc();
    final rows = await supabase
        .from('sessions')
        .select()
        .eq('status', 'scheduled')
        .gte('start_at', now.toIso8601String())
        .lte('start_at', now.add(window).toIso8601String())
        .order('start_at', ascending: true);
    return rows.map<Session>((m) => Session.fromMap(m)).toList();
  }

  Future<List<Session>> listByCategory(String category) async {
    final now = DateTime.now().toUtc();
    final rows = await supabase
        .from('sessions')
        .select()
        .eq('category', category)
        .eq('status', 'scheduled')
        .gte('start_at', now.toIso8601String())
        .order('start_at', ascending: true);
    return rows.map<Session>((m) => Session.fromMap(m)).toList();
  }

  Future<List<Session>> listByHost(String hostId) async {
    final rows = await supabase
        .from('sessions')
        .select()
        .eq('host_id', hostId)
        .order('start_at', ascending: false);
    return rows.map<Session>((m) => Session.fromMap(m)).toList();
  }

  Future<List<Session>> searchByText(String query) async {
    if (query.trim().isEmpty) return [];
    // Postgres FTS：将 query 转成 tsquery 的 prefix + AND 形式
    final tsquery =
        query.trim().split(RegExp(r'\s+')).map((w) => '$w:*').join(' & ');
    final rows = await supabase
        .from('sessions')
        .select()
        .textSearch('search_tsv', tsquery, config: 'simple')
        .order('start_at', ascending: true)
        .limit(50);
    return rows.map<Session>((m) => Session.fromMap(m)).toList();
  }

  Future<String> uploadCover({
    required String hostId,
    required String sessionId,
    required File file,
  }) async {
    final path = '$hostId/$sessionId.jpg';
    await supabase.storage.from('covers').uploadBinary(
          path,
          await file.readAsBytes(),
          fileOptions:
              const FileOptions(upsert: true, contentType: 'image/jpeg'),
        );
    return supabase.storage.from('covers').getPublicUrl(path);
  }
}

final sessionRepositoryProvider = Provider<SessionRepository>((ref) {
  return const SessionRepository();
});
