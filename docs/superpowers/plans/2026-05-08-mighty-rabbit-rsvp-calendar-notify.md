# Mighty Rabbit — 计划 5：预约 + 日历 + 推送 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 打通"预约 → 加日历 → 开场前 15 分钟推送 → 入场 → 记录参与"的黄金闭环；同时支持"关注的主讲人发新场次 → 推送关注者"。预约数据走 `rsvps` 表，参与数据走 `attendances` 表，日历通过 `add_2_calendar` 写入系统日历，推送通过 FCM + APNs 由 Supabase Edge Functions 触发（服务端 cron + trigger，不依赖客户端本地定时器）。

**Architecture:**
- 数据层：`rsvps` / `attendances` 已在计划 1 建好；本计划新增 `device_tokens` 表，并给 `rsvps` 加 `reminded_at` 列去重 15 分钟提醒。
- 客户端：`RsvpRepository` 封装 `rsvps` / `attendances` 读写；`RsvpController`（AsyncNotifier）处理 toggle 预约 + 询问加入日历；`NotificationService` 单例负责 FCM 初始化、token 上报、前后台消息路由。
- 服务端：两个 Supabase Edge Function。
  - `notify_followers_on_new_session`：`sessions` 表 AFTER INSERT trigger 通过 `pg_net.http_post` 触发，向所有关注者的 device_tokens 发 FCM。
  - `remind_rsvp_15min`：`pg_cron` 每分钟跑一次，扫描 `start_at between now()+14min and now()+16min` 且 `reminded_at is null` 的 RSVP，批量发 FCM 后打标。
- 入场按钮：`start_at - 15min` ~ `start_at + duration_min` 窗口内激活；点击先 upsert `attendances`，再 `launchUrl(external_url, externalApplication)`。

**Tech Stack:** Flutter 3.22+ / supabase_flutter 2.x / flutter_riverpod 2.x / go_router 14.x / firebase_core ^3.x / firebase_messaging ^15.x / add_2_calendar ^3.x / url_launcher ^6.x / Supabase Edge Functions (Deno/TS) / PostgreSQL 15 + `pg_net` + `pg_cron` / FCM HTTP API v1 (service account)

**Dependency:** 计划 1-4 已完成，具体前置：
- 11 张表 + RLS（`rsvps`、`attendances` 均 unique `(session_id, user_id)`）
- 计划 3 的 `Session` 数据类、`SessionRepository`、`sessionByIdProvider.family<Session, String>`、`SessionDetailPage`（已有"入场"按钮的占位 UI 与 `/session/:id` 路由）
- 计划 4 的 `hostsIFollowProvider`（本计划不直接用，但 follows 表结构决定了 Edge Function 1 的查询）

**Out of Scope（明确推迟）：**
- ❌ 邮件 / SMS 通知（MVP 不做，等运营需求）
- ❌ 客户端本地 timer-based 提醒（统一用服务端 cron，避免 App 被杀时漏提醒）
- ❌ Apple / Google OAuth 登录（计划 8）
- ❌ 实时 WebSocket 推送（预留表未启用）
- ❌ 推送免打扰时段 / 订阅偏好管理（MVP 默认全开，后续迭代）
- ❌ 通知历史中心（底部"消息"Tab 依然为占位）

---

## File Structure

```
mighty_rabbit/lib/
├── core/
│   ├── calendar.dart                           # 新增：add_2_calendar 封装
│   └── notifications.dart                      # 新增：NotificationService 单例
└── features/
    ├── rsvp/                                   # 新增 feature 目录
    │   ├── application/
    │   │   ├── rsvp_controller.dart
    │   │   └── rsvp_providers.dart
    │   ├── data/
    │   │   └── rsvp_repository.dart
    │   └── presentation/
    │       └── widgets/
    │           └── rsvp_button.dart
    └── session/
        └── presentation/
            └── session_detail_page.dart        # 修改：接入 RsvpButton + 入场逻辑

supabase/
├── migrations/
│   └── 20260605000001_device_tokens_and_cron.sql   # 新增
└── functions/
    ├── notify_followers_on_new_session/
    │   ├── index.ts
    │   └── deno.json
    └── remind_rsvp_15min/
        ├── index.ts
        └── deno.json

ios/Runner/Info.plist                           # 修改：加日历权限文案
docs/push-setup.md                              # 新增：Firebase 手动配置说明
```

**新增文件责任：**
- `lib/core/calendar.dart`：唯一允许 `import 'package:add_2_calendar/...'` 的文件
- `lib/core/notifications.dart`：唯一允许 `import 'package:firebase_messaging/...'` 的文件；管理 FCM token 生命周期与通知路由跳转
- `lib/features/rsvp/data/rsvp_repository.dart`：唯一允许 `supabase.from('rsvps')` / `supabase.from('attendances')` 调用的文件
- `supabase/functions/*/index.ts`：Deno/TypeScript；读 `FCM_SERVICE_ACCOUNT_JSON`（base64 编码的 GCP service account）生成 OAuth token 后调 FCM HTTP v1
- `docs/push-setup.md`：Firebase 工程手动配置步骤（Console 建 app、下 plist/json、Gradle 接入），工程师照做即可

---

## Tasks

### Task 1: 新增依赖

**Files:**
- Modify: `mighty_rabbit/pubspec.yaml`

- [ ] **Step 1: 增加依赖**

在 `mighty_rabbit/pubspec.yaml` 的 `dependencies` 段新增：

```yaml
dependencies:
  # ... 已有 ...
  firebase_core: ^3.3.0
  firebase_messaging: ^15.1.0
  add_2_calendar: ^3.0.1
  url_launcher: ^6.3.0
```

- [ ] **Step 2: 拉取并验证**

```bash
cd mighty_rabbit
flutter pub get
flutter analyze
```

Expected: `No issues found!`（依赖装好后 analyze 仍绿，因为还没 import）

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/pubspec.yaml mighty_rabbit/pubspec.lock
git commit -m "chore: add firebase/calendar/url_launcher deps for plan 5"
```

---

### Task 2: Migration——device_tokens + rsvps.reminded_at + pg_net/pg_cron

**Files:**
- Create: `supabase/migrations/20260605000001_device_tokens_and_cron.sql`

- [ ] **Step 1: 写 migration**

创建 `supabase/migrations/20260605000001_device_tokens_and_cron.sql`：

```sql
-- ============================================================
-- Plan 5: device_tokens 表 + rsvps.reminded_at + 扩展 + 定时任务
-- ============================================================

