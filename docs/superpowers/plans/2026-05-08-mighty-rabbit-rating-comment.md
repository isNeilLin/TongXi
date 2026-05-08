# Mighty Rabbit — 计划 6：评分 + 评论 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 关闭场次结束后的用户反馈闭环。参与过场次的听众可在 SessionDetailPage 打分 + 留短评；每位主讲人在 HostProfilePage 展示"近 10 场加权平均评分"；同时每个场次拥有独立讨论区（单层回复），支持底部吸附输入、按序展示、长按删除自己的评论。

**Architecture:**
- 数据库层：一个 Postgres 迁移新增 `get_host_rating(p_host uuid)` RPC（近 10 场加权平均，最近一场权重 10，最远权重 1；无评分返回 `null`）。`ratings` / `comments` 两张表在计划 1 已建（含 RLS），本计划仅消费。
- 应用层：新增 `RatingModel` / `RatingRepository`（集中 `supabase.from('ratings')` 与 `rpc('get_host_rating')`） / `CommentModel` / `CommentRepository`（集中 `supabase.from('comments')`）。Riverpod 提供仓储 Provider + `family` Provider 驱动 UI。
- 交互层：SessionDetailPage 在 description 下插入 `CommentList` + `CommentComposer`；当 `session.status == 'ended'` 且用户曾 attended 且尚未评分时，显示"为本场评分"按钮，弹出 `RatingDialog`。HostProfilePage 消费 `hostAggregateRatingProvider` 替换"暂无评分"占位。
- 时间窗强校验让位于 MVP 简化：客户端只根据 `status == 'ended'` + "是否已评过"决定是否显示入口；服务端 RLS 已限定 `user_id = auth.uid()` 做写保护，24h 窗口不在服务端强约束。

**Tech Stack:** Flutter 3.22+ / Dart 3.4+ / supabase_flutter 2.x（PostgREST + RPC）/ flutter_riverpod 2.x / go_router 14.x / PostgreSQL 15 / mocktail（仓储与控制器测试）

**Dependency:** 计划 1-5 完成，下列前置条件满足：
- 11 张表 + RLS 已就绪（含 `ratings(session_id, user_id, score, comment)` unique(session_id, user_id)；`comments(session_id, user_id, parent_id, content)`）
- 计划 3：`Session`、`SessionRepository`、`SessionDetailPage`（含 description 区域，本计划在其下插入评论与评分入口）
- 计划 4：`HostProfilePage` 有"平均评分：暂无评分"占位；`UserModel` 包含 `nickname`、`avatarUrl`
- 计划 5：`rsvpRepositoryProvider`、`attendances` 表（判断用户是否参加过场次）

**Out of Scope（明确推迟）：**
- ❌ 举报 / 敏感词过滤 / 管理员删他人评论（推到计划 8 合规阶段）
- ❌ 评论 @mention、图片、富文本、表情包
- ❌ 评论点赞 / 踩
- ❌ 多级嵌套回复（MVP 固定单层）
- ❌ 客户端 / 服务端 24h 评分时间窗硬校验（MVP 由 `status == 'ended'` + 显示态代替）
- ❌ 评分修改（`ratings` 表允许 update，但本计划 UI 不提供二次入口；首次提交后"为本场评分"按钮消失）
- ❌ 评论实时刷新（Realtime 订阅推到后续；MVP 用 `ref.invalidate` + 下拉刷新）

---

## File Structure

执行完本计划后新增/修改的文件：

```
demo-01/
├── supabase/
│   └── migrations/
│       └── 20260615000001_host_rating_rpc.sql      # get_host_rating RPC
└── mighty_rabbit/
    ├── lib/
    │   └── features/
    │       ├── rating/
    │       │   ├── application/
    │       │   │   └── rating_providers.dart        # repositoryProvider / myRating / hostAggregate
    │       │   ├── data/
    │       │   │   ├── rating_model.dart
    │       │   │   └── rating_repository.dart
    │       │   └── presentation/
    │       │       └── widgets/
    │       │           └── rating_dialog.dart       # 星级 + 短评
    │       ├── comment/
    │       │   ├── application/
    │       │   │   └── comment_providers.dart
    │       │   ├── data/
    │       │   │   ├── comment_model.dart
    │       │   │   └── comment_repository.dart
    │       │   └── presentation/
    │       │       └── widgets/
    │       │           ├── comment_composer.dart   # 底部吸附输入栏
    │       │           └── comment_list.dart       # 单层嵌套列表
    │       ├── session/
    │       │   └── presentation/
    │       │       └── session_detail_page.dart    # 修改：加评分入口 + 评论区
    │       └── profile/
    │           └── presentation/
    │               └── host_profile_page.dart      # 修改：接入真实聚合评分
    ├── test/
    │   ├── features/
    │   │   ├── rating/
    │   │   │   ├── data/
    │   │   │   │   ├── rating_model_test.dart
    │   │   │   │   └── rating_repository_test.dart
    │   │   │   └── presentation/widgets/
    │   │   │       └── rating_dialog_test.dart
    │   │   └── comment/
    │   │       ├── data/
    │   │       │   ├── comment_model_test.dart
    │   │       │   └── comment_repository_test.dart
    │   │       └── presentation/widgets/
    │   │           ├── comment_composer_test.dart
    │   │           └── comment_list_test.dart
    └── integration_test/
        └── rating_comment_flow_test.dart
```

**文件责任：**
- `rating_model.dart`：`Rating` 数据类 + `fromMap/toMap/copyWith`；不依赖 Flutter。
- `rating_repository.dart`：所有 `supabase.from('ratings').*` 与 `supabase.rpc('get_host_rating', ...)` 集中在此，其他层只依赖 `RatingRepository`。
- `rating_providers.dart`：`ratingRepositoryProvider`、`myRatingProvider.family<Rating?, String sessionId>`、`hostAggregateRatingProvider.family<double?, String hostId>`。
- `rating_dialog.dart`：纯 widget，通过 `showDialog<bool>` 返回成功与否；内部 watch `ratingRepositoryProvider` 提交。
- `comment_model.dart` / `comment_repository.dart`：同构职责；`repository.list(sessionId)` 负责 join 昵称/头像并按时间升序返回扁平列表。
- `comment_composer.dart`：有 `replyTo` 时顶部显示"回复 @xxx"+ 取消；未登录态显示"登录后参与讨论"。
- `comment_list.dart`：一级（`parent_id == null`）为主卡，子回复按父聚拢、缩进展示；长按自己的评论弹出删除确认。
- `session_detail_page.dart`（修改）：description 下方插入 `CommentList` + `CommentComposer`；顶部或操作区根据条件显示"为本场评分"按钮。
- `host_profile_page.dart`（修改）：把"暂无评分"占位替换为 `ref.watch(hostAggregateRatingProvider(hostId))`，`data == null` 回落到"暂无评分"。

