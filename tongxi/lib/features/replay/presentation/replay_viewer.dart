import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/features/replay/data/replay_model.dart';
import 'package:tong_xi/features/replay/data/replay_repository.dart';
import 'package:tong_xi/features/replay/presentation/widgets/audio_replay_view.dart';
import 'package:tong_xi/features/replay/presentation/widgets/text_replay_view.dart';
import 'package:tong_xi/features/replay/presentation/widgets/video_replay_view.dart';

/// 按 sessionId 拉取并渲染回放；无回放时返回 SizedBox.shrink()。
class ReplayViewer extends ConsumerWidget {
  const ReplayViewer({required this.sessionId, super.key});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(replayBySessionProvider(sessionId));
    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text('回放加载失败：$e'),
            const SizedBox(height: 8),
            FilledButton.tonal(
              onPressed: () =>
                  ref.invalidate(replayBySessionProvider(sessionId)),
              child: const Text('重试'),
            ),
          ],
        ),
      ),
      data: (r) {
        if (r == null) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
              child: Text('回放',
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            switch (r.type) {
              ReplayType.video => VideoReplayView(url: r.urlOrContent),
              ReplayType.audio => AudioReplayView(url: r.urlOrContent),
              ReplayType.text => TextReplayView(markdown: r.urlOrContent),
            },
          ],
        );
      },
    );
  }
}
