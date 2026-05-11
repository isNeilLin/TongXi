import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/config/theme.dart';

/// 底部吸附评论输入栏。
///
/// - [onSend] 为 null 表示未登录；显示"登录后参与讨论"提示，而不是输入框。
/// - [replyToNickname] 非空时顶部显示"回复 @xxx" + 取消回复按钮。
class CommentComposer extends ConsumerStatefulWidget {
  const CommentComposer({
    required this.onSend,
    this.replyToNickname,
    this.onCancelReply,
    super.key,
  });

  final Future<void> Function(String content)? onSend;
  final String? replyToNickname;
  final VoidCallback? onCancelReply;

  @override
  ConsumerState<CommentComposer> createState() => _CommentComposerState();
}

class _CommentComposerState extends ConsumerState<CommentComposer> {
  final _ctrl = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _handleSend() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || widget.onSend == null) return;
    setState(() => _sending = true);
    try {
      await widget.onSend!(text);
      _ctrl.clear();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.of(context).viewInsets.bottom;

    if (widget.onSend == null) {
      return SafeArea(
        top: false,
        child: Container(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + insets),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: AppColors.rule)),
          ),
          child: const Text('登录后参与讨论'),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Container(
        padding: EdgeInsets.fromLTRB(12, 8, 12, 8 + insets),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.rule)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.replyToNickname != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '回复 @${widget.replyToNickname!}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ),
                  IconButton(
                    iconSize: 18,
                    icon: const Icon(Icons.close),
                    onPressed: widget.onCancelReply,
                  ),
                ],
              ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    minLines: 1,
                    maxLines: 4,
                    enabled: !_sending,
                    decoration: const InputDecoration(
                      hintText: '说点什么…',
                      border: OutlineInputBorder(),
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _sending ? null : _handleSend,
                  child: _sending
                      ? const SizedBox(
                          width: 16, height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('发送'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
