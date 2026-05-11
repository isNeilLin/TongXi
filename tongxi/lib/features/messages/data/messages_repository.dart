import 'package:supabase_flutter/supabase_flutter.dart';

/// 消息 Tab 用的单条留言通知：别人在我的场次里的留言，或者别人回复我的留言。
class InboxEntry {
  const InboxEntry({
    required this.id,
    required this.sessionId,
    required this.bookTitle,
    required this.authorNickname,
    required this.authorAvatarUrl,
    required this.content,
    required this.createdAt,
    required this.isReplyToMe,
  });

  final String id;
  final String sessionId;
  final String bookTitle;
  final String authorNickname;
  final String? authorAvatarUrl;
  final String content;
  final DateTime createdAt;

  /// true：别人回复了我的评论；false：别人在我做 host 的场次里留言。
  final bool isReplyToMe;

  String get reasonText => isReplyToMe ? '回复了你' : '评论了你的场次';
}

/// 读 comments 表 + sessions/users join，组装"我的消息流"。
/// 所有 supabase.from('comments') 的读取在这里集中。
class MessagesRepository {
  MessagesRepository({required SupabaseClient client}) : _client = client;

  final SupabaseClient _client;

  /// 取当前用户 [userId] 的消息收件箱：
  /// - 别人在我做 host 的场次里新增的 comment（排除自评）
  /// - 别人回复我写过的 comment（排除自回复）
  /// 按 created_at desc 合并去重，最多返回 100 条。
  Future<List<InboxEntry>> inbox(String userId) async {
    // 我写过的 comment id 列表（用于"回复我"过滤）
    final mineRows = await _client
        .from('comments')
        .select('id')
        .eq('user_id', userId);
    final myCommentIds = [
      for (final r in mineRows as List)
        (r as Map<String, dynamic>)['id'] as String,
    ];

    // 1) 别人在我的场次里留的言
    final onMineRows = await _client
        .from('comments')
        .select(
          '*, users:user_id ( nickname, avatar_url ), '
          'sessions!inner ( book_title, host_id )',
        )
        .eq('sessions.host_id', userId)
        .neq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(100);

    // 2) 别人回复我的 comment
    List<dynamic> replyRows = const [];
    if (myCommentIds.isNotEmpty) {
      replyRows = await _client
          .from('comments')
          .select(
            '*, users:user_id ( nickname, avatar_url ), '
            'sessions:session_id ( book_title )',
          )
          .inFilter('parent_id', myCommentIds)
          .neq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(100);
    }

    // 合并：同一条 comment 若两种原因都命中，"回复我"优先（信息更具体）
    final byId = <String, InboxEntry>{};
    for (final r in (onMineRows as List).cast<Map<String, dynamic>>()) {
      final e = _parse(r, isReplyToMe: false);
      byId[e.id] = e;
    }
    for (final r in replyRows.cast<Map<String, dynamic>>()) {
      final e = _parse(r, isReplyToMe: true);
      byId[e.id] = e;
    }
    final entries = byId.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return entries;
  }

  InboxEntry _parse(Map<String, dynamic> r, {required bool isReplyToMe}) {
    final u = r['users'];
    final s = r['sessions'];
    String nickname = '用户';
    String? avatar;
    if (u is Map) {
      nickname = (u['nickname'] as String?) ?? '用户';
      avatar = u['avatar_url'] as String?;
    }
    String bookTitle = '';
    if (s is Map) {
      bookTitle = (s['book_title'] as String?) ?? '';
    }
    return InboxEntry(
      id: r['id'] as String,
      sessionId: r['session_id'] as String,
      bookTitle: bookTitle,
      authorNickname: nickname,
      authorAvatarUrl: avatar,
      content: r['content'] as String,
      createdAt: DateTime.parse(r['created_at'] as String),
      isReplyToMe: isReplyToMe,
    );
  }
}
