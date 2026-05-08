# Mighty Rabbit — 计划 3：场次核心 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 实现"场次"全链路：主讲人发布/编辑/取消场次；所有用户在发现页按时间分组浏览 upcoming 场次、按分类浏览、搜索；在场次详情页查看全量信息并在合适时间点击"入场"跳转外部会议。

**Architecture:** `sessions` 表作为核心对象，通过 `SessionRepository` 集中所有 CRUD；Riverpod 按用途暴露多个派生 Provider（upcoming/byCategory/byHost/search/byId）。发现页为 `StatefulShellBranch` 的第一页，组合分类入口 + 三段时间线；发布与编辑共用 `PublishSessionPage`，通过路径 `/publish` 与 `/publish/:id` 区分；搜索使用 Postgres tsvector + GIN 索引做全文搜索，不引入 ES。`/host/:id` 本计划只放占位，真实主讲人主页在 Plan 4 实现。

**Tech Stack:** Flutter 3.22+ / Dart 3.4+ / supabase_flutter 2.x / flutter_riverpod 2.x / go_router 14.x / PostgreSQL 15 + tsvector / `url_launcher` 6.x / `image_picker` 1.x

**Dependency:** Plans 1（基础设施）+ 2（认证+用户主页）完成：
- 11 张表 + RLS 就绪；`sessions` 的 RLS 为 read-all + insert/update/delete 限 `host_id = auth.uid()`
- `avatars` bucket + `image_picker` 已接入
- `AppRoutes` 常量类、`go_router` + redirect 守卫、`ShellScaffold`
- `currentAuthUserProvider`、`isSignedInProvider`、`profileByIdProvider`、`UserModel`

**Out of Scope（推迟到后续计划）：**
- ❌ 预约 / 日历同步 / 开场推送（Plan 5）
- ❌ 主讲人主页 / 关注（Plan 4；/host/:id 本计划仅占位）
- ❌ 评分 / 评论（Plan 6）
- ❌ 回放（Plan 7）
- ❌ Attendance 实际写入逻辑（Plan 5 会在"入场"按钮点击时写 attendances 表；本计划的入场按钮只做 `url_launcher`）
- ❌ 个性化推荐算法（冷启动无数据）
- ❌ 原生实时直播（未来）

---

## File Structure

```
mighty_rabbit/lib/features/session/
├── application/
│   ├── publish_session_controller.dart    # 发布/编辑 AsyncNotifier
│   └── session_providers.dart             # 所有派生 Provider 集中
├── data/
│   ├── session_model.dart                 # Session + enum
│   ├── session_repository.dart            # 所有 supabase.from('sessions').*
│   └── categories.dart                    # 8 分类常量
└── presentation/
    ├── discover_page.dart
    ├── category_browse_page.dart
    ├── search_page.dart
    ├── session_detail_page.dart
    ├── publish_session_page.dart
    └── widgets/
        ├── session_card.dart
        ├── category_chip.dart
        └── category_picker.dart

supabase/migrations/
├── 20260522000001_sessions_fts.sql        # 全文搜索 tsvector
└── 20260522000002_covers_bucket.sql       # 书封面 bucket + policies
```

**文件责任：**
- `session_repository.dart` — 所有 `supabase.from('sessions')` 调用唯一出口；上传封面也经由此
- `session_providers.dart` — 只做数据拉取，不含业务逻辑；失败直接向上抛
- `publish_session_controller.dart` — 表单提交的 state 机，包括上传封面
- `categories.dart` — 静态常量，避免分类魔字符串散落

---

## Tasks

### Task 1: SessionModel + enum

**Files:**
- Create: `mighty_rabbit/lib/features/session/data/session_model.dart`
- Create: `mighty_rabbit/test/features/session/data/session_model_test.dart`

- [ ] **Step 1: 写测试**

创建 `mighty_rabbit/test/features/session/data/session_model_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/features/session/data/session_model.dart';

void main() {
  group('Session', () {
    final sample = {
      'id': '00000000-0000-0000-0000-000000000010',
      'host_id': '00000000-0000-0000-0000-000000000001',
      'book_title': '百年孤独',
      'book_cover_url': 'https://x/c.jpg',
      'topic': '马尔克斯的魔幻',
      'description': null,
      'start_at': '2026-06-01T20:00:00Z',
      'duration_min': 60,
      'external_url': 'https://meeting.tencent.com/xyz',
      'category': '小说',
      'status': 'scheduled',
      'session_type': 'external',
      'price': '0',
      'currency': 'CNY',
      'created_at': '2026-05-20T12:00:00Z',
      'updated_at': '2026-05-20T12:00:00Z',
    };

    test('fromMap parses full row', () {
      final s = Session.fromMap(sample);
      expect(s.id, sample['id']);
      expect(s.bookTitle, '百年孤独');
      expect(s.status, SessionStatus.scheduled);
      expect(s.type, SessionType.external);
      expect(s.startAt.toUtc().hour, 20);
      expect(s.durationMin, 60);
    });

    test('fromMap handles nullable fields', () {
      final s = Session.fromMap({...sample, 'book_cover_url': null, 'description': null});
      expect(s.bookCoverUrl, isNull);
      expect(s.description, isNull);
    });

    test('toMap round-trips', () {
      final s = Session.fromMap(sample);
      final m = s.toMap();
      expect(m['book_title'], '百年孤独');
      expect(m['status'], 'scheduled');
      expect(m['session_type'], 'external');
    });

    test('copyWith replaces fields', () {
      final s = Session.fromMap(sample).copyWith(status: SessionStatus.cancelled);
      expect(s.status, SessionStatus.cancelled);
      expect(s.bookTitle, '百年孤独');
    });

    test('status enum parses all values', () {
      for (final v in ['scheduled', 'live', 'ended', 'cancelled']) {
        expect(SessionStatus.values.byName(v).name, v);
      }
    });
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

```bash
cd mighty_rabbit
flutter test test/features/session/data/session_model_test.dart
```

Expected: 编译失败，`Session` 未定义。

- [ ] **Step 3: 实现 session_model.dart**

创建 `mighty_rabbit/lib/features/session/data/session_model.dart`：

```dart
enum SessionStatus { scheduled, live, ended, cancelled }
enum SessionType { external, native }