---

## Tasks

### Task 1: 新增 get_host_rating RPC migration

**Files:**
- Create: `supabase/migrations/20260615000001_host_rating_rpc.sql`

- [ ] **Step 1: 写 migration**

创建 `supabase/migrations/20260615000001_host_rating_rpc.sql`：

```sql
-- ============================================================
-- 主讲人聚合评分：近 10 场的加权平均
-- 权重 = 11 - rn，最近一场权重 10，第 10 场权重 1
-- 无评分返回 null
-- ============================================================
create or replace function public.get_host_rating(p_host uuid)
returns numeric
language sql
stable
as $$
  with recent as (
    select r.score, row_number() over (order by s.start_at desc) as rn
    from public.ratings r
    join public.sessions s on s.id = r.session_id
    where s.host_id = p_host and s.status = 'ended'
  )
  select round(
    (avg(score * (11 - rn))::numeric) / nullif(avg((11 - rn))::numeric, 0),
    2
  )
  from recent
  where rn <= 10;
$$;

comment on function public.get_host_rating(uuid)
  is 'Weighted average rating over the 10 most recent ended sessions of a host. Returns null if no ratings.';

-- 授予匿名 / 登录用户调用权限（读评分是公开的）
grant execute on function public.get_host_rating(uuid) to anon, authenticated;
```

- [ ] **Step 2: 重置本地 DB 应用全部 migration**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
supabase db reset --local
```

Expected: 全部 migration 依次成功，包含 `20260615000001_host_rating_rpc`。

- [ ] **Step 3: 验证函数存在**

```bash
supabase db execute --local --query "select proname from pg_proc where proname = 'get_host_rating';"
```

Expected: 返回一行 `get_host_rating`。

- [ ] **Step 4: 冒烟测试无评分场景**

```bash
supabase db execute --local --query "select public.get_host_rating('00000000-0000-0000-0000-000000000000'::uuid);"
```

Expected: 返回 `null`。

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/20260615000001_host_rating_rpc.sql
git commit -m "feat(db): add get_host_rating rpc for weighted average"
```

---

### Task 2: RatingModel + 单元测试

**Files:**
- Create: `mighty_rabbit/lib/features/rating/data/rating_model.dart`
- Create: `mighty_rabbit/test/features/rating/data/rating_model_test.dart`

- [ ] **Step 1: 先写测试**

创建 `mighty_rabbit/test/features/rating/data/rating_model_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/features/rating/data/rating_model.dart';

void main() {
  group('Rating', () {
    final mapFromDb = <String, dynamic>{
      'id': 'r-1',
      'session_id': 's-1',
      'user_id': 'u-1',
      'score': 5,
      'comment': '讲得好',
      'created_at': '2026-06-15T10:00:00Z',
    };

    test('fromMap maps all fields correctly', () {
      final r = Rating.fromMap(mapFromDb);
      expect(r.id, 'r-1');
      expect(r.sessionId, 's-1');
      expect(r.userId, 'u-1');
      expect(r.score, 5);
      expect(r.comment, '讲得好');
      expect(r.createdAt.toUtc().toIso8601String(), '2026-06-15T10:00:00.000Z');
    });

    test('fromMap tolerates null comment', () {
      final r = Rating.fromMap({...mapFromDb, 'comment': null});
      expect(r.comment, isNull);
    });

    test('toMap excludes id/createdAt for upsert payload', () {
      final r = Rating.fromMap(mapFromDb);
      final payload = r.toMap();
      expect(payload.containsKey('id'), isFalse);
      expect(payload.containsKey('created_at'), isFalse);
      expect(payload['session_id'], 's-1');
      expect(payload['score'], 5);
    });

    test('copyWith overrides only provided fields', () {
      final r = Rating.fromMap(mapFromDb);
      final updated = r.copyWith(score: 3, comment: null, clearComment: true);
      expect(updated.score, 3);
      expect(updated.comment, isNull);
      expect(updated.id, r.id);
    });
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

```bash
cd mighty_rabbit
flutter test test/features/rating/data/rating_model_test.dart
```

Expected: 编译失败，`Rating` 未定义。

- [ ] **Step 3: 实现 model**

创建 `mighty_rabbit/lib/features/rating/data/rating_model.dart`：

```dart
import 'package:meta/meta.dart';

/// 场次评分。对应 public.ratings 一行。
@immutable
class Rating {
  const Rating({
    required this.id,
    required this.sessionId,
    required this.userId,
    required this.score,
    required this.comment,
    required this.createdAt,
  });

