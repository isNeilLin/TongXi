import 'package:meta/meta.dart';

/// 评论。一条记录对应 public.comments 一行；join 读出作者昵称/头像。
@immutable
class Comment {
  const Comment({
    required this.id,
    required this.sessionId,
    required this.userId,
    required this.parentId,
    required this.content,
    required this.createdAt,
    required this.authorNickname,
    required this.authorAvatarUrl,
  });

  factory Comment.fromMap(Map<String, dynamic> map) {
    final u = map['users'];
    String nickname = '用户';
    String? avatar;
    if (u is Map) {
      nickname = (u['nickname'] as String?) ?? '用户';
      avatar = u['avatar_url'] as String?;
    }
    return Comment(
      id: map['id'] as String,
      sessionId: map['session_id'] as String,
      userId: map['user_id'] as String,
      parentId: map['parent_id'] as String?,
      content: map['content'] as String,
      createdAt: DateTime.parse(map['created_at'] as String),
      authorNickname: nickname,
      authorAvatarUrl: avatar,
    );
  }

  final String id;
  final String sessionId;
  final String userId;
  final String? parentId;
  final String content;
  final DateTime createdAt;
  final String authorNickname;
  final String? authorAvatarUrl;

  bool get isReply => parentId != null;

  Map<String, dynamic> toInsertMap() {
    return {
      'session_id': sessionId,
      'user_id': userId,
      'parent_id': parentId,
      'content': content,
    };
  }
}