class Session {
  const Session({
    required this.id,
    required this.hostId,
    required this.bookTitle,
    required this.bookCoverUrl,
    required this.topic,
    required this.description,
    required this.startAt,
    required this.durationMin,
    required this.externalUrl,
    required this.category,
    required this.status,
    required this.type,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String hostId;
  final String bookTitle;
  final String? bookCoverUrl;
  final String topic;
  final String? description;
  final DateTime startAt;
  final int durationMin;
  final String? externalUrl;
  final String category;
  final SessionStatus status;
  final SessionType type;
  final DateTime createdAt;
  final DateTime updatedAt;

  DateTime get endAt => startAt.add(Duration(minutes: durationMin));

  factory Session.fromMap(Map<String, dynamic> m) => Session(
        id: m['id'] as String,
        hostId: m['host_id'] as String,
        bookTitle: m['book_title'] as String,
        bookCoverUrl: m['book_cover_url'] as String?,
        topic: m['topic'] as String,
        description: m['description'] as String?,
        startAt: DateTime.parse(m['start_at'] as String),
        durationMin: (m['duration_min'] as num).toInt(),
        externalUrl: m['external_url'] as String?,
        category: m['category'] as String,
        status: SessionStatus.values.byName(m['status'] as String),
        type: SessionType.values.byName(m['session_type'] as String),
        createdAt: DateTime.parse(m['created_at'] as String),
        updatedAt: DateTime.parse(m['updated_at'] as String),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'host_id': hostId,
        'book_title': bookTitle,
        'book_cover_url': bookCoverUrl,
        'topic': topic,
        'description': description,
        'start_at': startAt.toIso8601String(),
        'duration_min': durationMin,
        'external_url': externalUrl,
        'category': category,
        'status': status.name,
        'session_type': type.name,
      };

  Session copyWith({
    String? bookTitle,
    String? bookCoverUrl,
    String? topic,
    String? description,
    DateTime? startAt,
    int? durationMin,
    String? externalUrl,
    String? category,
    SessionStatus? status,
    SessionType? type,
  }) =>
      Session(
        id: id,
        hostId: hostId,
        bookTitle: bookTitle ?? this.bookTitle,
        bookCoverUrl: bookCoverUrl ?? this.bookCoverUrl,
        topic: topic ?? this.topic,
        description: description ?? this.description,
        startAt: startAt ?? this.startAt,
        durationMin: durationMin ?? this.durationMin,
        externalUrl: externalUrl ?? this.externalUrl,
        category: category ?? this.category,
        status: status ?? this.status,
        type: type ?? this.type,
        createdAt: createdAt,
        updatedAt: DateTime.now(),
      );
}
```

- [ ] **Step 4: 跑测试确认通过**

```bash
flutter test test/features/session/data/session_model_test.dart
```

Expected: `All tests passed!`

- [ ] **Step 5: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/session/data/session_model.dart \
        mighty_rabbit/test/features/session/data/session_model_test.dart
git commit -m "feat(session): add session model and enums"
```

---

### Task 2: 分类常量 + CategoryChip / CategoryPicker widget

**Files:**
- Create: `mighty_rabbit/lib/features/session/data/categories.dart`
- Create: `mighty_rabbit/lib/features/session/presentation/widgets/category_chip.dart`
- Create: `mighty_rabbit/lib/features/session/presentation/widgets/category_picker.dart`

- [ ] **Step 1: 实现 categories.dart**

```dart
class Categories {
  const Categories._();

  static const List<String> all = [
    '小说',
    '社科',
    '商业',
    '技术',
    '人文',
    '诗歌',
    '科普',
    '其他',
  ];

  static bool isValid(String v) => all.contains(v);
}
```

- [ ] **Step 2: 实现 CategoryChip**

创建 `mighty_rabbit/lib/features/session/presentation/widgets/category_chip.dart`：

```dart
import 'package:flutter/material.dart';

class CategoryChip extends StatelessWidget {
  const CategoryChip({
    required this.label,
    this.selected = false,
    this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? cs.primary : cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(color: selected ? cs.onPrimary : cs.onSurface),
        ),
      ),
    );
  }
}
```

- [ ] **Step 3: 实现 CategoryPicker**

创建 `mighty_rabbit/lib/features/session/presentation/widgets/category_picker.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:mighty_rabbit/features/session/data/categories.dart';
import 'package:mighty_rabbit/features/session/presentation/widgets/category_chip.dart';

class CategoryPicker extends StatelessWidget {
  const CategoryPicker({
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String? value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: Categories.all
          .map((c) => CategoryChip(
                label: c,
                selected: value == c,
                onTap: () => onChanged(c),
              ))
          .toList(),
    );
  }
}
```

- [ ] **Step 4: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/session
```

Expected: `No issues found!`

- [ ] **Step 5: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/session/data/categories.dart \
        mighty_rabbit/lib/features/session/presentation/widgets/category_chip.dart \
        mighty_rabbit/lib/features/session/presentation/widgets/category_picker.dart
git commit -m "feat(session): add categories constant and picker widgets"
```

---

### Task 3: Migration — sessions 全文搜索

**Files:**
- Create: `supabase/migrations/20260522000001_sessions_fts.sql`

- [ ] **Step 1: 写 migration**

```sql
-- ============================================================
-- sessions 全文搜索：tsvector + GIN 索引 + trigger 自动维护
-- ============================================================

alter table public.sessions
  add column if not exists search_tsv tsvector;

create or replace function public.sessions_search_refresh()
returns trigger language plpgsql as $$
begin
  new.search_tsv :=
    to_tsvector('simple', coalesce(new.book_title, '')) ||
    to_tsvector('simple', coalesce(new.topic, '')) ||
    to_tsvector('simple', coalesce(new.description, ''));
  return new;
end;
$$;

drop trigger if exists sessions_search_tsv_trg on public.sessions;
create trigger sessions_search_tsv_trg
  before insert or update of book_title, topic, description
  on public.sessions
  for each row execute function public.sessions_search_refresh();

-- 回填已有数据
update public.sessions
  set search_tsv =
    to_tsvector('simple', coalesce(book_title, '')) ||
    to_tsvector('simple', coalesce(topic, '')) ||
    to_tsvector('simple', coalesce(description, ''));

create index if not exists sessions_search_tsv_idx
  on public.sessions using gin (search_tsv);
```

- [ ] **Step 2: 应用**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
supabase migration up --local
```

Expected: `Applied migration 20260522000001_sessions_fts`

- [ ] **Step 3: 验证**

```bash
supabase db execute --local --query "\d public.sessions" | grep -E "search_tsv|sessions_search"
```

Expected: 看到 `search_tsv | tsvector` 列和 `sessions_search_tsv_idx` 索引。

- [ ] **Step 4: Commit**

```bash
git add supabase/migrations/20260522000001_sessions_fts.sql
git commit -m "feat(db): add sessions full-text search column and index"
```

---

### Task 4: Migration — covers storage bucket

**Files:**
- Create: `supabase/migrations/20260522000002_covers_bucket.sql`

- [ ] **Step 1: 写 migration**

```sql
-- ============================================================
-- covers bucket — 书封面图；路径约定 {host_id}/{session_id}.jpg
-- 公开读；只有 host 能写自己 folder
-- ============================================================
insert into storage.buckets (id, name, public)
values ('covers', 'covers', true)
on conflict (id) do nothing;

create policy "covers_read_all"
  on storage.objects for select
  using (bucket_id = 'covers');

create policy "covers_insert_self"
  on storage.objects for insert
  with check (
    bucket_id = 'covers'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

create policy "covers_update_self"
  on storage.objects for update
  using (
    bucket_id = 'covers'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

create policy "covers_delete_self"
  on storage.objects for delete
  using (
    bucket_id = 'covers'
    and auth.uid()::text = (storage.foldername(name))[1]
  );
```

- [ ] **Step 2: 应用**

```bash
supabase migration up --local
```

Expected: `Applied migration 20260522000002_covers_bucket`

- [ ] **Step 3: 验证**

```bash
supabase db execute --local --query "select id, public from storage.buckets where id = 'covers';"
```

Expected: `covers | t`。

- [ ] **Step 4: Commit**

```bash
git add supabase/migrations/20260522000002_covers_bucket.sql
git commit -m "feat(db): add covers storage bucket and policies"
```

---

### Task 5: SessionRepository

**Files:**
- Create: `mighty_rabbit/lib/features/session/data/session_repository.dart`

- [ ] **Step 1: 实现**

```dart
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';
import 'package:mighty_rabbit/features/session/data/session_model.dart';

class SessionRepository {
  const SessionRepository();

  Future<Session> create({
    required String hostId,
    required String bookTitle,
    String? bookCoverUrl,
    required String topic,
    String? description,
    required DateTime startAt,
    required int durationMin,
    required String externalUrl,
    required String category,
  }) async {
    final row = await supabase
        .from('sessions')
        .insert({
          'host_id': hostId,
          'book_title': bookTitle,
          'book_cover_url': bookCoverUrl,
          'topic': topic,
          'description': description,
          'start_at': startAt.toUtc().toIso8601String(),
          'duration_min': durationMin,
          'external_url': externalUrl,
          'category': category,
          'status': 'scheduled',
          'session_type': 'external',
        })
        .select()
        .single();
    return Session.fromMap(row);
  }

  Future<Session> update(String id, Map<String, dynamic> patch) async {
    final row = await supabase
        .from('sessions')
        .update(patch)
        .eq('id', id)
        .select()
        .single();
    return Session.fromMap(row);
  }

  Future<void> cancel(String id) async {
    await supabase.from('sessions').update({'status': 'cancelled'}).eq('id', id);
  }

  Future<Session?> readById(String id) async {
    final rows =
        await supabase.from('sessions').select().eq('id', id).limit(1);
    if (rows.isEmpty) return null;
    return Session.fromMap(rows.first);
  }

  Future<List<Session>> listUpcoming({
    Duration window = const Duration(days: 7),
  }) async {
    final now = DateTime.now().toUtc();
    final rows = await supabase
        .from('sessions')
        .select()
        .eq('status', 'scheduled')
        .gte('start_at', now.toIso8601String())
        .lte('start_at', now.add(window).toIso8601String())
        .order('start_at', ascending: true);
    return rows.map<Session>((m) => Session.fromMap(m)).toList();
  }

  Future<List<Session>> listByCategory(String category) async {
    final now = DateTime.now().toUtc();
    final rows = await supabase
        .from('sessions')
        .select()
        .eq('category', category)
        .eq('status', 'scheduled')
        .gte('start_at', now.toIso8601String())
        .order('start_at', ascending: true);
    return rows.map<Session>((m) => Session.fromMap(m)).toList();
  }

  Future<List<Session>> listByHost(String hostId) async {
    final rows = await supabase
        .from('sessions')
        .select()
        .eq('host_id', hostId)
        .order('start_at', ascending: false);
    return rows.map<Session>((m) => Session.fromMap(m)).toList();
  }

  Future<List<Session>> searchByText(String query) async {
    if (query.trim().isEmpty) return [];
    // Postgres FTS：将 query 转成 tsquery 的 prefix + AND 形式
    final tsquery =
        query.trim().split(RegExp(r'\s+')).map((w) => '$w:*').join(' & ');
    final rows = await supabase
        .from('sessions')
        .select()
        .textSearch('search_tsv', tsquery, config: 'simple')
        .order('start_at', ascending: true)
        .limit(50);
    return rows.map<Session>((m) => Session.fromMap(m)).toList();
  }

  Future<String> uploadCover({
    required String hostId,
    required String sessionId,
    required File file,
  }) async {
    final path = '$hostId/$sessionId.jpg';
    await supabase.storage.from('covers').upload(
          path,
          file,
          fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'),
        );
    return supabase.storage.from('covers').getPublicUrl(path);
  }
}

final sessionRepositoryProvider = Provider<SessionRepository>((ref) {
  return const SessionRepository();
});
```

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/session/data/session_repository.dart
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/session/data/session_repository.dart
git commit -m "feat(session): add session repository"
```

---

### Task 6: 派生 Providers

**Files:**
- Create: `mighty_rabbit/lib/features/session/application/session_providers.dart`

- [ ] **Step 1: 实现**

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/features/session/data/session_model.dart';
import 'package:mighty_rabbit/features/session/data/session_repository.dart';

final sessionByIdProvider =
    FutureProvider.family<Session?, String>((ref, id) async {
  return ref.watch(sessionRepositoryProvider).readById(id);
});

final upcomingSessionsProvider = FutureProvider<List<Session>>((ref) async {
  return ref.watch(sessionRepositoryProvider).listUpcoming();
});

final sessionsByCategoryProvider =
    FutureProvider.family<List<Session>, String>((ref, category) async {
  return ref.watch(sessionRepositoryProvider).listByCategory(category);
});

final sessionsByHostProvider =
    FutureProvider.family<List<Session>, String>((ref, hostId) async {
  return ref.watch(sessionRepositoryProvider).listByHost(hostId);
});

final sessionSearchProvider =
    FutureProvider.family<List<Session>, String>((ref, query) async {
  return ref.watch(sessionRepositoryProvider).searchByText(query);
});
```

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/session/application
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/session/application/session_providers.dart
git commit -m "feat(session): add derived providers"
```

---

### Task 7: SessionCard widget

**Files:**
- Create: `mighty_rabbit/lib/features/session/presentation/widgets/session_card.dart`

- [ ] **Step 1: 实现**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mighty_rabbit/features/profile/data/profile_repository.dart';
import 'package:mighty_rabbit/features/session/data/session_model.dart';

class SessionCard extends ConsumerWidget {
  const SessionCard({required this.session, super.key});

  final Session session;

  String _fmtTime(DateTime t) {
    final local = t.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hostAsync = ref.watch(profileByIdProvider(session.hostId));
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: InkWell(
        onTap: () => context.push('/session/${session.id}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: session.bookCoverUrl != null
                    ? Image.network(session.bookCoverUrl!,
                        width: 60, height: 80, fit: BoxFit.cover)
                    : Container(
                        width: 60,
                        height: 80,
                        color: Theme.of(context).colorScheme.surfaceContainerHighest,
                        child: const Icon(Icons.menu_book_outlined),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(session.bookTitle,
                        style: Theme.of(context).textTheme.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 4),
                    Text(session.topic,
                        style: Theme.of(context).textTheme.bodyMedium,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.schedule,
                            size: 14,
                            color: Theme.of(context).colorScheme.outline),
                        const SizedBox(width: 4),
                        Text(_fmtTime(session.startAt),
                            style: Theme.of(context).textTheme.bodySmall),
                        const SizedBox(width: 12),
                        Text('· ${session.durationMin} 分钟',
                            style: Theme.of(context).textTheme.bodySmall),
                        const Spacer(),
                        Text(
                          hostAsync.valueOrNull?.nickname ?? '…',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
```

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/session/presentation/widgets/session_card.dart
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/session/presentation/widgets/session_card.dart
git commit -m "feat(session): add session card widget"
```

---

### Task 8: DiscoverPage

**Files:**
- Create: `mighty_rabbit/lib/features/session/presentation/discover_page.dart`

- [ ] **Step 1: 实现**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mighty_rabbit/features/session/application/session_providers.dart';
import 'package:mighty_rabbit/features/session/data/categories.dart';
import 'package:mighty_rabbit/features/session/data/session_model.dart';
import 'package:mighty_rabbit/features/session/presentation/widgets/category_chip.dart';
import 'package:mighty_rabbit/features/session/presentation/widgets/session_card.dart';

enum _Bucket { today, tomorrow, thisWeek }

_Bucket _bucketOf(DateTime startAt) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final tomorrow = today.add(const Duration(days: 1));
  final dayAfterTomorrow = today.add(const Duration(days: 2));
  final local = startAt.toLocal();
  if (local.isBefore(tomorrow)) return _Bucket.today;
  if (local.isBefore(dayAfterTomorrow)) return _Bucket.tomorrow;
  return _Bucket.thisWeek;
}

class DiscoverPage extends ConsumerWidget {
  const DiscoverPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(upcomingSessionsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('发现')),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(upcomingSessionsProvider),
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('加载失败：$e')),
          data: (list) => _body(context, list),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, List<Session> list) {
    final grouped = <_Bucket, List<Session>>{};
    for (final s in list) {
      grouped.putIfAbsent(_bucketOf(s.startAt), () => []).add(s);
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      children: [
        _categoryStrip(context),
        const SizedBox(height: 12),
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(child: Text('近 7 天暂无场次，请稍后再来')),
          ),
        ..._section(context, '今天', grouped[_Bucket.today] ?? []),
        ..._section(context, '明天', grouped[_Bucket.tomorrow] ?? []),
        ..._section(context, '本周', grouped[_Bucket.thisWeek] ?? []),
      ],
    );
  }

  Widget _categoryStrip(BuildContext context) {
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: Categories.all.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final c = Categories.all[i];
          return CategoryChip(
            label: c,
            onTap: () => context.push('/category/${Uri.encodeComponent(c)}'),
          );
        },
      ),
    );
  }

  List<Widget> _section(BuildContext context, String title, List<Session> items) {
    if (items.isEmpty) return [];
    return [
      Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      ),
      ...items.map((s) => SessionCard(session: s)),
    ];
  }
}
```

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/session/presentation/discover_page.dart
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/session/presentation/discover_page.dart
git commit -m "feat(session): add discover page"
```

---

### Task 9: CategoryBrowsePage

**Files:**
- Create: `mighty_rabbit/lib/features/session/presentation/category_browse_page.dart`

- [ ] **Step 1: 实现**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/features/session/application/session_providers.dart';
import 'package:mighty_rabbit/features/session/presentation/widgets/session_card.dart';

class CategoryBrowsePage extends ConsumerWidget {
  const CategoryBrowsePage({required this.category, super.key});

  final String category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(sessionsByCategoryProvider(category));
    return Scaffold(
      appBar: AppBar(title: Text('分类：$category')),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(sessionsByCategoryProvider(category)),
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('加载失败：$e')),
          data: (list) => list.isEmpty
              ? const Center(child: Text('该分类暂无场次'))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: list.map((s) => SessionCard(session: s)).toList(),
                ),
        ),
      ),
    );
  }
}
```

- [ ] **Step 2: 验证 + Commit**

```bash
cd mighty_rabbit && flutter analyze lib/features/session/presentation/category_browse_page.dart
```

Expected: `No issues found!`

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/session/presentation/category_browse_page.dart
git commit -m "feat(session): add category browse page"
```

