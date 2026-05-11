import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/features/rating/application/rating_providers.dart';

/// 弹出评分对话框；成功返回 true，取消返回 false。
Future<bool> showRatingDialog(
  BuildContext context, {
  required String sessionId,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _RatingDialog(sessionId: sessionId),
  );
  return result == true;
}

class _RatingDialog extends ConsumerStatefulWidget {
  const _RatingDialog({required this.sessionId});
  final String sessionId;

  @override
  ConsumerState<_RatingDialog> createState() => _RatingDialogState();
}

class _RatingDialogState extends ConsumerState<_RatingDialog> {
  int _score = 0;
  final _ctrl = TextEditingController();
  bool _submitting = false;
  String? _error;

  static const _maxChars = 50;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_score < 1) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final repo = ref.read(ratingRepositoryProvider);
      await repo.submit(
        sessionId: widget.sessionId,
        score: _score,
        comment: _ctrl.text.trim().isEmpty ? null : _ctrl.text.trim(),
      );
      ref.invalidate(myRatingProvider(widget.sessionId));
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _error = '提交失败：$e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = _score >= 1 && !_submitting;
    return AlertDialog(
      title: const Text('为本场评分'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(5, (i) {
              final v = i + 1;
              final filled = v <= _score;
              return IconButton(
                iconSize: 36,
                icon: Icon(
                  filled ? Icons.star : Icons.star_border,
                  color: Colors.amber,
                ),
                onPressed: _submitting
                    ? null
                    : () => setState(() => _score = v),
              );
            }),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            maxLength: _maxChars,
            maxLines: 3,
            decoration: InputDecoration(
              hintText: '写几句短评（可选，最多 $_maxChars 字）',
              counterText: '${_ctrl.text.characters.length} / $_maxChars',
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: canSubmit ? _submit : null,
          child: _submitting
              ? const SizedBox(
                  width: 16, height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('提交'),
        ),
      ],
    );
  }
}