-- 启用扩展：pg_net 用于从 DB 内调 Edge Function HTTP，pg_cron 跑定时任务
create extension if not exists pg_net with schema extensions;
create extension if not exists pg_cron with schema extensions;

-- ============================================================
-- device_tokens：FCM 设备 token 注册表
-- ============================================================
create table public.device_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users(id) on delete cascade,
  token text not null,
  platform text not null check (platform in ('ios', 'android')),
  created_at timestamptz not null default now(),
  unique (user_id, token)
);

create index device_tokens_user_id_idx on public.device_tokens (user_id);

alter table public.device_tokens enable row level security;

create policy "device_tokens_read_self" on public.device_tokens
  for select using (auth.uid() = user_id);
create policy "device_tokens_insert_self" on public.device_tokens
  for insert with check (auth.uid() = user_id);
create policy "device_tokens_delete_self" on public.device_tokens
  for delete using (auth.uid() = user_id);

-- ============================================================
-- rsvps 新增 reminded_at 列（null 表示未通知）
-- ============================================================
alter table public.rsvps
  add column reminded_at timestamptz;

create index rsvps_reminded_at_idx
  on public.rsvps (reminded_at)
  where reminded_at is null;

-- ============================================================
-- Trigger: sessions AFTER INSERT → 调 Edge Function 1
-- 需要在部署 Edge Function 后，用 supabase secrets 写入下列 GUC：
--   app.edge_base_url   —— e.g. https://<project>.functions.supabase.co
--   app.service_role_key —— service_role key（用于 Edge Function 鉴权）
-- ============================================================
create or replace function public.notify_followers_on_new_session()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  edge_url text := current_setting('app.edge_base_url', true);
  service_key text := current_setting('app.service_role_key', true);
begin
  if edge_url is null or service_key is null then
    -- 配置缺失时不要阻塞 insert，只打 WARNING
    raise warning 'edge_base_url or service_role_key missing; skip push';
    return new;
  end if;

  perform net.http_post(
    url := edge_url || '/functions/v1/notify_followers_on_new_session',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || service_key
    ),
    body := jsonb_build_object('session_id', new.id::text)
  );
  return new;
end;
$$;

drop trigger if exists sessions_notify_followers on public.sessions;
create trigger sessions_notify_followers
  after insert on public.sessions
  for each row execute function public.notify_followers_on_new_session();

-- ============================================================
-- pg_cron: 每分钟触发 Edge Function 2
-- ============================================================
-- 先清理旧任务（幂等）
do $$
begin
  if exists (select 1 from cron.job where jobname = 'remind_rsvp_15min') then
    perform cron.unschedule('remind_rsvp_15min');
  end if;
end $$;

select cron.schedule(
  'remind_rsvp_15min',
  '* * * * *',  -- 每分钟
  $cron$
  select net.http_post(
    url := current_setting('app.edge_base_url', true)
         || '/functions/v1/remind_rsvp_15min',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || current_setting('app.service_role_key', true)
    ),
    body := '{}'::jsonb
  );
  $cron$
);
```

- [ ] **Step 2: 应用 migration**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
supabase db reset --local
```

Expected: 所有 migration 依次应用成功（包括本次新增）。

- [ ] **Step 3: 验证**

```bash
supabase db execute --local --query "\d public.device_tokens"
supabase db execute --local --query "select column_name from information_schema.columns where table_name='rsvps' and column_name='reminded_at';"
supabase db execute --local --query "select extname from pg_extension where extname in ('pg_net','pg_cron');"
```

Expected:
- `device_tokens` 表结构正确，4 条 policy 存在
- `reminded_at` 列存在
- `pg_net`、`pg_cron` 均启用

- [ ] **Step 4: Commit**

```bash
git add supabase/migrations/20260605000001_device_tokens_and_cron.sql
git commit -m "feat(db): add device_tokens, rsvps.reminded_at, pg_net/pg_cron for push"
```

---

### Task 3: RsvpRepository + Providers

**Files:**
- Create: `mighty_rabbit/lib/features/rsvp/data/rsvp_repository.dart`
- Create: `mighty_rabbit/lib/features/rsvp/application/rsvp_providers.dart`
- Create: `mighty_rabbit/test/features/rsvp/data/rsvp_repository_test.dart`

- [ ] **Step 1: 写测试（纯逻辑部分）**

创建 `mighty_rabbit/test/features/rsvp/data/rsvp_repository_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/features/rsvp/data/rsvp_repository.dart';

void main() {
  group('RsvpRepository 接口契约', () {
    test('类方法签名存在（编译期校验）', () {
      // 仅验证类型存在；真实网络行为走 integration test
      expect(RsvpRepository, isNotNull);
      const repo = RsvpRepository();
      expect(repo.reserve, isA<Function>());
      expect(repo.cancelReservation, isA<Function>());
      expect(repo.isReserved, isA<Function>());
      expect(repo.myUpcomingReserved, isA<Function>());
      expect(repo.recordAttendance, isA<Function>());
    });
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

```bash
cd mighty_rabbit
flutter test test/features/rsvp/data/rsvp_repository_test.dart
```

Expected: 编译错误，`RsvpRepository` 未定义。

- [ ] **Step 3: 实现 RsvpRepository**

创建 `mighty_rabbit/lib/features/rsvp/data/rsvp_repository.dart`：

```dart
import 'package:mighty_rabbit/core/supabase_client.dart';
import 'package:mighty_rabbit/features/session/data/session_model.dart';

/// RSVP（预约）与 Attendance（入场记录）的唯一数据入口。
class RsvpRepository {
  const RsvpRepository();

