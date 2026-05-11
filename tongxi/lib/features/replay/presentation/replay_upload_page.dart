import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tong_xi/features/replay/application/replay_upload_controller.dart';

const _maxBytes = 524288000; // 500 MB

class ReplayUploadPage extends ConsumerStatefulWidget {
  const ReplayUploadPage({required this.sessionId, super.key});

  final String sessionId;

  @override
  ConsumerState<ReplayUploadPage> createState() => _ReplayUploadPageState();
}

class _ReplayUploadPageState extends ConsumerState<ReplayUploadPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('上传回放'),
        bottom: TabBar(
          controller: _tab,
          tabs: const [
            Tab(text: '视频'),
            Tab(text: '音频'),
            Tab(text: '文字总结'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tab,
        children: [
          _MediaTab(sessionId: widget.sessionId, kind: _MediaKind.video),
          _MediaTab(sessionId: widget.sessionId, kind: _MediaKind.audio),
          _TextTab(sessionId: widget.sessionId),
        ],
      ),
    );
  }
}

enum _MediaKind { video, audio }

class _MediaTab extends ConsumerStatefulWidget {
  const _MediaTab({required this.sessionId, required this.kind});
  final String sessionId;
  final _MediaKind kind;

  @override
  ConsumerState<_MediaTab> createState() => _MediaTabState();
}

class _MediaTabState extends ConsumerState<_MediaTab> {
  File? _file;
  int _bytes = 0;

  List<String> get _exts => widget.kind == _MediaKind.video
      ? ['mp4', 'mov']
      : ['mp3', 'm4a', 'wav'];

  Future<void> _pick() async {
    final r = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: _exts,
    );
    if (r == null || r.files.isEmpty) return;
    final f = r.files.single;
    if (f.path == null) return;
    if ((f.size) > _maxBytes) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('文件超过 500MB 上限')),
      );
      return;
    }
    setState(() {
      _file = File(f.path!);
      _bytes = f.size;
    });
  }

  Future<void> _upload() async {
    if (_file == null) return;
    final notifier = ref.read(replayUploadControllerProvider.notifier);
    final r = widget.kind == _MediaKind.video
        ? await notifier.uploadVideoFromFile(widget.sessionId, _file!)
        : await notifier.uploadAudioFromFile(widget.sessionId, _file!);
    if (!mounted) return;
    if (r != null) {
      context.pop();
    } else {
      final err = ref.read(replayUploadControllerProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('上传失败：$err')),
      );
    }
  }

  String _fmtBytes(int b) {
    if (b < 1024) return '$b B';
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
    return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(replayUploadControllerProvider);
    final uploading = async.valueOrNull?.uploading ?? false;
    final progress = async.valueOrNull?.progress ?? 0.0;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OutlinedButton.icon(
            onPressed: uploading ? null : _pick,
            icon: const Icon(Icons.folder_open),
            label: Text('选择${widget.kind == _MediaKind.video ? '视频' : '音频'}文件'),
          ),
          const SizedBox(height: 16),
          if (_file != null) ...[
            Text('文件：${_file!.uri.pathSegments.last}'),
            const SizedBox(height: 4),
            Text('大小：${_fmtBytes(_bytes)}'),
            const SizedBox(height: 24),
          ],
          if (uploading) ...[
            LinearProgressIndicator(value: progress == 0 ? null : progress),
            const SizedBox(height: 16),
          ],
          FilledButton(
            onPressed: (_file == null || uploading) ? null : _upload,
            child: Text(uploading ? '上传中…' : '上传'),
          ),
        ],
      ),
    );
  }
}

class _TextTab extends ConsumerStatefulWidget {
  const _TextTab({required this.sessionId});
  final String sessionId;

  @override
  ConsumerState<_TextTab> createState() => _TextTabState();
}

class _TextTabState extends ConsumerState<_TextTab> {
  final _ctrl = TextEditingController();
  bool _preview = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请填写内容')),
      );
      return;
    }
    final r = await ref
        .read(replayUploadControllerProvider.notifier)
        .uploadText(widget.sessionId, text);
    if (!mounted) return;
    if (r != null) {
      context.pop();
    } else {
      final err = ref.read(replayUploadControllerProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('保存失败：$err')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(replayUploadControllerProvider);
    final saving = async.valueOrNull?.uploading ?? false;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(_preview ? '预览（Markdown）' : '编辑（支持 Markdown）',
                  style: Theme.of(context).textTheme.bodyMedium),
              TextButton.icon(
                onPressed: () => setState(() => _preview = !_preview),
                icon: Icon(_preview ? Icons.edit : Icons.visibility),
                label: Text(_preview ? '编辑' : '预览'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _preview
                ? Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      border: Border.all(
                          color:
                              Theme.of(context).colorScheme.outlineVariant),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: SingleChildScrollView(
                      child:
                          MarkdownBody(data: _ctrl.text, selectable: true),
                    ),
                  )
                : TextField(
                    controller: _ctrl,
                    maxLines: null,
                    expands: true,
                    textAlignVertical: TextAlignVertical.top,
                    decoration: const InputDecoration(
                      hintText: '# 今日要点\n\n- …',
                      border: OutlineInputBorder(),
                    ),
                  ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: saving ? null : _save,
            child: Text(saving ? '保存中…' : '保存'),
          ),
        ],
      ),
    );
  }
}