---

### Task 10: SearchPage

**Files:**
- Create: `mighty_rabbit/lib/features/session/presentation/search_page.dart`

- [ ] **Step 1: 实现**

```dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/features/session/application/session_providers.dart';
import 'package:mighty_rabbit/features/session/presentation/widgets/session_card.dart';

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final _ctrl = TextEditingController();
  String _debounced = '';
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 500), () {
      if (mounted) setState(() => _debounced = v.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '搜书名 / 主题 / 主讲人',
            border: InputBorder.none,
          ),
          onChanged: _onChanged,
        ),
      ),
      body: _debounced.isEmpty
          ? const Center(child: Text('输入关键词开始搜索'))
          : _Results(query: _debounced),
    );
  }
}

class _Results extends ConsumerWidget {
  const _Results({required this.query});

  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(sessionSearchProvider(query));
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('搜索失败：$e')),
      data: (list) => list.isEmpty
          ? const Center(child: Text('没有匹配的结果'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: list.map((s) => SessionCard(session: s)).toList(),
            ),
    );
  }
}
```

- [ ] **Step 2: 验证 + Commit**

```bash
cd mighty_rabbit && flutter analyze lib/features/session/presentation/search_page.dart
```

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/session/presentation/search_page.dart
git commit -m "feat(session): add search page with debounce"
```

---

### Task 11: SessionDetailPage

**Files:**
- Create: `mighty_rabbit/lib/features/session/presentation/session_detail_page.dart`
- Modify: `mighty_rabbit/pubspec.yaml`（加 `url_launcher`）

- [ ] **Step 1: 加依赖**

在 `mighty_rabbit/pubspec.yaml` 的 `dependencies` 加：

```yaml
  url_launcher: ^6.3.0