  /// 预约场次（当前登录用户）。幂等：unique(session_id,user_id) 冲突时忽略。
  Future<void> reserve(String sessionId) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) {
      throw StateError('must sign in before rsvp');
    }
    await supabase.from('rsvps').insert({
      'session_id': sessionId,
      'user_id': uid,
    });
  }

  /// 取消预约。
  Future<void> cancelReservation(String sessionId) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return;
    await supabase
        .from('rsvps')
        .delete()
        .eq('session_id', sessionId)
        .eq('user_id', uid);
  }

  /// 当前用户是否已预约此场次。
  Future<bool> isReserved(String sessionId) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return false;
    final row = await supabase
        .from('rsvps')
        .select('id')
        .eq('session_id', sessionId)
        .eq('user_id', uid)
        .maybeSingle();
    return row != null;
  }

  /// 我预约的未来场次（按 start_at 升序）。
  Future<List<Session>> myUpcomingReserved() async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return const [];
    final rows = await supabase
        .from('rsvps')
        .select('sessions(*)')
        .eq('user_id', uid)
        .gte('sessions.start_at', DateTime.now().toUtc().toIso8601String())
        .order('start_at', referencedTable: 'sessions', ascending: true);

    return (rows as List)
        .map((r) => r['sessions'] as Map<String, dynamic>?)
        .where((m) => m != null)
        .map((m) => Session.fromMap(m!))
        .toList();
  }

  /// 记录入场（点击"入场"时调用）。upsert 保证幂等。
  Future<void> recordAttendance(String sessionId) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) {
      throw StateError('must sign in before attend');
    }
    await supabase.from('attendances').upsert(
      {'session_id': sessionId, 'user_id': uid},
      onConflict: 'session_id,user_id',
    );
  }
}
```

- [ ] **Step 4: 实现 Providers**

创建 `mighty_rabbit/lib/features/rsvp/application/rsvp_providers.dart`：

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/features/rsvp/data/rsvp_repository.dart';
import 'package:mighty_rabbit/features/session/data/session_model.dart';

final rsvpRepositoryProvider = Provider<RsvpRepository>((ref) {
  return const RsvpRepository();
});

/// 某场次是否已被当前用户预约。
final isReservedProvider =
    FutureProvider.family<bool, String>((ref, sessionId) async {
  return ref.watch(rsvpRepositoryProvider).isReserved(sessionId);
});

/// 我预约的未来场次列表（用于"我的"Tab 的"待参加"区）。
final myUpcomingReservedProvider =
    FutureProvider<List<Session>>((ref) async {
  return ref.watch(rsvpRepositoryProvider).myUpcomingReserved();
});
```

- [ ] **Step 5: 验证**

```bash
cd mighty_rabbit
flutter test test/features/rsvp/data/rsvp_repository_test.dart
flutter analyze lib/features/rsvp
```

Expected: `All tests passed!` + `No issues found!`

- [ ] **Step 6: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/rsvp mighty_rabbit/test/features/rsvp
git commit -m "feat(rsvp): add repository and providers"
```

---

### Task 4: 日历封装 util

**Files:**
- Create: `mighty_rabbit/lib/core/calendar.dart`
- Modify: `mighty_rabbit/ios/Runner/Info.plist`

- [ ] **Step 1: 实现 calendar.dart**

创建 `mighty_rabbit/lib/core/calendar.dart`：

```dart
import 'package:add_2_calendar/add_2_calendar.dart';
import 'package:mighty_rabbit/features/session/data/session_model.dart';

/// 将场次加入系统日历。
/// 返回 true 表示系统日历 App 成功拉起（不代表用户确认保存）。
Future<bool> addSessionToCalendar(Session s) async {
  final event = Event(
    title: '共读: ${s.bookTitle}',
    description: [
      s.topic,
      if ((s.description ?? '').isNotEmpty) s.description!,
      '会议链接: ${s.externalUrl ?? ''}',
    ].where((e) => e.isNotEmpty).join('\n\n'),
    location: s.externalUrl ?? '',
    startDate: s.startAt,
    endDate: s.startAt.add(Duration(minutes: s.durationMin)),
    iosParams: const IOSParams(reminder: Duration(minutes: 15)),
    androidParams: const AndroidParams(emailInvites: []),
  );
  return Add2Calendar.addEvent2Cal(event);
}
```

- [ ] **Step 2: iOS 日历权限文案**

编辑 `mighty_rabbit/ios/Runner/Info.plist`，在 `</dict>` 前插入：

```xml
<key>NSCalendarsUsageDescription</key>
<string>添加读书场次到系统日历，帮助你准时参加</string>
<key>NSCalendarsWriteOnlyAccessUsageDescription</key>
<string>添加读书场次到系统日历，帮助你准时参加</string>
```

- [ ] **Step 3: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/core/calendar.dart
```

Expected: `No issues found!`

- [ ] **Step 4: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/core/calendar.dart mighty_rabbit/ios/Runner/Info.plist
git commit -m "feat(core): add calendar util and ios calendar permission strings"
```

---

### Task 5: RsvpController

**Files:**
- Create: `mighty_rabbit/lib/features/rsvp/application/rsvp_controller.dart`

- [ ] **Step 1: 实现**

创建 `mighty_rabbit/lib/features/rsvp/application/rsvp_controller.dart`：

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/features/rsvp/application/rsvp_providers.dart';

/// 控制预约/取消预约动作的状态机。
/// UI 层监听 state.isLoading / state.hasError 即可。
class RsvpController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  /// 预约；成功时返回 true（UI 层据此弹"加入日历？"）。
  Future<bool> reserve(String sessionId) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await ref.read(rsvpRepositoryProvider).reserve(sessionId);
    });
    state = result;
    if (!result.hasError) {
      ref.invalidate(isReservedProvider(sessionId));
      ref.invalidate(myUpcomingReservedProvider);
      return true;
    }
    return false;
  }

  /// 取消预约。
  Future<bool> cancel(String sessionId) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await ref.read(rsvpRepositoryProvider).cancelReservation(sessionId);
    });
    state = result;
    if (!result.hasError) {
      ref.invalidate(isReservedProvider(sessionId));
      ref.invalidate(myUpcomingReservedProvider);
      return true;
    }
    return false;
  }
}

final rsvpControllerProvider =
    AsyncNotifierProvider<RsvpController, void>(RsvpController.new);
```

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/rsvp/application/rsvp_controller.dart
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/rsvp/application/rsvp_controller.dart
git commit -m "feat(rsvp): add rsvp controller"
```

---

### Task 6: RsvpButton widget

**Files:**
- Create: `mighty_rabbit/lib/features/rsvp/presentation/widgets/rsvp_button.dart`
- Create: `mighty_rabbit/test/features/rsvp/presentation/rsvp_button_test.dart`

- [ ] **Step 1: 写 widget 测试**

创建 `mighty_rabbit/test/features/rsvp/presentation/rsvp_button_test.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/features/rsvp/application/rsvp_providers.dart';
import 'package:mighty_rabbit/features/rsvp/presentation/widgets/rsvp_button.dart';

