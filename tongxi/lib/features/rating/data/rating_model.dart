import 'package:meta/meta.dart';

/// 场次评分。对应 public.ratings 一行。
@immutable
class Rating {
  const Rating({
    required this.id,
    required this.sessionId,
    required this.userId,
    required this.score,
    required this.comment,
    required this.createdAt,
  });

  factory Rating.fromMap(Map<String, dynamic> map) {
    return Rating(
      id: map['id'] as String,
      sessionId: map['session_id'] as String,
      userId: map['user_id'] as String,
      score: (map['score'] as num).toInt(),
      comment: map['comment'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }

  final String id;
  final String sessionId;
  final String userId;
  final int score; // 1..5
  final String? comment; // <= 50 chars
  final DateTime createdAt;

  /// upsert 用的写入载荷；server 自行生成 id/created_at。
  Map<String, dynamic> toMap() {
    return {
      'session_id': sessionId,
      'user_id': userId,
      'score': score,
      'comment': comment,
    };
  }

  Rating copyWith({
    String? id,
    String? sessionId,
    String? userId,
    int? score,
    String? comment,
    bool clearComment = false,
    DateTime? createdAt,
  }) {
    return Rating(
      id: id ?? this.id,
      sessionId: sessionId ?? this.sessionId,
      userId: userId ?? this.userId,
      score: score ?? this.score,
      comment: clearComment ? null : (comment ?? this.comment),
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