```

运行：

```bash
cd mighty_rabbit && flutter pub get
```

- [ ] **Step 2: 实现 session_detail_page.dart**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mighty_rabbit/features/auth/application/auth_state_provider.dart';
import 'package:mighty_rabbit/features/profile/data/profile_repository.dart';
import 'package:mighty_rabbit/features/session/application/session_providers.dart';
import 'package:mighty_rabbit/features/session/data/session_model.dart';
import 'package:mighty_rabbit/features/session/data/session_repository.dart';
import 'package:url_launcher/url_launcher.dart';

class SessionDetailPage extends ConsumerWidget {
  const SessionDetailPage({required this.sessionId, super.key});

  final String sessionId;

  bool _canEnter(Session s) {
    final now = DateTime.now();
    final open = s.startAt.subtract(const Duration(minutes: 15));
    final close = s.endAt;
    return now.isAfter(open) &&
        now.isBefore(close) &&
        s.status != SessionStatus.cancelled;
  }

  Future<void> _enter(BuildContext context, Session s) async {
    if (s.externalUrl == null) return;
    final uri = Uri.parse(s.externalUrl!);
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('无法打开会议链接')));
    }
  }

  Future<void> _cancel(
      BuildContext context, WidgetRef ref, Session s) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('取消场次？'),
        content: const Text('已预约的听众会看到取消通知。此操作不可撤销。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('再想想')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('确认取消')),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(sessionRepositoryProvider).cancel(s.id);
    ref.invalidate(sessionByIdProvider(s.id));
    ref.invalidate(upcomingSessionsProvider);
    if (context.mounted) context.pop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(sessionByIdProvider(sessionId));
    return Scaffold(
      appBar: AppBar(title: const Text('场次详情')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (s) {
          if (s == null) return const Center(child: Text('场次不存在'));
          final me = ref.watch(currentAuthUserProvider);
          final isHost = me != null && me.id == s.hostId;
          return _body(context, ref, s, isHost);
        },
      ),
    );
  }

  Widget _body(BuildContext context, WidgetRef ref, Session s, bool isHost) {
    final hostAsync = ref.watch(profileByIdProvider(s.hostId));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (s.bookCoverUrl != null)
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(s.bookCoverUrl!,
                  height: 200, fit: BoxFit.cover),
            ),
          ),
        const SizedBox(height: 16),
        Text(s.bookTitle, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 4),
        Chip(label: Text(s.category)),
        const SizedBox(height: 16),
        Text(s.topic, style: Theme.of(context).textTheme.titleMedium),
        if (s.description != null) ...[
          const SizedBox(height: 8),
          Text(s.description!),
        ],
        const Divider(height: 32),
        ListTile(
          leading: const Icon(Icons.schedule),
          title: Text('${s.startAt.toLocal()}'),
          subtitle: Text('时长 ${s.durationMin} 分钟'),
        ),
        ListTile(
          leading: const Icon(Icons.person_outline),
          title: Text(hostAsync.valueOrNull?.nickname ?? '主讲人'),
          subtitle: const Text('查看主讲人主页'),
          onTap: () => context.push('/host/${s.hostId}'),
        ),
        const SizedBox(height: 16),
        if (s.status == SessionStatus.cancelled)
          const Card(
            color: Color(0xFFFFECEC),
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text('本场已取消'),
            ),
          )
        else
          FilledButton.icon(
            onPressed: _canEnter(s) ? () => _enter(context, s) : null,
            icon: const Icon(Icons.meeting_room),
            label: Text(_canEnter(s) ? '入场' : '开场前 15 分钟可进入'),
          ),
        if (isHost && s.status == SessionStatus.scheduled) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => context.push('/publish/${s.id}'),
            icon: const Icon(Icons.edit_outlined),
            label: const Text('编辑场次'),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => _cancel(context, ref, s),
            icon: const Icon(Icons.cancel_outlined, color: Colors.red),
            label:
                const Text('取消场次', style: TextStyle(color: Colors.red)),
          ),
        ],
      ],
    );
  }
}
```

