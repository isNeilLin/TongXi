# Mighty Rabbit — 计划 7：回放上传 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 主讲人可在场次结束后补录回放（视频 / 音频 / 文字三选一）；所有人可在场次详情页查看回放；回放不强制、可后补、支持替换。

**Architecture:** Supabase Storage `replays` bucket（公开读、主讲人写）承载二进制；`public.replays` 表一场次一条记录，字段 `type` 区分 `video/audio/text`，`url_or_content` 对前两者存 public URL、对 `text` 存 Markdown 原文。文件路径约定 `{session_id}/replay.{ext}`，Storage 写策略通过 `storage.foldername(name)[1]` 解析 session_id 再回查 `sessions.host_id = auth.uid()`。Flutter 端用 `file_picker` 选文件 → `ReplayUploadController` 做上传（带进度）→ 写入表；查看用 `video_player+chewie` / `just_audio` / `flutter_markdown` 三套渲染，按 type 分支。

**Tech Stack:** supabase_flutter 2.x Storage + REST / flutter_riverpod 2.x AsyncNotifier / go_router 子路由 / file_picker 8.x / video_player 2.x + chewie 1.x / just_audio 0.9.x / flutter_markdown 0.7.x

**Dependency:** 计划 1-6 完成，下列前置条件满足：
- `public.replays` 表已存在（session_id UNIQUE / type enum video/audio/text / url_or_content / created_at），RLS 已开启且 `replays_read_all` / `replays_insert_host` / `replays_update_host` 策略已就绪
- `public.sessions` 表含 `host_id`、`status`（enum 含 `ended`）
- Plan 3 已实现 `Session` 模型、`SessionRepository`、`SessionDetailPage`、`sessionByIdProvider.family`
- Plan 2 的 `currentAuthUserProvider` / `isSignedInProvider` 可用
- Plan 2 的 `profile_repository.dart` 使用 Storage `avatars` bucket 的模式可参考

**Out of Scope（明确推迟）：**
- ❌ YouTube / Bilibili 等外链嵌入（MVP 仅支持直接上传）
- ❌ 视频转码 / 压缩 / 封面抽帧（交给 CDN / 后续 Edge Function）
- ❌ 多段回放 / 章节 / 目录（单场一条）
- ❌ 原生直播录制（未来 `session_type='native'` 才会触及）
- ❌ 回放观看量 / 停留时长统计
- ❌ 字幕 / AI 摘要

---

## File Structure

```
mighty_rabbit/lib/
└── features/
    └── replay/
        ├── application/
        │   └── replay_upload_controller.dart   # 上传状态机（含 progress）
        ├── data/
        │   ├── replay_model.dart               # Replay + ReplayType enum
        │   └── replay_repository.dart          # fetch / upsertText / uploadVideo / uploadAudio / delete
        └── presentation/
            ├── replay_upload_page.dart         # 三 Tab 上传页（host-only）
            ├── replay_viewer.dart              # 查看 widget（嵌入 SessionDetailPage）
            └── widgets/
                ├── video_replay_view.dart      # video_player + chewie
                ├── audio_replay_view.dart      # just_audio 基础控件
                └── text_replay_view.dart       # flutter_markdown

supabase/migrations/
└── 20260612000001_replays_bucket.sql           # replays bucket + storage policies
```

**新增文件责任：**
- `replay_model.dart`：`ReplayType` enum + `Replay` 不可变数据类 + `fromMap`/`toMap`
- `replay_repository.dart`：所有 `supabase.from('replays')` 和 `supabase.storage.from('replays')` 调用集中在此；向上层暴露领域方法
- `replay_upload_controller.dart`：`AsyncNotifier<ReplayUploadState>`，其中 `ReplayUploadState` 包含 `progress (0.0-1.0)` + `error`
- `replay_viewer.dart`：纯展示；按 `replay.type` 分支到三个 sub-widget
- `replay_upload_page.dart`：`TabBar` 三页（视频 / 音频 / 文字）；每页内部状态（选择文件、上传进度）用 `ConsumerStatefulWidget`
- Plan 3 的 `SessionDetailPage`：本计划会被小幅修改，在合适的位置插入 `ReplayViewer` 或 "上传回放" 按钮

---

## Tasks

### Task 1: replays Storage bucket + 策略 migration

**Files:**
- Create: `supabase/migrations/20260612000001_replays_bucket.sql`