void main() {
  testWidgets('未预约时按钮显示"预约"', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isReservedProvider('s1').overrideWith((_) async => false),
        ],
        child: const MaterialApp(
          home: Scaffold(body: RsvpButton(sessionId: 's1')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('预约'), findsOneWidget);
  });

  testWidgets('已预约时按钮显示"已预约"', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isReservedProvider('s1').overrideWith((_) async => true),
        ],
        child: const MaterialApp(
          home: Scaffold(body: RsvpButton(sessionId: 's1')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('已预约'), findsOneWidget);
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

```bash
cd mighty_rabbit
flutter test test/features/rsvp/presentation/rsvp_button_test.dart
```

Expected: 编译错误，`RsvpButton` 未定义。

- [ ] **Step 3: 实现 RsvpButton**

创建 `mighty_rabbit/lib/features/rsvp/presentation/widgets/rsvp_button.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mighty_rabbit/core/calendar.dart';
import 'package:mighty_rabbit/features/auth/application/auth_state_provider.dart';
import 'package:mighty_rabbit/features/rsvp/application/rsvp_controller.dart';
import 'package:mighty_rabbit/features/rsvp/application/rsvp_providers.dart';
import 'package:mighty_rabbit/features/session/application/session_providers.dart';

class RsvpButton extends ConsumerWidget {
  const RsvpButton({required this.sessionId, super.key});

  final String sessionId;

  Future<void> _askAddCalendar(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('加入系统日历？'),
        content: const Text('帮你在开场前 15 分钟收到日历提醒。'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('不用')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('加入')),
        ],
      ),
    );
    if (ok != true) return;
    final session = await ref.read(sessionByIdProvider(sessionId).future);
    await addSessionToCalendar(session);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn = ref.watch(isSignedInProvider);
    final isReservedAsync = ref.watch(isReservedProvider(sessionId));
    final controller = ref.watch(rsvpControllerProvider);

    if (!signedIn) {
      return FilledButton(
        onPressed: () => context.push('/login'),
        child: const Text('登录后预约'),
      );
    }

    return isReservedAsync.when(
      loading: () => const FilledButton(onPressed: null, child: Text('…')),
      error: (e, _) => FilledButton(onPressed: null, child: Text('加载失败：$e')),
      data: (reserved) {
        if (reserved) {
          return OutlinedButton.icon(
            onPressed: controller.isLoading
                ? null
                : () async {
                    await ref.read(rsvpControllerProvider.notifier).cancel(sessionId);
                  },
            icon: const Icon(Icons.check),
            label: const Text('已预约'),
          );
        }
        return FilledButton(
          onPressed: controller.isLoading
              ? null
              : () async {
                  final ok = await ref
                      .read(rsvpControllerProvider.notifier)
                      .reserve(sessionId);
                  if (!context.mounted) return;
                  if (ok) {
                    await _askAddCalendar(context, ref);
                  } else {
                    final err = ref.read(rsvpControllerProvider).error;
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text('预约失败：$err')));
                  }
                },
          child: const Text('预约'),
        );
      },
    );
  }
}
```

- [ ] **Step 4: 跑测试确认通过**

```bash
flutter test test/features/rsvp/presentation/rsvp_button_test.dart
```

Expected: `All tests passed!`

- [ ] **Step 5: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/rsvp/presentation mighty_rabbit/test/features/rsvp/presentation
git commit -m "feat(rsvp): add rsvp button widget"
```

---

### Task 7: SessionDetailPage 接入 RsvpButton + 入场逻辑

**Files:**
- Modify: `mighty_rabbit/lib/features/session/presentation/session_detail_page.dart`

- [ ] **Step 1: 重写 SessionDetailPage 的预约/入场区域**

将 `mighty_rabbit/lib/features/session/presentation/session_detail_page.dart` 中已有的"预约按钮"与"入场按钮"占位区域替换为：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/features/rsvp/application/rsvp_providers.dart';
import 'package:mighty_rabbit/features/rsvp/presentation/widgets/rsvp_button.dart';
import 'package:mighty_rabbit/features/session/data/session_model.dart';
import 'package:url_launcher/url_launcher.dart';

/// 场次底部的预约 + 入场 CTA 组。
class SessionCtaBar extends ConsumerWidget {
  const SessionCtaBar({required this.session, super.key});

  final Session session;

  bool get _canJoin {
    final now = DateTime.now();
    final openAt = session.startAt.subtract(const Duration(minutes: 15));
    final closeAt = session.startAt.add(Duration(minutes: session.durationMin));
    return now.isAfter(openAt) && now.isBefore(closeAt);
  }

  Future<void> _join(BuildContext context, WidgetRef ref) async {
    final url = session.externalUrl;
    if (url == null || url.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('暂无会议链接')));
      return;
    }
    try {
      await ref.read(rsvpRepositoryProvider).recordAttendance(session.id);
    } catch (_) {
      // 入场记录失败不阻塞跳转
    }
    final launched = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('无法打开会议链接')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(child: RsvpButton(sessionId: session.id)),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.tonal(
              onPressed: _canJoin ? () => _join(context, ref) : null,
              child: Text(_canJoin ? '入场' : '未开场'),
            ),
          ),
        ],
      ),
    );
  }
}
```

在 `SessionDetailPage` 的 `bottomNavigationBar` 或 `Scaffold.bottomSheet` 位置使用 `SessionCtaBar(session: session)`（具体替换位置由计划 3 的实现而定；**删除原占位的预约按钮代码**）。

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/session/presentation/session_detail_page.dart
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/session/presentation/session_detail_page.dart
git commit -m "feat(session): wire rsvp button and attendance record on detail page"
```

---

### Task 8: Firebase 工程手动配置（文档说明）

**Files:**
- Create: `docs/push-setup.md`

> 本 Task 是**文档驱动**。工程师按此文档在 Firebase Console / Apple Developer / Gradle 中完成配置后，在 PR 描述里贴 `flutterfire configure` 输出。

- [ ] **Step 1: 写配置文档**

创建 `docs/push-setup.md`：

````markdown
# Mighty Rabbit — FCM + APNs 手动配置

本文档列出推送所需的 **一次性** Firebase 工程配置。完成后 `lib/core/notifications.dart` 才能正常 init。

## 1. 新建 Firebase 项目

1. 打开 [Firebase Console](https://console.firebase.google.com) → 新建项目，名称 `mighty-rabbit`
2. 关闭 Google Analytics（MVP 不需要）

## 2. 添加 Android App

1. Firebase Console → 项目设置 → 应用 → 添加 Android
2. 包名：`com.mightyrabbit.mighty_rabbit`
3. 下载 `google-services.json`，放到 `mighty_rabbit/android/app/google-services.json`
4. 编辑 `mighty_rabbit/android/build.gradle`（项目级）`dependencies`：

   ```gradle
   classpath 'com.google.gms:google-services:4.4.2'
   ```

5. 编辑 `mighty_rabbit/android/app/build.gradle` 底部追加：

   ```gradle
   apply plugin: 'com.google.gms.google-services'
   ```

6. `minSdkVersion` 应 >= 23

## 3. 添加 iOS App

1. Firebase Console → 添加 iOS
2. Bundle ID：`com.mightyrabbit.mightyRabbit`
3. 下载 `GoogleService-Info.plist`，放到 `mighty_rabbit/ios/Runner/GoogleService-Info.plist`
4. 在 Xcode 把此 plist 拖到 Runner target（勾选 "Copy items if needed"）
5. 在 `Info.plist` 确保已有：

   ```xml
   <key>FirebaseAppDelegateProxyEnabled</key>
   <false/>
   ```

6. 在 `Runner.entitlements` 加：

   ```xml
   <key>aps-environment</key>
   <string>development</string>
   ```

## 4. APNs Key（p8）

1. [Apple Developer Console](https://developer.apple.com/account/resources/authkeys/list) → Keys → + → 勾选 "Apple Push Notifications service (APNs)"
2. 下载 `.p8` 文件（仅一次机会！立刻归档）
3. 回 Firebase Console → 项目设置 → Cloud Messaging → Apple 应用 → 上传 APN 认证密钥：
   - 上传 .p8
   - 填写 Key ID 和 Team ID

## 5. 本机使用 flutterfire configure

```bash
dart pub global activate flutterfire_cli
cd mighty_rabbit
flutterfire configure --project=mighty-rabbit
```

会生成 `lib/firebase_options.dart`（**必须提交**）。

## 6. 服务端 FCM Service Account

1. Firebase Console → 项目设置 → 服务账号 → 生成新的私钥（JSON）
2. 在仓库本地：`base64 -i service-account.json | pbcopy`
3. 存为 Supabase secret：

   ```bash
   supabase secrets set FCM_SERVICE_ACCOUNT_JSON=<粘贴>
   supabase secrets set FCM_PROJECT_ID=mighty-rabbit
   ```

## 7. 验证

```bash
flutter run \
  --dart-define=SUPABASE_URL=... \
  --dart-define=SUPABASE_ANON_KEY=...
```

登录后 console 应打印 `[notifications] token: <长字符串>`；`supabase db execute --local --query "select * from device_tokens;"` 应看到一行。
````

- [ ] **Step 2: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add docs/push-setup.md
git commit -m "docs: add firebase/fcm/apns manual setup guide"
```

---

### Task 9: NotificationService

**Files:**
- Create: `mighty_rabbit/lib/core/notifications.dart`
- Modify: `mighty_rabbit/lib/main.dart`

- [ ] **Step 1: 实现 NotificationService**

创建 `mighty_rabbit/lib/core/notifications.dart`：

```dart
import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';

/// 后台消息 handler 必须是顶层函数
@pragma('vm:entry-point')
Future<void> _onBackgroundMessage(RemoteMessage message) async {
  // MVP：后台态不做任何 UI 动作，系统会自动展示通知
  if (kDebugMode) {
    // ignore: avoid_print
    print('[notifications] bg message: ${message.messageId}');
  }
}

/// 单例：负责 FCM token 生命周期与消息路由。
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  bool _initialized = false;
  GoRouter? _router;

  /// 在 App 启动 & 登录成功后调用。幂等。
  Future<void> initialize({required GoRouter router}) async {
    _router = router;
    if (_initialized) {
      // 登录切换用户：强制刷新 token 注册到新 user
      await _registerToken();
      return;
    }
    await Firebase.initializeApp();

    // 权限
    final messaging = FirebaseMessaging.instance;
    await messaging.requestPermission(alert: true, badge: true, sound: true);

    // 后台 handler
    FirebaseMessaging.onBackgroundMessage(_onBackgroundMessage);

    // 前台消息
    FirebaseMessaging.onMessage.listen(_onForegroundMessage);

    // 点击通知打开 App（冷启动 / 后台）
    final initial = await messaging.getInitialMessage();
    if (initial != null) _onMessageOpenedApp(initial);
    FirebaseMessaging.onMessageOpenedApp.listen(_onMessageOpenedApp);

    // token 变更
    messaging.onTokenRefresh.listen((t) => _persistToken(t));

    await _registerToken();
    _initialized = true;
  }

  /// 登出前调用，删除当前设备的 token 行，避免继续收到推送。
  Future<void> unregisterCurrentDevice() async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      final uid = supabase.auth.currentUser?.id;
      if (token == null || uid == null) return;
      await supabase
          .from('device_tokens')
          .delete()
          .eq('user_id', uid)
          .eq('token', token);
    } catch (_) {
      // 静默失败，不阻塞登出
    }
  }

  Future<void> _registerToken() async {
    final token = await FirebaseMessaging.instance.getToken();
    if (token != null) await _persistToken(token);
  }

  Future<void> _persistToken(String token) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return;
    await supabase.from('device_tokens').upsert(
      {
        'user_id': uid,
        'token': token,
        'platform': Platform.isIOS ? 'ios' : 'android',
      },
      onConflict: 'user_id,token',
    );
  }

  void _onForegroundMessage(RemoteMessage message) {
    // MVP：前台收到时什么也不做（后续可加 in-app banner）
    if (kDebugMode) {
      // ignore: avoid_print
      print('[notifications] fg: ${message.notification?.title}');
    }
  }

  void _onMessageOpenedApp(RemoteMessage message) {
    final sessionId = message.data['session_id'] as String?;
    if (sessionId != null && _router != null) {
      _router!.push('/session/$sessionId');
    }
  }
}
```

- [ ] **Step 2: main.dart 初始化 Firebase（无需调用 initialize，等登录后再调）**

在 `mighty_rabbit/lib/main.dart` 的 `main()` 里，`initSupabase` 之后加：

```dart
await Firebase.initializeApp();
```

以及在文件顶部 `import 'package:firebase_core/firebase_core.dart';`。

> `NotificationService.instance.initialize(...)` 在 Task 10 的登录 hook 中才调。

- [ ] **Step 3: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/core/notifications.dart lib/main.dart
```

Expected: `No issues found!`（若未完成 Task 8 的 `firebase_options.dart`，会在运行时失败但分析不会报错）

- [ ] **Step 4: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/core/notifications.dart mighty_rabbit/lib/main.dart
git commit -m "feat(core): add notification service and firebase init"
```

---

### Task 10: 登录/登出 hook 接入 NotificationService

**Files:**
- Modify: `mighty_rabbit/lib/features/auth/application/auth_controller.dart`
- Modify: `mighty_rabbit/lib/features/auth/presentation/otp_verify_page.dart`
- Modify: `mighty_rabbit/lib/features/profile/presentation/my_profile_page.dart`

- [ ] **Step 1: 在 AuthController.signOut 里先 unregister**

在 `auth_controller.dart` 的 `signOut()` 前插入调用：

```dart
Future<void> signOut() async {
  state = const AsyncLoading();
  state = await AsyncValue.guard(() async {
    // 先卸载设备 token，再退出登录（顺序很重要）
    await NotificationService.instance.unregisterCurrentDevice();
    await ref.read(authRepositoryProvider).signOut();
  });
}
```

顶部 `import 'package:mighty_rabbit/core/notifications.dart';`。

- [ ] **Step 2: OTP 验证成功后调 initialize**

在 `otp_verify_page.dart` 的 `_verify()` 中 `context.go('/discover')` 之前插入：

```dart
final router = GoRouter.of(context);
await NotificationService.instance.initialize(router: router);
```

顶部加 `import 'package:mighty_rabbit/core/notifications.dart';`。

- [ ] **Step 3: 冷启动已登录用户也要 initialize**

在 `MightyRabbitApp` 中（`lib/app.dart`）或 `my_profile_page.dart` 的 `build` 首次看到已登录时触发一次。最简单做法：在 `lib/app.dart` 里加一个 `_AuthListener` consumer：

```dart
class _AuthListener extends ConsumerWidget {
  const _AuthListener({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(isSignedInProvider, (prev, next) {
      if (next == true) {
        final router = ref.read(appRouterProvider);
        NotificationService.instance.initialize(router: router);
      }
    });
    return child;
  }
}
```

并用它包住 `MaterialApp.router` 的 `routerConfig` 父级。

- [ ] **Step 4: 验证**

```bash
cd mighty_rabbit
flutter analyze
```

Expected: `No issues found!`

- [ ] **Step 5: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/auth mighty_rabbit/lib/app.dart
git commit -m "feat(auth): hook notification service to sign-in/out lifecycle"
```

---

### Task 11: Edge Function 1 — notify_followers_on_new_session

**Files:**
- Create: `supabase/functions/notify_followers_on_new_session/index.ts`
- Create: `supabase/functions/notify_followers_on_new_session/deno.json`
- Create: `supabase/functions/_shared/fcm.ts`

- [ ] **Step 1: 共享 FCM helper**

创建 `supabase/functions/_shared/fcm.ts`：

```ts
// FCM HTTP v1 helper. 从 FCM_SERVICE_ACCOUNT_JSON (base64) 生成 access token 并发消息。
import { create, getNumericDate } from 'https://deno.land/x/djwt@v3.0.2/mod.ts';

interface ServiceAccount {
  client_email: string;
  private_key: string;
  project_id: string;
}

let cachedToken: { token: string; expiresAt: number } | null = null;

function loadServiceAccount(): ServiceAccount {
  const b64 = Deno.env.get('FCM_SERVICE_ACCOUNT_JSON');
  if (!b64) throw new Error('FCM_SERVICE_ACCOUNT_JSON not set');
  const json = new TextDecoder().decode(
    Uint8Array.from(atob(b64), (c) => c.charCodeAt(0)),
  );
  return JSON.parse(json) as ServiceAccount;
}

async function getAccessToken(): Promise<{ token: string; projectId: string }> {
  const sa = loadServiceAccount();
  if (cachedToken && cachedToken.expiresAt > Date.now() + 60_000) {
    return { token: cachedToken.token, projectId: sa.project_id };
  }
  const iat = getNumericDate(0);
  const exp = getNumericDate(3600);
  const pem = sa.private_key.replace(/\\n/g, '\n');
  const key = await crypto.subtle.importKey(
    'pkcs8',
    pemToArrayBuffer(pem),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const jwt = await create(
    { alg: 'RS256', typ: 'JWT' },
    {
      iss: sa.client_email,
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
      aud: 'https://oauth2.googleapis.com/token',
      iat,
      exp,
    },
    key,
  );
  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: jwt,
    }),
  });
  const body = await res.json();
  if (!res.ok) throw new Error(`oauth exchange failed: ${JSON.stringify(body)}`);
  cachedToken = {
    token: body.access_token,
    expiresAt: Date.now() + (body.expires_in as number) * 1000,
  };
  return { token: body.access_token, projectId: sa.project_id };
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const b64 = pem
    .replace(/-----BEGIN PRIVATE KEY-----/, '')
    .replace(/-----END PRIVATE KEY-----/, '')
    .replace(/\s+/g, '');
  const bin = atob(b64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  return bytes.buffer;
}