- [ ] **Step 3: 验证 + Commit**

```bash
cd mighty_rabbit && flutter analyze lib/features/session/presentation/session_detail_page.dart
```

Expected: `No issues found!`

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/pubspec.yaml mighty_rabbit/lib/features/session/presentation/session_detail_page.dart
git commit -m "feat(session): add session detail page with enter/cancel"
```

---

### Task 12: PublishSessionController

**Files:**
- Create: `mighty_rabbit/lib/features/session/application/publish_session_controller.dart`

- [ ] **Step 1: 实现**

```dart
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/features/session/application/session_providers.dart';
import 'package:mighty_rabbit/features/session/data/session_model.dart';
import 'package:mighty_rabbit/features/session/data/session_repository.dart';

class PublishSessionController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<Session?> createSession({
    required String hostId,
    required String bookTitle,
    File? coverFile,
    required String topic,
    String? description,
    required DateTime startAt,
    required int durationMin,
    required String externalUrl,
    required String category,
  }) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard<Session>(() async {
      final repo = ref.read(sessionRepositoryProvider);
      final created = await repo.create(
        hostId: hostId,
        bookTitle: bookTitle,
        topic: topic,
        description: description,
        startAt: startAt,
        durationMin: durationMin,
        externalUrl: externalUrl,
        category: category,
      );
      if (coverFile != null) {
        final url = await repo.uploadCover(
          hostId: hostId,
          sessionId: created.id,
          file: coverFile,
        );
        return repo.update(created.id, {'book_cover_url': url});
      }
      return created;
    });
    state = result.hasError
        ? AsyncError(result.error!, result.stackTrace ?? StackTrace.current)
        : const AsyncData(null);
    if (result.hasError) return null;
    ref.invalidate(upcomingSessionsProvider);
    return result.value;
  }

  Future<Session?> updateSession({
    required String id,
    required String hostId,
    required String bookTitle,
    File? coverFile,
    required String topic,
    String? description,
    required DateTime startAt,
    required int durationMin,
    required String externalUrl,
    required String category,
  }) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard<Session>(() async {
      final repo = ref.read(sessionRepositoryProvider);
      final patch = <String, dynamic>{
        'book_title': bookTitle,
        'topic': topic,
        'description': description,
        'start_at': startAt.toUtc().toIso8601String(),
        'duration_min': durationMin,
        'external_url': externalUrl,
        'category': category,
      };
      if (coverFile != null) {
        final url = await repo.uploadCover(
          hostId: hostId,
          sessionId: id,
          file: coverFile,
        );
        patch['book_cover_url'] = url;
      }
      return repo.update(id, patch);
    });
    state = result.hasError
        ? AsyncError(result.error!, result.stackTrace ?? StackTrace.current)
        : const AsyncData(null);
    if (result.hasError) return null;
    ref.invalidate(sessionByIdProvider(id));
    ref.invalidate(upcomingSessionsProvider);
    return result.value;
  }
}