  factory Rating.fromMap(Map<String, dynamic> map) {
    return Rating(
      id: map['id'] as String,
      sessionId: map['session_id'] as String,
      userId: map['user_id'] as String,
      score: (map['score'] as num).toInt(),
      comment: map['comment'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }

  final String id;
  final String sessionId;
  final String userId;
  final int score; // 1..5
  final String? comment; // <= 50 chars
  final DateTime createdAt;

  /// upsert 用的写入载荷；server 自行生成 id/created_at。
  Map<String, dynamic> toMap() {
    return {
      'session_id': sessionId,
      'user_id': userId,
      'score': score,
      'comment': comment,
    };
  }

  Rating copyWith({
    String? id,
    String? sessionId,
    String? userId,
    int? score,
    String? comment,
    bool clearComment = false,
    DateTime? createdAt,
  }) {
    return Rating(
      id: id ?? this.id,
      sessionId: sessionId ?? this.sessionId,
      userId: userId ?? this.userId,
      score: score ?? this.score,
      comment: clearComment ? null : (comment ?? this.comment),
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
```

> 注：`meta` 由 `flutter` 间接引入，无需新增依赖。

- [ ] **Step 4: 跑测试确认通过**

```bash
flutter test test/features/rating/data/rating_model_test.dart
```

Expected: `All tests passed!`

- [ ] **Step 5: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/rating/data/rating_model.dart \
        mighty_rabbit/test/features/rating/data/rating_model_test.dart
git commit -m "feat(rating): add rating model with map serialization"
```

---

### Task 3: RatingRepository + 测试

**Files:**
- Create: `mighty_rabbit/lib/features/rating/data/rating_repository.dart`
- Create: `mighty_rabbit/test/features/rating/data/rating_repository_test.dart`

- [ ] **Step 1: 先写测试（mock Supabase PostgREST builder）**

创建 `mighty_rabbit/test/features/rating/data/rating_repository_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/features/rating/data/rating_model.dart';
import 'package:mighty_rabbit/features/rating/data/rating_repository.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockSupabaseClient extends Mock implements SupabaseClient {}
class _MockAuth extends Mock implements GoTrueClient {}
class _MockUser extends Mock implements User {}

void main() {
  late _MockSupabaseClient client;
  late _MockAuth auth;
  late RatingRepository repo;

  setUp(() {
    client = _MockSupabaseClient();
    auth = _MockAuth();
    when(() => client.auth).thenReturn(auth);
    repo = RatingRepository(client: client);
  });

  test('submit throws when user is not authenticated', () async {
    when(() => auth.currentUser).thenReturn(null);
    expect(
      () => repo.submit(sessionId: 's-1', score: 5, comment: null),
      throwsStateError,
    );
  });

  test('myRating returns null when user is not authenticated', () async {
    when(() => auth.currentUser).thenReturn(null);
    expect(await repo.myRating('s-1'), isNull);
  });

  // 更深的 PostgREST 链路在 integration test 覆盖（Task 14）
}
```

- [ ] **Step 2: 跑测试确认失败**

```bash
flutter test test/features/rating/data/rating_repository_test.dart
```

Expected: 编译失败，`RatingRepository` 未定义。

- [ ] **Step 3: 实现 repository**

创建 `mighty_rabbit/lib/features/rating/data/rating_repository.dart`：

```dart
import 'package:mighty_rabbit/features/rating/data/rating_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// 场次评分仓储。唯一能够接触 supabase.from('ratings') 与 rpc 的地方。
class RatingRepository {
  RatingRepository({required SupabaseClient client}) : _client = client;

  final SupabaseClient _client;

  String get _uidOrThrow {
    final u = _client.auth.currentUser;
    if (u == null) {
      throw StateError('must be signed in to submit rating');
    }
    return u.id;
  }

  /// 提交/更新评分。按 (session_id, user_id) 唯一键 upsert。
  Future<Rating> submit({
    required String sessionId,
    required int score,
    required String? comment,
  }) async {
    assert(score >= 1 && score <= 5, 'score out of range');
    final uid = _uidOrThrow;
    final row = await _client
        .from('ratings')
        .upsert(
          {
            'session_id': sessionId,
            'user_id': uid,
            'score': score,
            'comment': comment,
          },
          onConflict: 'session_id,user_id',
        )
        .select()
        .single();
    return Rating.fromMap(row);
  }

  /// 当前登录用户对某场次的评分；未登录或无评分返回 null。
  Future<Rating?> myRating(String sessionId) async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    final row = await _client
        .from('ratings')
        .select()
        .eq('session_id', sessionId)
        .eq('user_id', user.id)
        .maybeSingle();
    return row == null ? null : Rating.fromMap(row);
  }

  /// 某场次的所有评分（按时间正序）。
  Future<List<Rating>> ratingsForSession(String sessionId) async {
    final rows = await _client
        .from('ratings')
        .select()
        .eq('session_id', sessionId)
        .order('created_at', ascending: true);
    return (rows as List)
        .cast<Map<String, dynamic>>()
        .map(Rating.fromMap)
        .toList();
  }

  /// 主讲人近 10 场加权平均评分；无评分返回 null。
  Future<double?> hostAggregateRating(String hostId) async {
    final v = await _client.rpc<dynamic>(
      'get_host_rating',
      params: {'p_host': hostId},
    );
    if (v == null) return null;
    return (v as num).toDouble();
  }
}
```

- [ ] **Step 4: 跑测试确认通过**

```bash
flutter test test/features/rating/data/rating_repository_test.dart
```

Expected: `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add mighty_rabbit/lib/features/rating/data/rating_repository.dart \
        mighty_rabbit/test/features/rating/data/rating_repository_test.dart
git commit -m "feat(rating): add repository with upsert, my rating, host aggregate"
```

---

### Task 4: Rating Providers

**Files:**
- Create: `mighty_rabbit/lib/features/rating/application/rating_providers.dart`

- [ ] **Step 1: 实现 providers**

创建 `mighty_rabbit/lib/features/rating/application/rating_providers.dart`：

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';
import 'package:mighty_rabbit/features/rating/data/rating_model.dart';
import 'package:mighty_rabbit/features/rating/data/rating_repository.dart';

/// Rating 仓储。
final ratingRepositoryProvider = Provider<RatingRepository>((ref) {
  return RatingRepository(client: supabase);
});

/// 当前登录用户对某场次的评分。
final myRatingProvider =
    FutureProvider.family<Rating?, String>((ref, sessionId) async {
  final repo = ref.watch(ratingRepositoryProvider);
  return repo.myRating(sessionId);
});

/// 主讲人近 10 场加权平均评分。
final hostAggregateRatingProvider =
    FutureProvider.family<double?, String>((ref, hostId) async {
  final repo = ref.watch(ratingRepositoryProvider);
  return repo.hostAggregateRating(hostId);
});
```

- [ ] **Step 2: 验证分析通过**

```bash
cd mighty_rabbit
flutter analyze lib/features/rating
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/rating/application/rating_providers.dart
git commit -m "feat(rating): add riverpod providers"
```

---

### Task 5: RatingDialog widget

**Files:**
- Create: `mighty_rabbit/lib/features/rating/presentation/widgets/rating_dialog.dart`
- Create: `mighty_rabbit/test/features/rating/presentation/widgets/rating_dialog_test.dart`

- [ ] **Step 1: 写 widget 测试**

创建 `mighty_rabbit/test/features/rating/presentation/widgets/rating_dialog_test.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/features/rating/application/rating_providers.dart';
import 'package:mighty_rabbit/features/rating/data/rating_model.dart';
import 'package:mighty_rabbit/features/rating/data/rating_repository.dart';
import 'package:mighty_rabbit/features/rating/presentation/widgets/rating_dialog.dart';
import 'package:mocktail/mocktail.dart';

class _FakeRepo extends Mock implements RatingRepository {}

void main() {
  setUpAll(() {
    registerFallbackValue(const Rating(
      id: 'x', sessionId: 'x', userId: 'x',
      score: 1, comment: null,
      createdAt: null as dynamic,
    ));
  });

  testWidgets('submit disabled until user picks a star', (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [ratingRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: _DialogHost(sessionId: 's-1')),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    final submit = find.widgetWithText(FilledButton, '提交');
    final btn = tester.widget<FilledButton>(submit);
    expect(btn.onPressed, isNull);
  });

  testWidgets('counter updates as user types comment', (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [ratingRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: _DialogHost(sessionId: 's-1')),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '很棒');
    await tester.pump();
    expect(find.text('2 / 50'), findsOneWidget);
  });
}

class _DialogHost extends StatelessWidget {
  const _DialogHost({required this.sessionId});
  final String sessionId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Builder(
        builder: (ctx) => Center(
          child: TextButton(
            onPressed: () => showRatingDialog(ctx, sessionId: sessionId),
            child: const Text('打开'),
          ),
        ),
      ),
    );
  }
}
```

> 注：`createdAt` 仅用于 `registerFallbackValue`；实际测试路径不会访问。若想更严谨，可给 `Rating` 提供 `dummy()` 辅助构造器。

- [ ] **Step 2: 跑测试确认失败**

```bash
cd mighty_rabbit
flutter test test/features/rating/presentation/widgets/rating_dialog_test.dart
```

Expected: 编译失败，`RatingDialog`/`showRatingDialog` 未定义。

- [ ] **Step 3: 实现 RatingDialog**

创建 `mighty_rabbit/lib/features/rating/presentation/widgets/rating_dialog.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/features/rating/application/rating_providers.dart';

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
          // 星级选择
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
```

- [ ] **Step 4: 跑测试确认通过**

```bash
flutter test test/features/rating/presentation/widgets/rating_dialog_test.dart
```

Expected: `All tests passed!`

- [ ] **Step 5: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/rating/presentation/widgets/rating_dialog.dart \
        mighty_rabbit/test/features/rating/presentation/widgets/rating_dialog_test.dart
git commit -m "feat(rating): add rating dialog widget"
```

---

### Task 6: SessionDetailPage 评分入口

**Files:**
- Modify: `mighty_rabbit/lib/features/session/presentation/session_detail_page.dart`

- [ ] **Step 1: 在 SessionDetailPage 顶部引入依赖**

在 `session_detail_page.dart` 的 import 段增加：

```dart
import 'package:mighty_rabbit/features/rating/application/rating_providers.dart';
import 'package:mighty_rabbit/features/rating/presentation/widgets/rating_dialog.dart';
import 'package:mighty_rabbit/features/rsvp/application/rsvp_providers.dart' // 计划 5 已有
    show userAttendedProvider;
```

> 假设计划 5 已导出 `userAttendedProvider.family<bool, String sessionId>`；若命名不同，以计划 5 实际名称为准并在此 Task Step 1 调整 import。

- [ ] **Step 2: 在 `build` 中插入评分按钮区块**

在 description 区域**之前**插入 `_RatingEntry(session: session)`，在同文件末尾新增：

```dart
class _RatingEntry extends ConsumerWidget {
  const _RatingEntry({required this.session});
  final Session session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 仅已结束场次才有评分入口
    if (session.status != SessionStatus.ended) {
      return const SizedBox.shrink();
    }

    final attendedAsync = ref.watch(userAttendedProvider(session.id));
    final myRatingAsync = ref.watch(myRatingProvider(session.id));

    return attendedAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (attended) {
        if (!attended) return const SizedBox.shrink();
        return myRatingAsync.when(
          loading: () => const SizedBox.shrink(),
          error: (_, __) => const SizedBox.shrink(),
          data: (rating) {
            if (rating != null) {
              // 已评分：仅展示，不二次进入
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    const Icon(Icons.star, size: 18, color: Colors.amber),
                    const SizedBox(width: 6),
                    Text('你已评分：${rating.score} 星'),
                    if (rating.comment != null) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '"${rating.comment!}"',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.grey),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: FilledButton.icon(
                icon: const Icon(Icons.star_outline),
                label: const Text('为本场评分'),
                onPressed: () async {
                  final ok = await showRatingDialog(
                    context,
                    sessionId: session.id,
                  );
                  if (ok) {
                    ref.invalidate(
                      hostAggregateRatingProvider(session.hostId),
                    );
                  }
                },
              ),
            );
          },
        );
      },
    );
  }
}
```

> 注：`Session` / `SessionStatus` 枚举由计划 3 提供；`session.hostId` 字段在计划 3 model 中已有。

- [ ] **Step 3: 验证分析**

```bash
cd mighty_rabbit
flutter analyze lib/features/session/presentation/session_detail_page.dart
```

Expected: `No issues found!`

- [ ] **Step 4: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/session/presentation/session_detail_page.dart
git commit -m "feat(session): show rating entry after ended+attended"
```

---

### Task 7: HostProfilePage 接入真实聚合评分

**Files:**
- Modify: `mighty_rabbit/lib/features/profile/presentation/host_profile_page.dart`

- [ ] **Step 1: 引入 provider**

在文件顶部增加：

```dart
import 'package:mighty_rabbit/features/rating/application/rating_providers.dart';
```

- [ ] **Step 2: 替换占位**

找到原先形如以下的占位段落：

```dart
// 原：占位
const Text('平均评分：暂无评分'),
```

替换为：

```dart
// 真实聚合评分（近 10 场加权平均）
Consumer(
  builder: (context, ref, _) {
    final async = ref.watch(hostAggregateRatingProvider(hostId));
    return async.when(
      loading: () => const Row(
        children: [
          Text('平均评分：'),
          SizedBox(
            width: 14, height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ],
      ),
      error: (_, __) => const Text('平均评分：加载失败'),
      data: (v) => v == null
          ? const Text('平均评分：暂无评分')
          : Row(
              children: [
                const Icon(Icons.star, size: 16, color: Colors.amber),
                const SizedBox(width: 4),
                Text(v.toStringAsFixed(1)),
              ],
            ),
    );
  },
),
```

> `hostId` 在 HostProfilePage 构造参数中已有（来自计划 4）。

- [ ] **Step 3: 验证分析**

```bash
cd mighty_rabbit
flutter analyze lib/features/profile
```

Expected: `No issues found!`

- [ ] **Step 4: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/profile/presentation/host_profile_page.dart
git commit -m "feat(profile): wire host aggregate rating to ui"
```

---

### Task 8: CommentModel + 单元测试

**Files:**
- Create: `mighty_rabbit/lib/features/comment/data/comment_model.dart`
- Create: `mighty_rabbit/test/features/comment/data/comment_model_test.dart`

- [ ] **Step 1: 先写测试**

创建 `mighty_rabbit/test/features/comment/data/comment_model_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/features/comment/data/comment_model.dart';

void main() {
  group('Comment', () {
    final row = <String, dynamic>{
      'id': 'c-1',
      'session_id': 's-1',
      'user_id': 'u-1',
      'parent_id': null,
      'content': 'hi',
      'created_at': '2026-06-15T10:00:00Z',
      'users': {'nickname': '读友', 'avatar_url': null},
    };

    test('fromMap parses nested user join', () {
      final c = Comment.fromMap(row);
      expect(c.id, 'c-1');
      expect(c.parentId, isNull);
      expect(c.authorNickname, '读友');
      expect(c.authorAvatarUrl, isNull);
    });

    test('fromMap tolerates missing user join (returns fallback nickname)', () {
      final r = Map<String, dynamic>.from(row)..remove('users');
      final c = Comment.fromMap(r);
      expect(c.authorNickname, '用户');
    });

    test('isReply reflects parent_id presence', () {
      final reply = Comment.fromMap({...row, 'parent_id': 'c-0'});
      expect(reply.isReply, isTrue);
      expect(Comment.fromMap(row).isReply, isFalse);
    });

    test('toInsertMap excludes id/createdAt/users', () {
      final c = Comment.fromMap(row);
      final payload = c.toInsertMap();
      expect(payload.containsKey('id'), isFalse);
      expect(payload.containsKey('created_at'), isFalse);
      expect(payload.containsKey('users'), isFalse);
      expect(payload['content'], 'hi');
    });
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

```bash
cd mighty_rabbit
flutter test test/features/comment/data/comment_model_test.dart
```

Expected: 编译失败，`Comment` 未定义。

- [ ] **Step 3: 实现 model**

创建 `mighty_rabbit/lib/features/comment/data/comment_model.dart`：

```dart
import 'package:meta/meta.dart';

/// 评论。一条记录对应 public.comments 一行；join 读出作者昵称/头像。
@immutable
class Comment {
  const Comment({
    required this.id,
    required this.sessionId,
    required this.userId,
    required this.parentId,
    required this.content,
    required this.createdAt,
    required this.authorNickname,
    required this.authorAvatarUrl,
  });

  factory Comment.fromMap(Map<String, dynamic> map) {
    final u = map['users'];
    String nickname = '用户';
    String? avatar;
    if (u is Map) {
      nickname = (u['nickname'] as String?) ?? '用户';
      avatar = u['avatar_url'] as String?;
    }
    return Comment(
      id: map['id'] as String,
      sessionId: map['session_id'] as String,
      userId: map['user_id'] as String,
      parentId: map['parent_id'] as String?,
      content: map['content'] as String,
      createdAt: DateTime.parse(map['created_at'] as String),
      authorNickname: nickname,
      authorAvatarUrl: avatar,
    );
  }

  final String id;
  final String sessionId;
  final String userId;
  final String? parentId;
  final String content;
  final DateTime createdAt;

  // 来自 users join，不随 insert 回写
  final String authorNickname;
  final String? authorAvatarUrl;

  bool get isReply => parentId != null;

  Map<String, dynamic> toInsertMap() {
    return {
      'session_id': sessionId,
      'user_id': userId,
      'parent_id': parentId,
      'content': content,
    };
  }
}
```

- [ ] **Step 4: 跑测试确认通过**

```bash
flutter test test/features/comment/data/comment_model_test.dart
```

Expected: `All tests passed!`

- [ ] **Step 5: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/comment/data/comment_model.dart \
        mighty_rabbit/test/features/comment/data/comment_model_test.dart
git commit -m "feat(comment): add comment model with user join"
```

---

### Task 9: CommentRepository + 测试

**Files:**
- Create: `mighty_rabbit/lib/features/comment/data/comment_repository.dart`
- Create: `mighty_rabbit/test/features/comment/data/comment_repository_test.dart`

- [ ] **Step 1: 先写测试**

创建 `mighty_rabbit/test/features/comment/data/comment_repository_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/features/comment/data/comment_repository.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockSupabaseClient extends Mock implements SupabaseClient {}
class _MockAuth extends Mock implements GoTrueClient {}

void main() {
  late _MockSupabaseClient client;
  late _MockAuth auth;
  late CommentRepository repo;

  setUp(() {
    client = _MockSupabaseClient();
    auth = _MockAuth();
    when(() => client.auth).thenReturn(auth);
    repo = CommentRepository(client: client);
  });

  test('add throws when user is not authenticated', () async {
    when(() => auth.currentUser).thenReturn(null);
    expect(
      () => repo.add(sessionId: 's-1', content: 'hi'),
      throwsStateError,
    );
  });

  test('add throws on empty content', () async {
    when(() => auth.currentUser).thenReturn(_StubUser('u-1'));
    expect(
      () => repo.add(sessionId: 's-1', content: '   '),
      throwsArgumentError,
    );
  });

  test('add throws when content exceeds 1000 chars', () async {
    when(() => auth.currentUser).thenReturn(_StubUser('u-1'));
    expect(
      () => repo.add(sessionId: 's-1', content: 'a' * 1001),
      throwsArgumentError,
    );
  });
}

class _StubUser extends Fake implements User {
  _StubUser(this.id);
  @override
  final String id;
}
```

- [ ] **Step 2: 跑测试确认失败**

```bash
flutter test test/features/comment/data/comment_repository_test.dart
```

Expected: 编译失败。

- [ ] **Step 3: 实现 repository**

创建 `mighty_rabbit/lib/features/comment/data/comment_repository.dart`：

```dart
import 'package:mighty_rabbit/features/comment/data/comment_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// 评论仓储。唯一能接触 supabase.from('comments') 的地方。
class CommentRepository {
  CommentRepository({required SupabaseClient client}) : _client = client;

  final SupabaseClient _client;

  /// 列出某场次所有评论（含 parent_id），按 created_at asc；join users。
  Future<List<Comment>> list(String sessionId) async {
    final rows = await _client
        .from('comments')
        .select('*, users:user_id ( nickname, avatar_url )')
        .eq('session_id', sessionId)
        .order('created_at', ascending: true);
    return (rows as List)
        .cast<Map<String, dynamic>>()
        .map(Comment.fromMap)
        .toList();
  }

  /// 发送评论。parentId 为 null 即一级评论。
  Future<Comment> add({
    required String sessionId,
    required String content,
    String? parentId,
  }) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('content must be non-empty');
    }
    if (trimmed.characters.length > 1000) {
      throw ArgumentError('content must be <= 1000 chars');
    }
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('must be signed in to comment');
    }
    final row = await _client
        .from('comments')
        .insert({
          'session_id': sessionId,
          'user_id': user.id,
          'parent_id': parentId,
          'content': trimmed,
        })
        .select('*, users:user_id ( nickname, avatar_url )')
        .single();
    return Comment.fromMap(row);
  }

  /// 删除一条评论；RLS 已限定只能删自己的。
  Future<void> delete(String commentId) async {
    await _client.from('comments').delete().eq('id', commentId);
  }
}
```

- [ ] **Step 4: 跑测试确认通过**

```bash
flutter test test/features/comment/data/comment_repository_test.dart
```

Expected: `All tests passed!`

- [ ] **Step 5: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/comment/data/comment_repository.dart \
        mighty_rabbit/test/features/comment/data/comment_repository_test.dart
git commit -m "feat(comment): add repository with list/add/delete"
```

---

### Task 10: Comment Providers

**Files:**
- Create: `mighty_rabbit/lib/features/comment/application/comment_providers.dart`

- [ ] **Step 1: 实现 providers**

创建 `mighty_rabbit/lib/features/comment/application/comment_providers.dart`：

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';
import 'package:mighty_rabbit/features/comment/data/comment_model.dart';
import 'package:mighty_rabbit/features/comment/data/comment_repository.dart';

final commentRepositoryProvider = Provider<CommentRepository>((ref) {
  return CommentRepository(client: supabase);
});

/// 某场次的评论列表（扁平、按时间正序）。
final commentsForSessionProvider =
    FutureProvider.family<List<Comment>, String>((ref, sessionId) async {
  final repo = ref.watch(commentRepositoryProvider);
  return repo.list(sessionId);
});
```

- [ ] **Step 2: 验证分析**

```bash
cd mighty_rabbit
flutter analyze lib/features/comment
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/comment/application/comment_providers.dart
git commit -m "feat(comment): add riverpod providers"
```

---

### Task 11: CommentComposer widget

**Files:**
- Create: `mighty_rabbit/lib/features/comment/presentation/widgets/comment_composer.dart`
- Create: `mighty_rabbit/test/features/comment/presentation/widgets/comment_composer_test.dart`

- [ ] **Step 1: 写 widget 测试**

创建 `mighty_rabbit/test/features/comment/presentation/widgets/comment_composer_test.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/features/comment/presentation/widgets/comment_composer.dart';

void main() {
  testWidgets('shows sign-in hint when replyTo is null and onSend is null',
      (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: CommentComposer(onSend: null)),
        ),
      ),
    );
    expect(find.text('登录后参与讨论'), findsOneWidget);
  });

  testWidgets('shows reply banner when replyTo is provided', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: CommentComposer(
              replyToNickname: '小明',
              onSend: (_) async {},
              onCancelReply: () {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('回复 @小明'), findsOneWidget);
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

```bash
flutter test test/features/comment/presentation/widgets/comment_composer_test.dart
```

Expected: 编译失败。

- [ ] **Step 3: 实现 composer**

创建 `mighty_rabbit/lib/features/comment/presentation/widgets/comment_composer.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

  /// 提交回调；返回 Future，期间 composer 禁用输入。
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

    // 未登录
    if (widget.onSend == null) {
      return SafeArea(
        top: false,
        child: Container(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + insets),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: Colors.grey.shade300)),
          ),
          child: const Text('登录后参与讨论'),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Container(
        padding: EdgeInsets.fromLTRB(12, 8, 12, 8 + insets),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: Colors.grey.shade300)),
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
```

- [ ] **Step 4: 跑测试确认通过**

```bash
flutter test test/features/comment/presentation/widgets/comment_composer_test.dart
```

Expected: `All tests passed!`

- [ ] **Step 5: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/comment/presentation/widgets/comment_composer.dart \
        mighty_rabbit/test/features/comment/presentation/widgets/comment_composer_test.dart
git commit -m "feat(comment): add sticky composer widget"
```

---

### Task 12: CommentList widget（单层嵌套）

**Files:**
- Create: `mighty_rabbit/lib/features/comment/presentation/widgets/comment_list.dart`
- Create: `mighty_rabbit/test/features/comment/presentation/widgets/comment_list_test.dart`

- [ ] **Step 1: 写 widget 测试**

创建 `mighty_rabbit/test/features/comment/presentation/widgets/comment_list_test.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/features/comment/data/comment_model.dart';
import 'package:mighty_rabbit/features/comment/presentation/widgets/comment_list.dart';

Comment _c(String id, {String? parentId, String content = 'hi'}) => Comment(
      id: id,
      sessionId: 's-1',
      userId: 'u-$id',
      parentId: parentId,
      content: content,
      createdAt: DateTime.now(),
      authorNickname: 'nick-$id',
      authorAvatarUrl: null,
    );

void main() {
  testWidgets('renders top-level + reply grouped together', (tester) async {
    final list = [
      _c('1'),
      _c('2', parentId: '1', content: 'reply'),
      _c('3'),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CommentList(
            comments: list,
            currentUserId: 'u-x',
            onReply: (_) {},
            onDelete: (_) async {},
          ),
        ),
      ),
    );
    expect(find.text('nick-1'), findsOneWidget);
    expect(find.text('nick-2'), findsOneWidget);
    expect(find.text('nick-3'), findsOneWidget);
    expect(find.text('reply'), findsOneWidget);
  });

  testWidgets('empty state shown when no comments', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CommentList(
            comments: const [],
            currentUserId: null,
            onReply: (_) {},
            onDelete: (_) async {},
          ),
        ),
      ),
    );
    expect(find.textContaining('还没有评论'), findsOneWidget);
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

```bash
flutter test test/features/comment/presentation/widgets/comment_list_test.dart
```

Expected: 编译失败。

- [ ] **Step 3: 实现 CommentList**

创建 `mighty_rabbit/lib/features/comment/presentation/widgets/comment_list.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:mighty_rabbit/features/comment/data/comment_model.dart';

/// 单层嵌套评论列表。输入是一段**扁平**按时间正序的评论（含 parent_id）。
///
/// 展示规则：
/// - parent_id == null 为一级卡片；
/// - 其余按父 id 聚拢到父下方，缩进显示；
/// - 仅支持一层：父必须是一级评论（repository 不限制，但界面不再深入）。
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

