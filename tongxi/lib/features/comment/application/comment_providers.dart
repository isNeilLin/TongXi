import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/core/supabase_client.dart';
import 'package:tong_xi/features/comment/data/comment_model.dart';
import 'package:tong_xi/features/comment/data/comment_repository.dart';

final commentRepositoryProvider = Provider<CommentRepository>((ref) {
  return CommentRepository(client: supabase);
});

/// 某场次的所有评论（含一级 + 二级），按 created_at asc。
final commentsBySessionProvider =
    FutureProvider.family<List<Comment>, String>((ref, sessionId) async {
  return ref.watch(commentRepositoryProvider).list(sessionId);
});