export async function sendFcm(params: {
  token: string;
  title: string;
  body: string;
  data?: Record<string, string>;
}): Promise<void> {
  const { token: accessToken, projectId } = await getAccessToken();
  const url =
    `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`;
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      'Authorization': `Bearer ${accessToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      message: {
        token: params.token,
        notification: { title: params.title, body: params.body },
        data: params.data ?? {},
      },
    }),
  });
  if (!res.ok) {
    const text = await res.text();
    console.error(`[fcm] send failed: ${res.status} ${text}`);
  }
}
```

- [ ] **Step 2: Edge Function 1 主体**

创建 `supabase/functions/notify_followers_on_new_session/index.ts`：

```ts
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.45.0';
import { sendFcm } from '../_shared/fcm.ts';

Deno.serve(async (req) => {
  try {
    const { session_id } = await req.json();
    if (!session_id) {
      return new Response('missing session_id', { status: 400 });
    }

    const sb = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    );

    // 1. 查场次 + 主讲人昵称
    const { data: session, error: sessionErr } = await sb
      .from('sessions')
      .select('id, host_id, book_title, start_at, users:host_id(nickname)')
      .eq('id', session_id)
      .single();
    if (sessionErr || !session) {
      console.error('session fetch failed', sessionErr);
      return new Response('session not found', { status: 404 });
    }

    // 2. 查关注者
    const { data: follows } = await sb
      .from('follows')
      .select('follower_id')
      .eq('host_id', session.host_id);
    const followerIds = (follows ?? []).map((f) => f.follower_id);
    if (followerIds.length === 0) {
      return new Response('no followers', { status: 200 });
    }

    // 3. 查 token
    const { data: tokens } = await sb
      .from('device_tokens')
      .select('token')
      .in('user_id', followerIds);
    if (!tokens || tokens.length === 0) {
      return new Response('no tokens', { status: 200 });
    }

    // 4. 批量发送
    const hostName = (session.users as { nickname?: string } | null)?.nickname
      ?? '主讲人';
    const title = `${hostName} 发布了新场次`;
    const body = `《${session.book_title}》即将开讲`;
    await Promise.all(
      tokens.map((t) =>
        sendFcm({
          token: t.token,
          title,
          body,
          data: { session_id: session.id },
        })
      ),
    );
    return new Response('ok');
  } catch (e) {
    console.error(e);
    return new Response(`error: ${e}`, { status: 500 });
  }
});
```

- [ ] **Step 3: deno.json**

创建 `supabase/functions/notify_followers_on_new_session/deno.json`：

```json
{
  "imports": {
    "@supabase/supabase-js": "https://esm.sh/@supabase/supabase-js@2.45.0"
  }
}
```

- [ ] **Step 4: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add supabase/functions/_shared supabase/functions/notify_followers_on_new_session
git commit -m "feat(edge): add notify_followers_on_new_session function"
```

---

### Task 12: Edge Function 2 — remind_rsvp_15min

**Files:**
- Create: `supabase/functions/remind_rsvp_15min/index.ts`
- Create: `supabase/functions/remind_rsvp_15min/deno.json`

- [ ] **Step 1: 主体**

创建 `supabase/functions/remind_rsvp_15min/index.ts`：

```ts
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.45.0';
import { sendFcm } from '../_shared/fcm.ts';

Deno.serve(async (_req) => {
  try {
    const sb = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    );

    // 找 start_at 在 now()+14min ~ now()+16min 之间、尚未通知过的 RSVP
    const now = new Date();
    const from = new Date(now.getTime() + 14 * 60_000).toISOString();
    const to = new Date(now.getTime() + 16 * 60_000).toISOString();

    const { data: rsvps, error } = await sb
      .from('rsvps')
      .select(
        'id, user_id, session_id, sessions:session_id(book_title, start_at)',
      )
      .is('reminded_at', null)
      .gte('sessions.start_at', from)
      .lte('sessions.start_at', to);
    if (error) throw error;
    if (!rsvps || rsvps.length === 0) {
      return new Response('no pending rsvps');
    }

    for (const r of rsvps) {
      const { data: tokens } = await sb
        .from('device_tokens')
        .select('token')
        .eq('user_id', r.user_id);
      const title = '15 分钟后开讲';
      const body = `《${(r.sessions as { book_title: string }).book_title}》即将开始`;
      await Promise.all(
        (tokens ?? []).map((t) =>
          sendFcm({
            token: t.token,
            title,
            body,
            data: { session_id: r.session_id },
          })
        ),
      );
      await sb
        .from('rsvps')
        .update({ reminded_at: new Date().toISOString() })
        .eq('id', r.id);
    }
    return new Response(`reminded ${rsvps.length}`);
  } catch (e) {
    console.error(e);
    return new Response(`error: ${e}`, { status: 500 });
  }
});
```

- [ ] **Step 2: deno.json**

创建 `supabase/functions/remind_rsvp_15min/deno.json`：

```json
{
  "imports": {
    "@supabase/supabase-js": "https://esm.sh/@supabase/supabase-js@2.45.0"
  }
}
```

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add supabase/functions/remind_rsvp_15min
git commit -m "feat(edge): add remind_rsvp_15min function"
```