    // 一级分组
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
              onReply: () => onReply(parent), // 单层：回复仍落在父级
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
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(width: 8),
                      Text(
                        _relativeTime(comment.createdAt),
                        style: const TextStyle(fontSize: 12, color: Colors.grey),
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
```

- [ ] **Step 4: 跑测试确认通过**

```bash
flutter test test/features/comment/presentation/widgets/comment_list_test.dart
```

Expected: `All tests passed!`

- [ ] **Step 5: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/comment/presentation/widgets/comment_list.dart \
        mighty_rabbit/test/features/comment/presentation/widgets/comment_list_test.dart
git commit -m "feat(comment): add list widget with single-level replies"
```

---

### Task 13: SessionDetailPage 集成评论区

**Files:**
- Modify: `mighty_rabbit/lib/features/session/presentation/session_detail_page.dart`

- [ ] **Step 1: 引入依赖**

在 session_detail_page.dart 顶部新增：

```dart
import 'package:mighty_rabbit/features/comment/application/comment_providers.dart';
import 'package:mighty_rabbit/features/comment/data/comment_model.dart';
import 'package:mighty_rabbit/features/comment/presentation/widgets/comment_composer.dart';
import 'package:mighty_rabbit/features/comment/presentation/widgets/comment_list.dart';
```

- [ ] **Step 2: 页面内嵌入评论区**

将页面骨架调整为：

```dart
// 主视图返回结构示意
return Scaffold(
  appBar: AppBar(title: Text(session.bookTitle)),
  body: Column(
    children: [
      Expanded(
        child: ListView(
          children: [
            // ... 计划 3/5 已有区块（封面、主题、时间、预约按钮等）
            _RatingEntry(session: session),
            _DescriptionSection(session: session), // 已有
            const Divider(height: 24),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text('讨论区',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
            _CommentsSection(
              sessionId: session.id,
              onReplyChanged: (c) => _replyTarget.value = c,
            ),
          ],
        ),
      ),
      _ComposerBar(
        sessionId: session.id,
        replyTarget: _replyTarget,
      ),
    ],
  ),
);
```

> `_replyTarget` 为 `State` 里的 `ValueNotifier<Comment?>`；在 `initState` 初始化，在 `dispose` 释放。若当前文件为 `ConsumerStatefulWidget` 则直接加；若当前是 `ConsumerWidget`，改造为 `ConsumerStatefulWidget` 以容纳回复态。

- [ ] **Step 3: 新增辅助 widget**

在同文件末尾追加：

```dart
class _CommentsSection extends ConsumerWidget {
  const _CommentsSection({
    required this.sessionId,
    required this.onReplyChanged,
  });

  final String sessionId;
  final ValueChanged<Comment> onReplyChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(commentsForSessionProvider(sessionId));
    final currentUid = ref.watch(
      ratingRepositoryProvider, // 复用同 client；或从计划 2 的 currentUserProvider 读
    );
    // 注：更干净的方式是引入计划 2 的 currentUserProvider 直接拿 uid；此处示意。
    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Text('评论加载失败：$e'),
      ),
      data: (list) => CommentList(
        comments: list,
        currentUserId: ref.read(
          // 从计划 2 的 authStateChanges 派生；这里直接拿 supabase 单例上的 currentUser
          Provider<String?>((_) => null),
        ),
        onReply: onReplyChanged,
        onDelete: (c) async {
          await ref.read(commentRepositoryProvider).delete(c.id);
          ref.invalidate(commentsForSessionProvider(sessionId));
        },
      ),
    );
  }
}

class _ComposerBar extends ConsumerWidget {
  const _ComposerBar({
    required this.sessionId,
    required this.replyTarget,
  });

  final String sessionId;
  final ValueNotifier<Comment?> replyTarget;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ValueListenableBuilder<Comment?>(
      valueListenable: replyTarget,
      builder: (context, replyTo, _) {
        final repo = ref.watch(commentRepositoryProvider);
        final signedIn = supabase.auth.currentUser != null;
        return CommentComposer(
          replyToNickname: replyTo?.authorNickname,
          onCancelReply: () => replyTarget.value = null,
          onSend: signedIn
              ? (text) async {
                  await repo.add(
                    sessionId: sessionId,
                    content: text,
                    parentId: replyTo?.parentId ?? replyTo?.id,
                  );
                  replyTarget.value = null;
                  ref.invalidate(commentsForSessionProvider(sessionId));
                }
              : null,
        );
      },
    );
  }
}
```

> 注：`currentUserId` 的来源依计划 2 的 `currentUserProvider` 实际签名调整；若 `currentUserProvider` 返回 `AsyncValue<User?>`，需 `ref.watch(currentUserProvider).valueOrNull?.id`。本 Task 的 Step 3 接入时一并替换示意 Provider。

- [ ] **Step 4: 验证分析 + 已有 widget 测试**

```bash
cd mighty_rabbit
flutter analyze lib/features/session
flutter test test/features
```

Expected: `No issues found!`；所有单元/widget 测试通过。

- [ ] **Step 5: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/session/presentation/session_detail_page.dart
git commit -m "feat(session): embed comments section and composer in detail page"
```

---

### Task 14: Integration Test — 评分 + 评论端到端

**Files:**
- Create: `mighty_rabbit/integration_test/rating_comment_flow_test.dart`

- [ ] **Step 1: 准备本地 Supabase 种子**

运行：

```bash
cd /Users/neil/Documents/projects/personal/demo-01
supabase db reset --local
supabase start
```

记下本地 `anon key` 与 `SUPABASE_URL`。

- [ ] **Step 2: 写集成测试**

创建 `mighty_rabbit/integration_test/rating_comment_flow_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';
import 'package:mighty_rabbit/features/comment/data/comment_repository.dart';
import 'package:mighty_rabbit/features/rating/data/rating_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late String sessionId;
  late String hostId;
  late String audienceId;

  setUpAll(() async {
    await initSupabase(
      url: const String.fromEnvironment('SUPABASE_URL'),
      anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
    );
  });

  test('A 发场次 → B 参加 → 结束 → B 评分 → A 的聚合评分可见', () async {
    // 1) Host A 注册（邮箱 OTP 省略，此处直接用 signUp 模拟）
    final a = await supabase.auth.signUp(
      email: 'host-${DateTime.now().microsecondsSinceEpoch}@test.local',
      password: 'Password123!',
    );
    hostId = a.user!.id;

    // 2) 创建一场次，start_at 已过
    final sessionRow = await supabase.from('sessions').insert({
      'host_id': hostId,
      'book_title': '测试书',
      'topic': '测试主题',
      'start_at': DateTime.now().subtract(const Duration(hours: 2))
          .toIso8601String(),
      'duration_min': 60,
      'external_url': 'https://meet.example.com/test',
      'category': '小说',
    }).select().single();
    sessionId = sessionRow['id'] as String;

    // 3) Audience B 注册 + attended
    await supabase.auth.signOut();
    final b = await supabase.auth.signUp(
      email: 'aud-${DateTime.now().microsecondsSinceEpoch}@test.local',
      password: 'Password123!',
    );
    audienceId = b.user!.id;
    await supabase.from('attendances').insert({
      'session_id': sessionId,
      'user_id': audienceId,
    });

    // 4) 管理员（anon 无法改 status，用服务端 service_role 或手动绕过）：
    //    测试时通过直接连 service_role client 改 status。
    //    这里用 rpc 或独立 client；示意用一条 SQL-like 路径：
    await _setSessionEnded(sessionId);

    // 5) B 提交评分
    final ratingRepo = RatingRepository(client: supabase);
    final r = await ratingRepo.submit(
      sessionId: sessionId,
      score: 5,
      comment: '赞',
    );
    expect(r.score, 5);

    // 6) B 发评论 + 回复
    final commentRepo = CommentRepository(client: supabase);
    final parent = await commentRepo.add(sessionId: sessionId, content: '这场很棒');
    final reply = await commentRepo.add(
      sessionId: sessionId,
      content: '+1',
      parentId: parent.id,
    );
    final list = await commentRepo.list(sessionId);
    expect(list.map((c) => c.id), containsAll([parent.id, reply.id]));

    // 7) 主讲人 A 的聚合评分应存在且 == 5.0
    final avg = await ratingRepo.hostAggregateRating(hostId);
    expect(avg, isNotNull);
    expect(avg, closeTo(5.0, 0.01));
  });
}

/// 通过 service_role 覆盖 status；仅集成测试使用。
Future<void> _setSessionEnded(String sessionId) async {
  final serviceUrl = const String.fromEnvironment('SUPABASE_URL');
  final serviceKey = const String.fromEnvironment('SUPABASE_SERVICE_ROLE_KEY');
  final admin = SupabaseClient(serviceUrl, serviceKey);
  await admin.from('sessions').update({'status': 'ended'}).eq('id', sessionId);
}
```

- [ ] **Step 3: 跑集成测试**

```bash
cd mighty_rabbit
flutter test integration_test/rating_comment_flow_test.dart \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=SUPABASE_ANON_KEY=<anon key> \
  --dart-define=SUPABASE_SERVICE_ROLE_KEY=<service_role key>
```

Expected: `All tests passed!`

- [ ] **Step 4: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/integration_test/rating_comment_flow_test.dart
git commit -m "test: add rating+comment end-to-end integration flow"
```

---

## Verification（评分 + 评论 验收）

本计划全部任务完成后，以下应同时成立：

### 功能性验收

- [ ] `flutter analyze` 在 `mighty_rabbit/` 下无警告或错误
- [ ] `flutter test` 全绿：rating_model、rating_repository、rating_dialog、comment_model、comment_repository、comment_composer、comment_list 全部通过
- [ ] `supabase db reset --local` 从零起能应用所有 migration，含 `get_host_rating`
- [ ] `supabase db execute --local --query "select public.get_host_rating('<某真实 host uuid>'::uuid);"` 返回合理 numeric 或 null
- [ ] 集成测试 `rating_comment_flow_test.dart` 通过：A 发场次 → B attended → status 改 ended → B 评分 + 评论 → A 聚合评分 = 5.0
- [ ] 已登录用户冷启动 SessionDetailPage（status=ended 且 attended 且未评分）→ 看到"为本场评分"按钮；未登录则底部显示"登录后参与讨论"
- [ ] 评分提交后 → "为本场评分"按钮消失，替换为"你已评分：X 星 + 短评"
- [ ] HostProfilePage 在该主讲人有评分时显示 `★ 数值`；没有时回落"暂无评分"

### 结构性验收

- [ ] 所有 `supabase.from('ratings').*` 仅出现在 `rating_repository.dart`
- [ ] 所有 `supabase.from('comments').*` 仅出现在 `comment_repository.dart`
- [ ] `supabase.rpc('get_host_rating', ...)` 仅出现在 `rating_repository.dart`
- [ ] 每个 Task 至少一个 commit，commit 信息规范（`feat(rating):` / `feat(comment):` / `feat(db):` / `test:`）
- [ ] Riverpod 只在 UI 层 `ref.watch` / `ref.read`；model 层无 Flutter 依赖

### 手测清单

1. A 发一场 → B attended → 管理工具把 status 置 ended → B 进详情页 → 点"为本场评分" → 给 4 星 + 短评 → 提交成功 → 按钮消失
2. B 进讨论区 → 底部输入栏发一条 → 列表刷新能看到自己的评论
3. B 点自己那条评论 → 变为"回复 @自己"态 → 发出 → 以缩进展示在父下方
4. B 长按自己一级评论 → 弹"删除？" → 确认 → 评论消失；长按别人的评论 → 不弹框
5. 退到 A 的 HostProfilePage → 刷新 → 展示 `★ 4.0`（来自近 10 场加权平均）
6. 切换未登录用户进同一场次 → 看不到"为本场评分"（已结束但没 attended）+ 底部评论栏显示"登录后参与讨论"

---

## 本计划明确不做（推到后续计划）

- ❌ 评论 @mention、图片附件、富文本、表情（MVP 纯文本）
- ❌ 评论实时刷新（Supabase Realtime 订阅）
- ❌ 评论点赞 / 踩
- ❌ 多级嵌套回复（MVP 锁定单层）
- ❌ 评分时间窗口（24h）的服务端硬约束
- ❌ 评分修改的二次入口（数据层支持 upsert，UI 不提供）
- ❌ 举报 / 敏感词过滤 / 管理员删他人评论（计划 8 合规）
- ❌ 评论分页（MVP 一次拉全；数据量变大后再分页）
- ❌ 场次平均分展示（只在主讲人维度聚合；场次详情不做直方图）
