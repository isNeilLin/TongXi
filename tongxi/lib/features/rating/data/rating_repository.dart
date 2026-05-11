import 'package:tong_xi/features/rating/data/rating_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// 场次评分仓储。唯一能够接触 supabase.from('ratings') 与 rpc 的地方。
class RatingRepository {
  RatingRepository({required SupabaseClient client}) : _client = client;

  final SupabaseClient _client;

  String get _uidOrThrow {
    final u = _client.auth.currentUser;
    if (u == null) {
      throw StateError('must be signed in to submit rating');
    }
    return u.id;
  }

  /// 提交/更新评分。按 (session_id, user_id) 唯一键 upsert。
  Future<Rating> submit({
    required String sessionId,
    required int score,
    required String? comment,
  }) async {
    assert(score >= 1 && score <= 5, 'score out of range');
    final uid = _uidOrThrow;
    final row = await _client
        .from('ratings')
        .upsert(
          {
            'session_id': sessionId,
            'user_id': uid,
            'score': score,
            'comment': comment,
          },
          onConflict: 'session_id,user_id',
        )
        .select()
        .single();
    return Rating.fromMap(row);
  }

  /// 当前登录用户对某场次的评分；未登录或无评分返回 null。
  Future<Rating?> myRating(String sessionId) async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    final row = await _client
        .from('ratings')
        .select()
        .eq('session_id', sessionId)
        .eq('user_id', user.id)
        .maybeSingle();
    return row == null ? null : Rating.fromMap(row);
  }

  /// 某场次的所有评分（按时间正序）。
  Future<List<Rating>> ratingsForSession(String sessionId) async {
    final rows = await _client
        .from('ratings')
        .select()
        .eq('session_id', sessionId)
        .order('created_at', ascending: true);
    return (rows as List)
        .cast<Map<String, dynamic>>()
        .map(Rating.fromMap)
        .toList();
  }

  /// 主讲人近 10 场加权平均评分；无评分返回 null。
  Future<double?> hostAggregateRating(String hostId) async {
    final v = await _client.rpc<dynamic>(
      'get_host_rating',
      params: {'p_host': hostId},
    );
    if (v == null) return null;
    return (v as num).toDouble();
  }
}