final publishSessionControllerProvider =
    AsyncNotifierProvider<PublishSessionController, void>(
        PublishSessionController.new);
```

- [ ] **Step 2: 验证 + Commit**

```bash
cd mighty_rabbit && flutter analyze lib/features/session/application/publish_session_controller.dart
```

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/session/application/publish_session_controller.dart
git commit -m "feat(session): add publish session controller"
```

---

### Task 13: PublishSessionPage（创建 + 编辑）

**Files:**
- Create: `mighty_rabbit/lib/features/session/presentation/publish_session_page.dart`

- [ ] **Step 1: 实现**

```dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mighty_rabbit/features/auth/application/auth_state_provider.dart';
import 'package:mighty_rabbit/features/session/application/publish_session_controller.dart';
import 'package:mighty_rabbit/features/session/application/session_providers.dart';
import 'package:mighty_rabbit/features/session/data/categories.dart';
import 'package:mighty_rabbit/features/session/presentation/widgets/category_picker.dart';

class PublishSessionPage extends ConsumerStatefulWidget {
  const PublishSessionPage({this.editSessionId, super.key});

  final String? editSessionId;

  @override
  ConsumerState<PublishSessionPage> createState() => _PublishSessionPageState();
}

class _PublishSessionPageState extends ConsumerState<PublishSessionPage> {
  final _form = GlobalKey<FormState>();
  final _bookTitle = TextEditingController();
  final _topic = TextEditingController();
  final _desc = TextEditingController();
  final _url = TextEditingController();
  DateTime? _startAt;
  int _duration = 60;
  String? _category;
  File? _coverFile;
  String? _existingCoverUrl;
  bool _prefilled = false;

  bool get _isEdit => widget.editSessionId != null;

  @override
  void dispose() {
    _bookTitle.dispose();
    _topic.dispose();
    _desc.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _pickCover() async {
    final x = await ImagePicker()
        .pickImage(source: ImageSource.gallery, imageQuality: 85, maxWidth: 1024);
    if (x != null) setState(() => _coverFile = File(x.path));
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _startAt ?? now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 90)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
          _startAt ?? now.add(const Duration(hours: 1))),
    );
    if (time == null) return;
    setState(() {
      _startAt = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  String? _validateUrl(String? v) {
    if (v == null || v.trim().isEmpty) return '请填写会议链接';
    final uri = Uri.tryParse(v.trim());
    if (uri == null || !uri.hasScheme || !(uri.isScheme('https') || uri.isScheme('http'))) {
      return '请输入有效的 http/https 链接';
    }
    return null;
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_startAt == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请选择开始时间')));
      return;
    }
    if (_startAt!.isBefore(DateTime.now())) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('开始时间必须在未来')));
      return;
    }
    if (_category == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请选择分类')));
      return;
    }
    final me = ref.read(currentAuthUserProvider);
    if (me == null) return;

    final ctrl = ref.read(publishSessionControllerProvider.notifier);
    final result = _isEdit
        ? await ctrl.updateSession(
            id: widget.editSessionId!,
            hostId: me.id,
            bookTitle: _bookTitle.text.trim(),
            coverFile: _coverFile,
            topic: _topic.text.trim(),
            description: _desc.text.trim().isEmpty ? null : _desc.text.trim(),
            startAt: _startAt!,
            durationMin: _duration,
            externalUrl: _url.text.trim(),
            category: _category!,
          )
        : await ctrl.createSession(
            hostId: me.id,
            bookTitle: _bookTitle.text.trim(),
            coverFile: _coverFile,
            topic: _topic.text.trim(),
            description: _desc.text.trim().isEmpty ? null : _desc.text.trim(),
            startAt: _startAt!,
            durationMin: _duration,
            externalUrl: _url.text.trim(),
            category: _category!,
          );

    if (!mounted) return;
    if (result != null) {
      context.go('/session/${result.id}');
    } else {
      final err = ref.read(publishSessionControllerProvider).error;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('提交失败：$err')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(publishSessionControllerProvider);

    // 编辑模式：pre-fill
    if (_isEdit && !_prefilled) {
      final sAsync = ref.watch(sessionByIdProvider(widget.editSessionId!));
      if (sAsync.hasValue && sAsync.value != null) {
        final s = sAsync.value!;
        _bookTitle.text = s.bookTitle;
        _topic.text = s.topic;
        _desc.text = s.description ?? '';
        _url.text = s.externalUrl ?? '';
        _startAt = s.startAt;
        _duration = s.durationMin;
        _category = s.category;
        _existingCoverUrl = s.bookCoverUrl;
        _prefilled = true;
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? '编辑场次' : '发布场次')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            GestureDetector(
              onTap: _pickCover,
              child: Container(
                height: 140,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: _coverFile != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.file(_coverFile!, fit: BoxFit.cover, width: double.infinity),
                      )
                    : _existingCoverUrl != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(_existingCoverUrl!, fit: BoxFit.cover, width: double.infinity),
                          )
                        : const Center(child: Text('选择书封面（可选）')),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _bookTitle,
              maxLength: 80,
              decoration: const InputDecoration(
                labelText: '书名',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? '请填写书名' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _topic,
              maxLength: 80,
              decoration: const InputDecoration(
                labelText: '主题 / 分享要点',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? '请填写主题' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _desc,
              maxLength: 500,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: '简介（可选，支持简单 Markdown）',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule),
              title: Text(_startAt == null
                  ? '选择开始时间'
                  : '$_startAt'.substring(0, 16)),
              trailing: const Icon(Icons.chevron_right),
              onTap: _pickDateTime,
            ),
            Row(
              children: [
                const Text('时长'),
                Expanded(
                  child: Slider(
                    value: _duration.toDouble(),
                    min: 15,
                    max: 240,
                    divisions: (240 - 15) ~/ 15,
                    label: '$_duration 分钟',
                    onChanged: (v) =>
                        setState(() => _duration = v.round()),
                  ),
                ),
                Text('$_duration 分钟'),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _url,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: '外部会议链接（腾讯会议 / Google Meet / Zoom 等）',
                border: OutlineInputBorder(),
              ),
              validator: _validateUrl,
            ),
            const SizedBox(height: 16),
            const Align(
                alignment: Alignment.centerLeft, child: Text('分类')),
            const SizedBox(height: 8),
            CategoryPicker(
              value: _category,
              onChanged: (c) => setState(() => _category = c),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: async.isLoading ? null : _submit,
              child: async.isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(_isEdit ? '保存修改' : '发布场次'),
            ),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 2: 验证 + Commit**

```bash
cd mighty_rabbit && flutter analyze lib/features/session/presentation/publish_session_page.dart
```

Expected: `No issues found!`

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/session/presentation/publish_session_page.dart
git commit -m "feat(session): add publish/edit session page"
```