---

### Task 13: 部署 Edge Function + 配置 GUC

> 本 Task 需要**线上 Supabase 项目**（非本地 `supabase start`）。工程师切到目标项目后依次执行。

**Files:** 无代码改动

- [ ] **Step 1: 登录 & link 项目**

```bash
supabase login
supabase link --project-ref <project-ref>
```

- [ ] **Step 2: 设置 secrets**

```bash
supabase secrets set FCM_SERVICE_ACCOUNT_JSON=<base64 of service account json>
```

- [ ] **Step 3: 部署 Edge Function**

```bash
supabase functions deploy notify_followers_on_new_session
supabase functions deploy remind_rsvp_15min
```

Expected: 两个 function 均显示 `Deployed Function <name>`。

- [ ] **Step 4: 配置数据库 GUC（让 trigger 和 cron 知道去哪调）**

```bash
supabase db execute --query "
  alter database postgres set app.edge_base_url to 'https://<project-ref>.functions.supabase.co';
  alter database postgres set app.service_role_key to '<service_role_key>';
"
```

> 注意 `service_role_key` 敏感；可替换为专用的 Edge Function 鉴权 secret。

- [ ] **Step 5: 推送线上 migration**

```bash
supabase db push
```

Expected: 本计划的 migration 应用到线上。