- [ ] **Step 1: 写 migration**

创建 `supabase/migrations/20260612000001_replays_bucket.sql`：

```sql
-- ============================================================
-- replays Storage bucket
-- 公开读；写/更新/删由场次 host 执行。
-- 文件路径约定：{session_id}/replay.{ext}
-- 通过 storage.foldername(name)[1] 解析 session_id 回查 sessions.host_id
-- ============================================================
insert into storage.buckets (id, name, public, file_size_limit)
values ('replays', 'replays', true, 524288000)  -- 500 MB 上限
on conflict (id) do nothing;

create policy "replays_read_all"
  on storage.objects for select
  using (bucket_id = 'replays');

create policy "replays_insert_session_host"
  on storage.objects for insert
  with check (
    bucket_id = 'replays'
    and exists (
      select 1 from public.sessions s
      where s.id::text = (storage.foldername(name))[1]
        and s.host_id = auth.uid()
    )
  );

create policy "replays_update_session_host"
  on storage.objects for update
  using (
    bucket_id = 'replays'
    and exists (
      select 1 from public.sessions s
      where s.id::text = (storage.foldername(name))[1]
        and s.host_id = auth.uid()
    )
  );

create policy "replays_delete_session_host"
  on storage.objects for delete
  using (
    bucket_id = 'replays'
    and exists (
      select 1 from public.sessions s
      where s.id::text = (storage.foldername(name))[1]
        and s.host_id = auth.uid()
    )
  );
```

- [ ] **Step 2: 应用 migration**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
supabase db reset --local
```

Expected: 全部 migration（含本计划新增的一条）依次应用成功。

- [ ] **Step 3: 验证 bucket**

```bash
supabase db execute --local --query "select id, public, file_size_limit from storage.buckets where id = 'replays';"
```

Expected: `replays | t | 524288000`。

- [ ] **Step 4: 验证策略**

```bash
supabase db execute --local --query "select policyname from pg_policies where schemaname = 'storage' and policyname like 'replays_%';"
```

Expected: 列出 `replays_read_all` / `replays_insert_session_host` / `replays_update_session_host` / `replays_delete_session_host` 四条。

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/20260612000001_replays_bucket.sql
git commit -m "feat(db): add replays storage bucket and host-only policies"
```

---

### Task 2: 新增 Flutter 依赖

**Files:**
- Modify: `mighty_rabbit/pubspec.yaml`

- [ ] **Step 1: 增加依赖**

在 `pubspec.yaml` 的 `dependencies` 段新增：

```yaml
dependencies:
  # ... 已有 ...
  file_picker: ^8.0.0
  video_player: ^2.9.0
  chewie: ^1.8.0
  just_audio: ^0.9.40
  flutter_markdown: ^0.7.3
```

- [ ] **Step 2: 拉取并分析**

```bash
cd mighty_rabbit
flutter pub get
flutter analyze
```

Expected: `Got dependencies!` 且 `No issues found!`

- [ ] **Step 3: iOS Info.plist 媒体权限（若缺）**

编辑 `mighty_rabbit/ios/Runner/Info.plist`，在 `</dict>` 前确保存在（Plan 2 已加过 `NSPhotoLibraryUsageDescription`，此处仅按需补充）：

```xml
<key>NSAppTransportSecurity</key>
<dict>
  <key>NSAllowsArbitraryLoads</key>
  <true/>
</dict>
```

> video_player 在 iOS 加载任意 HTTPS URL 时不需要 ATS 放开；若本地调试播放 http 文件需此项。正式发布前可收紧。

- [ ] **Step 4: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/pubspec.yaml mighty_rabbit/ios/Runner/Info.plist
git commit -m "chore: add file_picker / video_player / chewie / just_audio / flutter_markdown deps"
```

---

### Task 3: ReplayModel + ReplayType enum

**Files:**
- Create: `mighty_rabbit/lib/features/replay/data/replay_model.dart`
- Create: `mighty_rabbit/test/features/replay/data/replay_model_test.dart`

- [ ] **Step 1: 写测试**

创建 `mighty_rabbit/test/features/replay/data/replay_model_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/features/replay/data/replay_model.dart';