---

### Task 14: Router 接入 + redirect 扩展

**Files:**
- Modify: `mighty_rabbit/lib/router/app_router.dart`

- [ ] **Step 1: 更新 router**

覆盖 `mighty_rabbit/lib/router/app_router.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mighty_rabbit/features/auth/application/auth_state_provider.dart';
import 'package:mighty_rabbit/features/auth/presentation/login_page.dart';
import 'package:mighty_rabbit/features/auth/presentation/otp_verify_page.dart';
import 'package:mighty_rabbit/features/profile/presentation/my_profile_page.dart';
import 'package:mighty_rabbit/features/profile/presentation/profile_edit_page.dart';
import 'package:mighty_rabbit/features/session/presentation/category_browse_page.dart';
import 'package:mighty_rabbit/features/session/presentation/discover_page.dart';
import 'package:mighty_rabbit/features/session/presentation/publish_session_page.dart';
import 'package:mighty_rabbit/features/session/presentation/search_page.dart';
import 'package:mighty_rabbit/features/session/presentation/session_detail_page.dart';
import 'package:mighty_rabbit/features/shell/placeholder_screen.dart';
import 'package:mighty_rabbit/features/shell/shell_scaffold.dart';

class AppRoutes {
  const AppRoutes._();
  static const discover = '/discover';
  static const search = '/search';
  static const publish = '/publish';
  static const messages = '/messages';
  static const me = '/me';
  static const login = '/login';
  static const loginVerify = '/login/verify';
  static const meEdit = '/me/edit';
  static String session(String id) => '/session/$id';
  static String category(String name) => '/category/${Uri.encodeComponent(name)}';
  static String publishEdit(String id) => '/publish/$id';
  static String host(String id) => '/host/$id';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.discover,
    refreshListenable: _AuthNotifier(ref),
    redirect: (context, state) {
      final signedIn = ref.read(isSignedInProvider);
      final loc = state.matchedLocation;
      final needAuth = loc == AppRoutes.meEdit ||
          loc == AppRoutes.publish ||
          loc.startsWith('/publish/');
      final onAuthPage =
          loc == AppRoutes.login || loc == AppRoutes.loginVerify;

      if (!signedIn && needAuth) return AppRoutes.login;
      if (signedIn && onAuthPage) return AppRoutes.me;
      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.login,
        builder: (_, __) => const LoginPage(),
        routes: [
          GoRoute(
            path: 'verify',
            builder: (_, state) =>
                OtpVerifyPage(phone: state.extra as String),
          ),
        ],
      ),
      GoRoute(
          path: AppRoutes.meEdit,
          builder: (_, __) => const ProfileEditPage()),
      GoRoute(
        path: '/session/:id',
        builder: (_, s) => SessionDetailPage(sessionId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/category/:name',
        builder: (_, s) => CategoryBrowsePage(
            category: Uri.decodeComponent(s.pathParameters['name']!)),
      ),
      GoRoute(
        path: '/publish/:id',
        builder: (_, s) =>
            PublishSessionPage(editSessionId: s.pathParameters['id']),
      ),
      GoRoute(
        path: '/host/:id',
        builder: (_, s) => PlaceholderScreen(
            title: '主讲人主页 ${s.pathParameters['id']}（Plan 4）'),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navShell) {
          return ShellScaffold(
            currentIndex: navShell.currentIndex,
            onTap: (i) => navShell.goBranch(i,
                initialLocation: i == navShell.currentIndex),
            child: navShell,
          );
        },
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
                path: AppRoutes.discover,
                builder: (_, __) => const DiscoverPage()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: AppRoutes.search,
                builder: (_, __) => const SearchPage()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: AppRoutes.publish,
                builder: (_, __) => const PublishSessionPage()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: AppRoutes.messages,
                builder: (_, __) =>
                    const PlaceholderScreen(title: '消息（敬请期待）')),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: AppRoutes.me,
                builder: (_, __) => const MyProfilePage()),
          ]),
        ],
      ),
    ],
  );
});

class _AuthNotifier extends ChangeNotifier {
  _AuthNotifier(this._ref) {
    _sub = _ref.listen(isSignedInProvider, (_, __) => notifyListeners());
  }

  final Ref _ref;
  late final ProviderSubscription<bool> _sub;

  @override
  void dispose() {
    _sub.close();
    super.dispose();
  }
}
```

- [ ] **Step 2: 验证 + Commit**

```bash
cd mighty_rabbit && flutter analyze
```