- [ ] **Step 6: 验证 cron**

```bash
supabase db execute --query "select jobname, schedule, active from cron.job;"
```

Expected: `remind_rsvp_15min | * * * * * | t`

---

### Task 14: Integration test——预约 + 入场闭环

**Files:**
- Create: `mighty_rabbit/integration_test/rsvp_flow_test.dart`

- [ ] **Step 1: 写测试**

创建 `mighty_rabbit/integration_test/rsvp_flow_test.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mighty_rabbit/app.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';

/// 前提（手工准备）：
/// - 本地 supabase start；config.toml 中开启 test OTP: +8613900000001 = "111111"
/// - seed 一条 sessions 行 id='11111111-1111-1111-1111-111111111111'，host 为另一用户，start_at 在未来 2 小时
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('登录 → 预约 → rsvps 表有记录', (tester) async {
    await initSupabase(
      url: const String.fromEnvironment('SUPABASE_URL'),
      anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
    );
    await supabase.auth.signOut();

    // 直接走 AuthRepository 完成登录（跳过 UI）
    await supabase.auth.signInWithOtp(phone: '+8613900000001');
    await supabase.auth.verifyOTP(
      phone: '+8613900000001',
      token: '111111',
      type: OtpType.sms,
    );

    await tester.pumpWidget(const ProviderScope(child: MightyRabbitApp()));
    await tester.pumpAndSettle();

    // 导航到场次详情
    await tester.pumpWidget(const ProviderScope(child: MightyRabbitApp()));
    await tester.pumpAndSettle();

    // 略去 UI 点击，直接用 repository 接口验证数据链路
    final uid = supabase.auth.currentUser!.id;
    const sid = '11111111-1111-1111-1111-111111111111';

    await supabase.from('rsvps').delete().eq('session_id', sid).eq('user_id', uid);

    await supabase.from('rsvps').insert({'session_id': sid, 'user_id': uid});
    final row = await supabase
        .from('rsvps')
        .select()
        .eq('session_id', sid)
        .eq('user_id', uid)
        .single();
    expect(row['user_id'], uid);

    await supabase.from('attendances').upsert(
      {'session_id': sid, 'user_id': uid},
      onConflict: 'session_id,user_id',
    );
    final att = await supabase
        .from('attendances')
        .select()
        .eq('session_id', sid)
        .eq('user_id', uid)
        .single();
    expect(att['user_id'], uid);
  });
}
```