void main() {
  group('ReplayType', () {
    test('fromDb maps every db value', () {
      expect(ReplayType.fromDb('video'), ReplayType.video);
      expect(ReplayType.fromDb('audio'), ReplayType.audio);
      expect(ReplayType.fromDb('text'), ReplayType.text);
    });

    test('fromDb throws on unknown', () {
      expect(() => ReplayType.fromDb('xxx'), throwsArgumentError);
    });

    test('toDb round-trips', () {
      for (final t in ReplayType.values) {
        expect(ReplayType.fromDb(t.toDb()), t);
      }
    });
  });

  group('Replay', () {
    test('fromMap parses all fields', () {
      final r = Replay.fromMap({
        'id': 'r-1',
        'session_id': 's-1',
        'type': 'video',
        'url_or_content': 'https://cdn/replays/s-1/replay.mp4',
        'created_at': '2026-06-12T10:00:00Z',
      });
      expect(r.id, 'r-1');
      expect(r.sessionId, 's-1');
      expect(r.type, ReplayType.video);
      expect(r.urlOrContent, 'https://cdn/replays/s-1/replay.mp4');
    });

    test('fromMap handles text replay', () {
      final r = Replay.fromMap({
        'id': 'r-2',
        'session_id': 's-2',
        'type': 'text',
        'url_or_content': '# 今日总结\n讲了三章',
        'created_at': '2026-06-12T10:00:00Z',
      });
      expect(r.type, ReplayType.text);
      expect(r.urlOrContent, startsWith('# 今日总结'));
    });
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

```bash
cd mighty_rabbit
flutter test test/features/replay/data/replay_model_test.dart
```

Expected: 编译失败，`ReplayType` / `Replay` 未定义。

- [ ] **Step 3: 实现 replay_model.dart**

创建 `mighty_rabbit/lib/features/replay/data/replay_model.dart`：

```dart
enum ReplayType {
  video,
  audio,
  text;

  String toDb() => name;

  static ReplayType fromDb(String v) {
    switch (v) {
      case 'video':
        return ReplayType.video;
      case 'audio':
        return ReplayType.audio;
      case 'text':
        return ReplayType.text;
      default:
        throw ArgumentError('Unknown replay type: $v');
    }
  }
}

class Replay {
  const Replay({
    required this.id,
    required this.sessionId,
    required this.type,
    required this.urlOrContent,
    required this.createdAt,
  });

  final String id;
  final String sessionId;
  final ReplayType type;
  final String urlOrContent;
  final DateTime createdAt;

  factory Replay.fromMap(Map<String, dynamic> m) => Replay(
        id: m['id'] as String,
        sessionId: m['session_id'] as String,
        type: ReplayType.fromDb(m['type'] as String),
        urlOrContent: m['url_or_content'] as String,
        createdAt: DateTime.parse(m['created_at'] as String),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'session_id': sessionId,
        'type': type.toDb(),
        'url_or_content': urlOrContent,
        'created_at': createdAt.toIso8601String(),
      };
}
```

- [ ] **Step 4: 跑测试确认通过**

```bash
flutter test test/features/replay/data/replay_model_test.dart
```

Expected: `All tests passed!`

- [ ] **Step 5: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/replay/data/replay_model.dart mighty_rabbit/test/features/replay/data/replay_model_test.dart
git commit -m "feat(replay): add replay model and type enum"
```

---

### Task 4: ReplayRepository

**Files:**
- Create: `mighty_rabbit/lib/features/replay/data/replay_repository.dart`

- [ ] **Step 1: 实现 repository**

创建 `mighty_rabbit/lib/features/replay/data/replay_repository.dart`：

```dart
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';
import 'package:mighty_rabbit/features/replay/data/replay_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ReplayRepository {
  const ReplayRepository();

  /// 取场次的回放；无则 null。
  Future<Replay?> fetchBySession(String sessionId) async {
    final row = await supabase
        .from('replays')
        .select()
        .eq('session_id', sessionId)
        .maybeSingle();
    if (row == null) return null;
    return Replay.fromMap(row);
  }

  /// 文字总结：直接 upsert（session_id UNIQUE）。
  Future<Replay> upsertText(String sessionId, String markdown) async {
    final row = await supabase
        .from('replays')
        .upsert({
          'session_id': sessionId,
          'type': ReplayType.text.toDb(),
          'url_or_content': markdown,
        }, onConflict: 'session_id')
        .select()
        .single();
    return Replay.fromMap(row);
  }

  /// 上传视频文件到 replays/{sessionId}/replay.mp4；然后 upsert 记录。
  Future<Replay> uploadVideo(String sessionId, File file) async {
    return _uploadMedia(
      sessionId: sessionId,
      file: file,
      type: ReplayType.video,
      ext: 'mp4',
      contentType: 'video/mp4',
    );
  }

  /// 上传音频文件；扩展名按 mime 决定（m4a/mp3/wav）。
  Future<Replay> uploadAudio(String sessionId, File file) async {
    final lower = file.path.toLowerCase();
    final (ext, mime) = switch (true) {
      _ when lower.endsWith('.m4a') => ('m4a', 'audio/mp4'),
      _ when lower.endsWith('.wav') => ('wav', 'audio/wav'),
      _ => ('mp3', 'audio/mpeg'),
    };
    return _uploadMedia(
      sessionId: sessionId,
      file: file,
      type: ReplayType.audio,
      ext: ext,
      contentType: mime,
    );
  }

  Future<Replay> _uploadMedia({
    required String sessionId,
    required File file,
    required ReplayType type,
    required String ext,
    required String contentType,
  }) async {
    final path = '$sessionId/replay.$ext';
    await supabase.storage.from('replays').upload(
          path,
          file,
          fileOptions: FileOptions(upsert: true, contentType: contentType),
        );
    final publicUrl = supabase.storage.from('replays').getPublicUrl(path);

    final row = await supabase
        .from('replays')
        .upsert({
          'session_id': sessionId,
          'type': type.toDb(),
          'url_or_content': publicUrl,
        }, onConflict: 'session_id')
        .select()
        .single();
    return Replay.fromMap(row);
  }

  /// 同时删 Storage 文件（若是媒体）和表行。
  Future<void> delete(String sessionId) async {
    final existing = await fetchBySession(sessionId);
    if (existing == null) return;

    if (existing.type != ReplayType.text) {
      // 尝试清理媒体文件；失败不影响表行删除。
      final ext = existing.type == ReplayType.video ? 'mp4' : _audioExtFromUrl(existing.urlOrContent);
      try {
        await supabase.storage.from('replays').remove(['$sessionId/replay.$ext']);
      } on StorageException {
        // 忽略：表行删除更关键。
      }
    }

    await supabase.from('replays').delete().eq('session_id', sessionId);
  }

  String _audioExtFromUrl(String url) {
    final lower = url.toLowerCase();
    if (lower.endsWith('.m4a')) return 'm4a';
    if (lower.endsWith('.wav')) return 'wav';
    return 'mp3';
  }
}

final replayRepositoryProvider = Provider<ReplayRepository>((ref) {
  return const ReplayRepository();
});

/// 按 session 取回放；失败/无记录返回 null。
final replayBySessionProvider =
    FutureProvider.family<Replay?, String>((ref, sessionId) async {
  return ref.watch(replayRepositoryProvider).fetchBySession(sessionId);
});
```

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/replay/data/replay_repository.dart
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/replay/data/replay_repository.dart
git commit -m "feat(replay): add replay repository and providers"
```

---

### Task 5: ReplayUploadController（AsyncNotifier + 进度态）

**Files:**
- Create: `mighty_rabbit/lib/features/replay/application/replay_upload_controller.dart`

- [ ] **Step 1: 实现 controller**

创建 `mighty_rabbit/lib/features/replay/application/replay_upload_controller.dart`：

```dart
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/features/replay/data/replay_model.dart';
import 'package:mighty_rabbit/features/replay/data/replay_repository.dart';

class ReplayUploadState {
  const ReplayUploadState({
    this.progress = 0.0,
    this.uploading = false,
    this.error,
    this.lastUploaded,
  });

  final double progress; // 0.0 - 1.0（粗粒度：0 开始 / 1 完成）
  final bool uploading;
  final Object? error;
  final Replay? lastUploaded;

  ReplayUploadState copyWith({
    double? progress,
    bool? uploading,
    Object? error,
    Replay? lastUploaded,
    bool clearError = false,
  }) =>
      ReplayUploadState(
        progress: progress ?? this.progress,
        uploading: uploading ?? this.uploading,
        error: clearError ? null : (error ?? this.error),
        lastUploaded: lastUploaded ?? this.lastUploaded,
      );
}

class ReplayUploadController extends AsyncNotifier<ReplayUploadState> {
  @override
  Future<ReplayUploadState> build() async => const ReplayUploadState();

  Future<Replay?> uploadText(String sessionId, String markdown) async {
    return _run(() =>
        ref.read(replayRepositoryProvider).upsertText(sessionId, markdown));
  }

  Future<Replay?> uploadVideoFromFile(String sessionId, File file) async {
    return _run(() =>
        ref.read(replayRepositoryProvider).uploadVideo(sessionId, file));
  }

  Future<Replay?> uploadAudioFromFile(String sessionId, File file) async {
    return _run(() =>
        ref.read(replayRepositoryProvider).uploadAudio(sessionId, file));
  }

  Future<Replay?> _run(Future<Replay> Function() op) async {
    // supabase-flutter 的 upload 目前不直接暴露字节级 progress，
    // 故 MVP 采用粗粒度：开始 0.1 → 完成 1.0；后续可替换为分片上传。
    state = AsyncData(
        const ReplayUploadState().copyWith(uploading: true, progress: 0.1, clearError: true));
    try {
      final r = await op();
      // 失效缓存：让 SessionDetailPage 重取 replay。
      ref.invalidate(replayBySessionProvider(r.sessionId));
      state = AsyncData(ReplayUploadState(
        uploading: false,
        progress: 1.0,
        lastUploaded: r,
      ));
      return r;
    } catch (e, st) {
      state = AsyncError(e, st);
      return null;
    }
  }
}

final replayUploadControllerProvider =
    AsyncNotifierProvider<ReplayUploadController, ReplayUploadState>(
        ReplayUploadController.new);
```

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/replay/application
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/replay/application/replay_upload_controller.dart
git commit -m "feat(replay): add replay upload controller with progress state"
```

---

### Task 6: 三个 Replay 渲染子 widget

**Files:**
- Create: `mighty_rabbit/lib/features/replay/presentation/widgets/video_replay_view.dart`
- Create: `mighty_rabbit/lib/features/replay/presentation/widgets/audio_replay_view.dart`
- Create: `mighty_rabbit/lib/features/replay/presentation/widgets/text_replay_view.dart`

- [ ] **Step 1: video_replay_view.dart**

创建 `mighty_rabbit/lib/features/replay/presentation/widgets/video_replay_view.dart`：

```dart
import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

class VideoReplayView extends StatefulWidget {
  const VideoReplayView({required this.url, super.key});

  final String url;

  @override
  State<VideoReplayView> createState() => _VideoReplayViewState();
}

class _VideoReplayViewState extends State<VideoReplayView> {
  VideoPlayerController? _video;
  ChewieController? _chewie;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final v = VideoPlayerController.networkUrl(Uri.parse(widget.url));
      await v.initialize();
      final c = ChewieController(
        videoPlayerController: v,
        aspectRatio: 16 / 9,
        autoInitialize: true,
        autoPlay: false,
        looping: false,
      );
      if (!mounted) {
        v.dispose();
        c.dispose();
        return;
      }
      setState(() {
        _video = v;
        _chewie = c;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  void dispose() {
    _chewie?.dispose();
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return _ErrorRetry(
        message: '视频加载失败',
        onRetry: () {
          setState(() => _error = null);
          _init();
        },
      );
    }
    if (_chewie == null) {
      return const AspectRatio(
        aspectRatio: 16 / 9,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Chewie(controller: _chewie!),
    );
  }
}

class _ErrorRetry extends StatelessWidget {
  const _ErrorRetry({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(24),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message),
            const SizedBox(height: 12),
            FilledButton.tonal(onPressed: onRetry, child: const Text('重试')),
          ],
        ),
      );
}
```

- [ ] **Step 2: audio_replay_view.dart**

创建 `mighty_rabbit/lib/features/replay/presentation/widgets/audio_replay_view.dart`：

```dart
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
              final max = _duration.inMilliseconds == 0 ? 1.0 : _duration.inMilliseconds.toDouble();
              return Column(
                children: [
                  Slider(
                    value: pos.inMilliseconds.clamp(0, _duration.inMilliseconds).toDouble(),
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
```

- [ ] **Step 3: text_replay_view.dart**

创建 `mighty_rabbit/lib/features/replay/presentation/widgets/text_replay_view.dart`：

```dart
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
```

- [ ] **Step 4: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/replay/presentation/widgets
```

Expected: `No issues found!`

- [ ] **Step 5: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/replay/presentation/widgets
git commit -m "feat(replay): add video/audio/text viewer widgets"
```

---

### Task 7: ReplayViewer（按 type 分支）

**Files:**
- Create: `mighty_rabbit/lib/features/replay/presentation/replay_viewer.dart`

- [ ] **Step 1: 实现**

创建 `mighty_rabbit/lib/features/replay/presentation/replay_viewer.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/features/replay/data/replay_model.dart';
import 'package:mighty_rabbit/features/replay/data/replay_repository.dart';
import 'package:mighty_rabbit/features/replay/presentation/widgets/audio_replay_view.dart';
import 'package:mighty_rabbit/features/replay/presentation/widgets/text_replay_view.dart';
import 'package:mighty_rabbit/features/replay/presentation/widgets/video_replay_view.dart';

/// 按 sessionId 拉取并渲染回放；无回放时返回 SizedBox.shrink().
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
              onPressed: () => ref.invalidate(replayBySessionProvider(sessionId)),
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
              child: Text('回放', style: Theme.of(context).textTheme.titleMedium),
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
```

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/replay/presentation/replay_viewer.dart
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/replay/presentation/replay_viewer.dart
git commit -m "feat(replay): add replay viewer switch"
```

---

### Task 8: ReplayUploadPage（三 Tab：视频 / 音频 / 文字）

**Files:**
- Create: `mighty_rabbit/lib/features/replay/presentation/replay_upload_page.dart`

- [ ] **Step 1: 实现**

创建 `mighty_rabbit/lib/features/replay/presentation/replay_upload_page.dart`：

```dart
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mighty_rabbit/features/replay/application/replay_upload_controller.dart';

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
                          color: Theme.of(context).colorScheme.outlineVariant),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: SingleChildScrollView(
                      child: MarkdownBody(data: _ctrl.text, selectable: true),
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
```

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/replay/presentation/replay_upload_page.dart
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/replay/presentation/replay_upload_page.dart
git commit -m "feat(replay): add replay upload page with three tabs"
```

---

### Task 9: Router 接入 `/session/:id/replay/upload`

**Files:**
- Modify: `mighty_rabbit/lib/router/app_router.dart`

- [ ] **Step 1: 扩展路由**

在 `app_router.dart` 中：

1. 顶部 import 增加：

```dart
import 'package:mighty_rabbit/features/replay/presentation/replay_upload_page.dart';
```

2. `AppRoutes` 类中增加常量：

```dart
static const sessionReplayUpload = '/session/:id/replay/upload';
```

3. 在 `routes` 顶层（与 `/login`、`/me/edit` 同级）增加：

```dart
GoRoute(
  path: '/session/:id/replay/upload',
  builder: (context, state) => ReplayUploadPage(
    sessionId: state.pathParameters['id']!,
  ),
),
```

4. `redirect` 中增加：未登录访问该路径 → 跳 `/login`（与 `/me/edit` 同级处理）。

修改后的 redirect 片段示意：

```dart
redirect: (context, state) {
  final signedIn = ref.read(isSignedInProvider);
  final loc = state.matchedLocation;
  final goingToAuthPage =
      loc == AppRoutes.login || loc == AppRoutes.loginVerify;
  final requiresAuth = loc == AppRoutes.meEdit ||
      loc.startsWith('/session/') && loc.endsWith('/replay/upload');

  if (!signedIn && requiresAuth) return AppRoutes.login;
  if (signedIn && goingToAuthPage) return AppRoutes.me;
  return null;
},
```

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/router/app_router.dart
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/router/app_router.dart
git commit -m "feat(router): add replay upload route with auth guard"
```

---

### Task 10: SessionDetailPage 集成 Replay Section

**Files:**
- Modify: `mighty_rabbit/lib/features/session/presentation/session_detail_page.dart`（路径沿用 Plan 3）

- [ ] **Step 1: 在 SessionDetailPage 中插入 Replay 区**

在 session 信息块下方（评论区上方或下方，按现有布局决定）增加如下片段。要点：

- session.status == `ended` 且有 replay → 渲染 `ReplayViewer(sessionId: session.id)`
- session.status == `ended` 且当前 user 是 host 且无 replay → 显示 "上传回放" 按钮跳 `/session/${session.id}/replay/upload`
- 其他情况不渲染

示意（以 Plan 3 现有 `SessionDetailPage` 的 build 为基础，假设可拿到 `session` 和 `currentAuthUser`）：

```dart
import 'package:mighty_rabbit/features/replay/data/replay_repository.dart';
import 'package:mighty_rabbit/features/replay/presentation/replay_viewer.dart';

// ...在 build 方法内合适位置：
Widget _buildReplaySection(BuildContext context, WidgetRef ref, Session session) {
  if (session.status != SessionStatus.ended) return const SizedBox.shrink();

  final replayAsync = ref.watch(replayBySessionProvider(session.id));
  final currentUserId = ref.watch(currentAuthUserProvider)?.id;
  final isHost = currentUserId != null && currentUserId == session.hostId;

  return replayAsync.when(
    loading: () => const Padding(
      padding: EdgeInsets.all(16),
      child: Center(child: CircularProgressIndicator()),
    ),
    error: (_, __) => const SizedBox.shrink(),
    data: (r) {
      if (r != null) {
        return ReplayViewer(sessionId: session.id);
      }
      if (isHost) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            icon: const Icon(Icons.upload),
            label: const Text('上传回放'),
            onPressed: () =>
                context.push('/session/${session.id}/replay/upload'),
          ),
        );
      }
      return const SizedBox.shrink();
    },
  );
}
```

然后在 build 输出的 `ListView` / `Column` 中调用 `_buildReplaySection(context, ref, session)`。

> 注：具体插入位置取决于 Plan 3 的既有布局；如 Plan 3 使用 `SliverList`，按其模式改造。

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/session
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/session/presentation/session_detail_page.dart
git commit -m "feat(session): integrate replay viewer and upload button"
```

---

### Task 11: 集成测试 + 手动验收

**Files:**
- Create: `mighty_rabbit/integration_test/replay_flow_test.dart`

- [ ] **Step 1: 写集成测试**

创建 `mighty_rabbit/integration_test/replay_flow_test.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mighty_rabbit/app.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';
import 'package:mighty_rabbit/features/replay/data/replay_repository.dart';
import 'package:mighty_rabbit/features/session/data/session_repository.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('host 上传文字回放；登出后游客可见', (tester) async {
    await initSupabase(
      url: const String.fromEnvironment('SUPABASE_URL'),
      anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
    );

    // 前置：登录 host（依赖 Plan 2 的 test OTP 配置）
    await supabase.auth.signInWithOtp(phone: '+8613812345678');
    await supabase.auth.verifyOTP(
      phone: '+8613812345678',
      token: '123456',
      type: OtpType.sms,
    );

    // 前置：创建 + 结束一场次（直接走 REST；细节依赖 Plan 3 的 SessionRepository）
    final sessionRepo = SessionRepository();
    final session = await sessionRepo.createSession(/* 参数按 Plan 3 定义 */);
    await sessionRepo.markEnded(session.id);

    // 上传文字回放
    final replayRepo = const ReplayRepository();
    final replay =
        await replayRepo.upsertText(session.id, '# 今日要点\n\n- 第一章');
    expect(replay.type.toDb(), 'text');

    // 登出
    await supabase.auth.signOut();

    // 游客能读
    final visible = await replayRepo.fetchBySession(session.id);
    expect(visible, isNotNull);
    expect(visible!.urlOrContent, contains('今日要点'));

    // 渲染 App → 导航到该 session 详情 → 应看到 Markdown 内容
    await tester.pumpWidget(const ProviderScope(child: MightyRabbitApp()));
    await tester.pumpAndSettle();
    // 具体导航路径取决于 Plan 3 的路由；示例：
    // await tester.tap(find.text(session.bookTitle)); await tester.pumpAndSettle();
    expect(find.textContaining('今日要点'), findsWidgets);
  });
}
```

> 真实端到端受 Plan 3 API 形状影响；如 API 不完全匹配，优先保证黄金路径仓库层断言（create + markEnded + upsertText + fetchBySession）绿，UI 断言可灵活调整。

- [ ] **Step 2: 跑测试**

```bash
cd mighty_rabbit
flutter test integration_test/replay_flow_test.dart \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=SUPABASE_ANON_KEY=<本地 anon key>
```

Expected: `All tests passed!`

- [ ] **Step 3: 手动验收黄金路径**

在模拟器上：

1. ✅ 以 host 登录 → 打开一场 `status = ended` 的场次 → 看到"上传回放"按钮
2. ✅ 点按钮 → 进入 ReplayUploadPage，看到三 Tab
3. ✅ 视频 Tab → 选一个 < 500MB 的 mp4 → 显示文件名和大小 → 点"上传" → 看到 LinearProgressIndicator → 完成 pop 回详情页
4. ✅ 详情页出现 VideoPlayer（16:9）+ 控件可播放
5. ✅ 再次进入 ReplayUploadPage → 切到"文字总结" Tab → 输入 Markdown → 切"预览" → 切回"编辑" → 点"保存" → pop
6. ✅ 详情页内容从视频替换为 Markdown 渲染（因为 replays 表 session_id UNIQUE + upsert）
7. ✅ 退出登录 → 游客访问同一场次 → 看到 Markdown 回放，无"上传回放"按钮
8. ✅ 非 host 已登录用户访问 → 看到 Markdown 回放，无"上传回放"按钮
9. ✅ 上传超过 500MB 的视频 → 得到 "文件超过 500MB 上限" SnackBar，不发起上传

- [ ] **Step 4: DB / Storage 一致性检查**

```bash
supabase db execute --local --query "select session_id, type, substring(url_or_content, 1, 50) from public.replays;"
```

Expected: 每场次最多一行，type 与上述操作一致。

```bash
supabase db execute --local --query "select name from storage.objects where bucket_id = 'replays';"
```

Expected: 仅包含 `{session_id}/replay.*` 形式的文件。

- [ ] **Step 5: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/integration_test/replay_flow_test.dart
git commit -m "test: add replay upload end-to-end flow"
```

---

## Verification（计划 7 总验收）

### 功能性

- [ ] `flutter analyze` 无警告
- [ ] `flutter test` 全绿（ReplayModel 单测 + 既有测试）
- [ ] 集成测试 `replay_flow_test.dart` 通过
- [ ] Task 11 Step 3 的 9 项手动验收全部 ✅
- [ ] CI 在推送后依然绿（migrations job 应用新增的 replays_bucket migration）

### 结构性

- [ ] `supabase.from('replays')` / `supabase.storage.from('replays')` 只出现在 `replay_repository.dart`
- [ ] `ReplayUploadController` 仅调用 repository，不直接触碰 `supabase.*`
- [ ] UI 层（`replay_upload_page.dart` / `replay_viewer.dart` / 三个 sub widget）不导入 supabase 包
- [ ] `replayBySessionProvider` 是 `FutureProvider.family<Replay?, String>`；错误不抛到调用方，而是作为 null 或 AsyncError 处理

### 数据侧

- [ ] `replays` bucket 存在，`public = true`，`file_size_limit = 524288000`
- [ ] 4 条 storage policy 存在（`replays_read_all` / `replays_insert_session_host` / `replays_update_session_host` / `replays_delete_session_host`）
- [ ] 非 host 尝试写 `replays/{foreign_session_id}/replay.mp4` 被拒（Supabase 返回 403 / RLS violation）
- [ ] `public.replays` 的 `session_id UNIQUE` 保障单场最多一条；`upsertText` / 上传媒体都走 `on_conflict = session_id`

### UX

- [ ] 视频回放以 16:9 AspectRatio 渲染，带 Chewie 默认控件
- [ ] 音频回放显示播放/暂停 + 进度 Slider + 总时长
- [ ] 文字回放支持 Markdown 基本语法渲染且可选中复制
- [ ] 加载失败时三类渲染均提供"重试"按钮
- [ ] 非 host / 游客 / 未 ended 场次：不显示"上传回放"按钮

---

## 本计划明确不做

- ❌ 外链回放（YouTube / Bilibili / 自托管）
- ❌ 字节级上传进度（supabase-flutter SDK 未直接暴露；当前做粗粒度 0 → 1）
- ❌ 视频封面抽帧 / 首帧预览
- ❌ 多段回放 / 章节索引
- ❌ 回放观看量 / 完播率 / 热力图
- ❌ 字幕上传 / AI 转写 / AI 摘要
- ❌ 删除回放的 UI 入口（repository 已有 `delete`，UI 推到后续管理功能）
- ❌ 回放版本历史（upsert 直接覆盖）
- ❌ 下载到本地离线观看