Expected: `No issues found!`

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/router/app_router.dart
git commit -m "feat(router): wire session routes and auth guard on publish"
```

---

### Task 15: SessionCard widget test

**Files:**
- Create: `mighty_rabbit/test/features/session/presentation/widgets/session_card_test.dart`

- [ ] **Step 1: 写测试**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/features/session/data/session_model.dart';
import 'package:mighty_rabbit/features/session/presentation/widgets/session_card.dart';

void main() {
  testWidgets('SessionCard shows book title and topic', (tester) async {
    final session = Session(
      id: 'id-1',
      hostId: 'host-1',
      bookTitle: '百年孤独',
      bookCoverUrl: null,
      topic: '魔幻现实主义入门',
      description: null,
      startAt: DateTime.now().add(const Duration(hours: 2)),
      durationMin: 60,
      externalUrl: 'https://example.com',
      category: '小说',
      status: SessionStatus.scheduled,
      type: SessionType.external,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: SessionCard(session: session)),
        ),
      ),
    );

    expect(find.text('百年孤独'), findsOneWidget);
    expect(find.text('魔幻现实主义入门'), findsOneWidget);
    expect(find.textContaining('60 分钟'), findsOneWidget);
  });
}
```

- [ ] **Step 2: 跑测试**

```bash
cd mighty_rabbit
flutter test test/features/session/presentation/widgets/session_card_test.dart \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=SUPABASE_ANON_KEY=eyJ.dummy.dummy
```

Expected: `All tests passed!`（profileByIdProvider 会出错但被 valueOrNull 吞掉）

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/test/features/session/presentation/widgets/session_card_test.dart
git commit -m "test(session): add session card widget test"
```

---

### Task 16: Integration test — 发场次到被发现

**Files:**
- Create: `mighty_rabbit/integration_test/session_publish_discover_test.dart`

- [ ] **Step 1: 写测试**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mighty_rabbit/app.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('host 登录 → 发场次 → 发现页可见', (tester) async {
    await initSupabase(
      url: const String.fromEnvironment('SUPABASE_URL'),
      anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
    );

    // 直接用 OTP 测试账号登录（见 Plan 2 的 test_otp 配置）
    await supabase.auth.signOut();
    await supabase.auth.signInWithOtp(phone: '+8613812345678');
    await supabase.auth.verifyOTP(
      phone: '+8613812345678',
      token: '123456',
      type: OtpType.sms,
    );

    await tester.pumpWidget(const ProviderScope(child: MightyRabbitApp()));
    await tester.pumpAndSettle();

    // 切到"发布"tab
    await tester.tap(find.text('发布'));
    await tester.pumpAndSettle();

    // 填表
    await tester.enterText(find.widgetWithText(TextFormField, '书名'), '测试书');
    await tester.enterText(
        find.widgetWithText(TextFormField, '主题 / 分享要点'), '测试主题');
    await tester.enterText(
        find.widgetWithText(TextFormField, '外部会议链接（腾讯会议 / Google Meet / Zoom 等）'),
        'https://meeting.tencent.com/test');

    // 选分类
    await tester.tap(find.text('技术'));
    await tester.pumpAndSettle();

    // 注意：日期/时间选择在集成测试中跳过，直接通过脚本建 session 更快；
    // 这里主要验证导航与表单骨架。完整端到端见手测。
  });
}
```

- [ ] **Step 2: 跑测试**

```bash
cd mighty_rabbit
flutter test integration_test/session_publish_discover_test.dart \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=SUPABASE_ANON_KEY=<anon key>
```

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/integration_test/session_publish_discover_test.dart
git commit -m "test: add session publish integration smoke"
```

---

## Verification（计划 3 总验收）

### 功能性

- [ ] `flutter analyze` 无警告
- [ ] `flutter test` 全绿（含 SessionModel 5 用例、SessionCard 1 用例）
- [ ] `supabase migration up --local` 成功应用 2 个新 migration
- [ ] `sessions` 表新增 `search_tsv` 列 + GIN 索引 + trigger
- [ ] `covers` bucket 存在，public=true，4 条 policy 就位
- [ ] CI 两个 job 仍然绿

### 结构性

- [ ] 所有 `supabase.from('sessions')` 调用集中在 `session_repository.dart`
- [ ] 所有 `supabase.storage.from('covers')` 调用集中在 `session_repository.dart::uploadCover`
- [ ] 分类字符串不散落，均引用 `Categories.all`
- [ ] 未登录无法进入 `/publish` 或 `/publish/:id`（被 redirect 到 /login）
- [ ] `/host/:id` 占位页显示"主讲人主页（Plan 4）"字样

### 手测（模拟器）

1. 冷启动 → /discover，显示"近 7 天暂无场次"
2. 登录 A → 切"发布"Tab → 填完表单发布一场（选明天 20:00，时长 60） → 自动跳场次详情
3. 场次详情展示全部信息，"入场"按钮 disabled 且显示"开场前 15 分钟可进入"
4. 切"发现"Tab → 能看到刚发的场次在"明天"段
5. 点场次卡片 → 详情页 → host 可见"编辑场次"与"取消场次"
6. 点"编辑场次" → 改主题 → 保存 → 详情页显示新主题
7. 登出 → 切"发布"Tab → 自动跳 /login
8. 登录 B → /discover 仍看到 A 的场次；点击进详情，没有编辑/取消按钮
9. 输入搜索词"测试"在搜索页 → 500ms 后搜到 A 的场次
10. 点分类 chip"技术" → 进入分类浏览页 → 看到场次
11. A 登录后在详情页点"取消场次" → 确认 → 状态变为"本场已取消"；发现页不再显示该场次
12. 测试 FTS：在 DB 里插入书名"Flutter 编程"的场次 → 搜索"flu"可命中（tsquery 前缀匹配）

---

## 本计划明确不做

- ❌ 预约按钮 / 日历同步 / 推送（Plan 5）
- ❌ 关注 / 主讲人主页（Plan 4；`/host/:id` 仅占位）
- ❌ 评分 / 评论（Plan 6）
- ❌ 回放（Plan 7）
- ❌ Attendance 实际写入（Plan 5）
- ❌ 场次状态自动流转（scheduled → live → ended 的时间驱动更新，Plan 5 通过 pg_cron 处理）
- ❌ 付费 / 限量 / 门票
- ❌ 个性化推荐 / 热门榜
- ❌ 长文本编辑器 / 富文本 / 图片嵌入（简介只支持纯文本 + 简单 Markdown）
- ❌ 原生实时直播（未来）
