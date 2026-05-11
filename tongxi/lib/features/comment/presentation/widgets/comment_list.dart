import 'package:flutter/material.dart';
import 'package:tong_xi/features/comment/data/comment_model.dart';

/// 单层嵌套评论列表。输入是一段扁平按时间正序的评论（含 parent_id）。
class CommentList extends StatelessWidget {
  const CommentList({
    required this.comments,
    required this.currentUserId,
    required this.onReply,
    required this.onDelete,
    super.key,
  });

  final List<Comment> comments;
  final String? currentUserId;
  final ValueChanged<Comment> onReply;
  final Future<void> Function(Comment comment) onDelete;

  @override
  Widget build(BuildContext context) {
    if (comments.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: Text('还没有评论，来占个沙发吧')),
      );
    }

    final top = comments.where((c) => !c.isReply).toList();
    final repliesByParent = <String, List<Comment>>{};
    for (final c in comments) {
      if (c.parentId != null) {
        repliesByParent.putIfAbsent(c.parentId!, () => []).add(c);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final parent in top) ...[
          _CommentTile(
            comment: parent,
            indent: false,
            isMine: currentUserId == parent.userId,
            onReply: () => onReply(parent),
            onDelete: () => onDelete(parent),
          ),
          for (final reply in repliesByParent[parent.id] ?? const <Comment>[])
            _CommentTile(
              comment: reply,
              indent: true,
              isMine: currentUserId == reply.userId,
              onReply: () => onReply(parent),
              onDelete: () => onDelete(reply),
            ),
          const Divider(height: 1),
        ],
      ],
    );
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({
    required this.comment,
    required this.indent,
    required this.isMine,
    required this.onReply,
    required this.onDelete,
  });

  final Comment comment;
  final bool indent;
  final bool isMine;
  final VoidCallback onReply;
  final Future<void> Function() onDelete;

  Future<void> _confirmDelete(BuildContext context) async {
    if (!isMine) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        content: const Text('删除这条评论？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok == true) await onDelete();
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onReply,
      onLongPress: isMine ? () => _confirmDelete(context) : null,
      child: Padding(
        padding: EdgeInsets.fromLTRB(indent ? 56 : 16, 12, 16, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 16,
              backgroundImage: comment.authorAvatarUrl != null
                  ? NetworkImage(comment.authorAvatarUrl!)
                  : null,
              child: comment.authorAvatarUrl == null
                  ? Text(comment.authorNickname.characters.first)
                  : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(comment.authorNickname,
                          style:
                              const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(width: 8),
                      Text(
                        _relativeTime(comment.createdAt),
                        style:
                            const TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(comment.content),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _relativeTime(DateTime t) {
  final diff = DateTime.now().difference(t);
  if (diff.inMinutes < 1) return '刚刚';
  if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
  if (diff.inHours < 24) return '${diff.inHours} 小时前';
  if (diff.inDays < 30) return '${diff.inDays} 天前';
  return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
}