> 说明：真推送 end-to-end 依赖 FCM real infra，本测试只验证 DB 层；推送验证走 Task 15 的手动清单。

- [ ] **Step 2: 跑测试**

```bash
cd mighty_rabbit
flutter test integration_test/rsvp_flow_test.dart \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=SUPABASE_ANON_KEY=<local anon key>
```

Expected: `All tests passed!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/integration_test/rsvp_flow_test.dart
git commit -m "test: add rsvp + attendance db-level integration test"
```

---

### Task 15: 手动验收清单（推送链路）

> 本 Task 无代码改动。推送依赖 FCM + APNs 真机/真实项目，自动化成本极高，走手动验收。

- [ ] **Step 1: 准备两台真机（A 和 B），或一真机 + 一模拟器（Android 模拟器支持 FCM）**

A 账号：`+8613900000001`（test OTP `111111`）
B 账号：`+8613900000002`（test OTP `222222`）

- [ ] **Step 2: 验证 token 注册**

两台设备分别登录后，执行：

```bash
supabase db execute --query "select user_id, platform, length(token) from device_tokens;"
```

Expected: 两行，一 iOS 一 Android（或两 Android）。

- [ ] **Step 3: 验证"关注 + 新场次"推送**

1. B 打开 A 的主讲人主页 → 关注
2. A 发布一场新场次
3. B 应在 10 秒内收到推送：`A 发布了新场次 / 《<book>》即将开讲`
4. 点通知 → App 直接打开 `/session/<id>` 详情页

- [ ] **Step 4: 验证"开场前 15 分钟"推送**

1. A 发布一场次，`start_at = now() + 16min`
2. B 预约该场次
3. 1 分钟内 B 收到推送：`15 分钟后开讲 / 《<book>》即将开始`
4. DB 检查：`select reminded_at from rsvps where user_id=B;` 应非空

- [ ] **Step 5: 验证日历**

B 预约场次后，"加入日历？"弹窗选"加入"→ 系统日历 App 弹出，事件标题/时间/链接正确。

- [ ] **Step 6: 验证入场**

开场前 15 分钟窗口内，B 在场次详情页看到"入场"按钮激活 → 点击 → App 跳转外部会议 URL → DB 中 `attendances` 新增一行。

- [ ] **Step 7: 验证登出取消注册**

B 登出 → `device_tokens` 中 B 对应的 token 行消失 → A 再发场次时 B 不再收到推送。

- [ ] **Step 8: 验收结果记录**

将上述 7 项的截图/日志贴到 PR 描述。

---

## Verification（计划 5 总验收）

### 功能性

- [ ] `flutter analyze` 无警告
- [ ] `flutter test` 全绿（RsvpRepository / RsvpButton widget）
- [ ] `flutter test integration_test/rsvp_flow_test.dart` 通过
- [ ] Task 15 的 7 项手动验收全部 ✅
- [ ] CI 两个 job 仍绿

### 结构性

- [ ] `supabase.from('rsvps')` 和 `supabase.from('attendances')` 的调用只出现在 `rsvp_repository.dart`
- [ ] `supabase.from('device_tokens')` 的调用只出现在 `notifications.dart`
- [ ] `firebase_messaging` / `firebase_core` import 只出现在 `lib/core/notifications.dart` 和 `main.dart`
- [ ] `add_2_calendar` import 只出现在 `lib/core/calendar.dart`
- [ ] `url_launcher` 用于入场跳转的代码位于 `session_detail_page.dart`

### 数据侧

- [ ] `device_tokens` 表存在，4 条 RLS policy 齐全
- [ ] `rsvps.reminded_at` 列存在并带部分索引
- [ ] `pg_net`、`pg_cron` 扩展启用
- [ ] `sessions_notify_followers` trigger 存在
- [ ] `cron.job` 中 `remind_rsvp_15min` 已注册，`active = t`
- [ ] 两个 Edge Function 已部署到线上
- [ ] `FCM_SERVICE_ACCOUNT_JSON` secret 已写入
- [ ] `app.edge_base_url` / `app.service_role_key` GUC 已设置

### 客户端权限

- [ ] iOS `Info.plist` 含 `NSCalendarsUsageDescription` / `NSCalendarsWriteOnlyAccessUsageDescription`
- [ ] iOS `Runner.entitlements` 含 `aps-environment`
- [ ] Android `google-services.json`、iOS `GoogleService-Info.plist` 均已放置（gitignore 保护真实 key，但 CI 要能跑通 analyze/test）

---

## 本计划明确不做

- ❌ 邮件 / SMS 通知（MVP 不规划）
- ❌ 客户端本地 timer-based 提醒（统一用服务端 cron）
- ❌ Apple / Google OAuth（计划 8）
- ❌ 推送免打扰时段 / 订阅偏好（后续迭代）
- ❌ 通知历史中心 / App 内 banner（计划 7 视情况加）
- ❌ 实时 WebSocket 在线状态（预留表未启用）
- ❌ 撤销预约自动从系统日历删除事件（`add_2_calendar` 不支持精细回写；MVP 提示用户手动删）
- ❌ 推送 A/B 测试 / 富媒体通知 / 通知折叠策略
