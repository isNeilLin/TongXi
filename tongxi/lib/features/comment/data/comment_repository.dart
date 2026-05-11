import 'package:characters/characters.dart';
import 'package:tong_xi/features/comment/data/comment_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CommentRepository {
  CommentRepository({required SupabaseClient client}) : _client = client;

  final SupabaseClient _client;

  /// 列出某场次所有评论（含 parent_id），按 created_at asc；join users。
  Future<List<Comment>> list(String sessionId) async {
    final rows = await _client
        .from('comments')
        .select('*, users:user_id ( nickname, avatar_url )')
        .eq('session_id', sessionId)
        .order('created_at', ascending: true);
    return (rows as List)
        .cast<Map<String, dynamic>>()
        .map(Comment.fromMap)
        .toList();
  }

  /// 发送评论。parentId 为 null 即一级评论。
  Future<Comment> add({
    required String sessionId,
    required String content,
    String? parentId,
  }) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('content must be non-empty');
    }
    if (trimmed.characters.length > 1000) {
      throw ArgumentError('content must be <= 1000 chars');
    }
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('must be signed in to comment');
    }
    final row = await _client
        .from('comments')
        .insert({
          'session_id': sessionId,
          'user_id': user.id,
          'parent_id': parentId,
          'content': trimmed,
        })
        .select('*, users:user_id ( nickname, avatar_url )')
        .single();
    return Comment.fromMap(row);
  }

  /// 删除一条评论；RLS 已限定只能删自己的。
  Future<void> delete(String commentId) async {
    await _client.from('comments').delete().eq('id', commentId);
  }
}
