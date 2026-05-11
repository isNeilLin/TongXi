import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

class AudioReplayView extends StatefulWidget {
  const AudioReplayView({required this.url, super.key});
  final String url;

  @override
  State<AudioReplayView> createState() => _AudioReplayViewState();
}

class _AudioReplayViewState extends State<AudioReplayView> {
  final _player = AudioPlayer();
  Object? _error;
  Duration _duration = Duration.zero;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final d = await _player.setUrl(widget.url);
      if (mounted) setState(() => _duration = d ?? Duration.zero);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('音频加载失败'),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: () {
                setState(() => _error = null);
                _init();
              },
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          StreamBuilder<PlayerState>(
            stream: _player.playerStateStream,
            builder: (_, snap) {
              final playing = snap.data?.playing ?? false;
              return IconButton.filled(
                iconSize: 48,
                icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                onPressed: () => playing ? _player.pause() : _player.play(),
              );
            },
          ),
          const SizedBox(height: 12),
          StreamBuilder<Duration>(
            stream: _player.positionStream,
            builder: (_, snap) {
              final pos = snap.data ?? Duration.zero;
              final max = _duration.inMilliseconds == 0
                  ? 1.0
                  : _duration.inMilliseconds.toDouble();
              return Column(
                children: [
                  Slider(
                    value: pos.inMilliseconds
                        .clamp(0, _duration.inMilliseconds)
                        .toDouble(),
                    max: max,
                    onChanged: (v) =>
                        _player.seek(Duration(milliseconds: v.toInt())),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_fmt(pos)),
                      Text(_fmt(_duration)),
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
