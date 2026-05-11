import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

class TextReplayView extends StatelessWidget {
  const TextReplayView({required this.markdown, super.key});

  final String markdown;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: MarkdownBody(
        data: markdown,
        selectable: true,
      ),
    );
  }
}
