# Mighty Rabbit — 计划 1：基础设施 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 搭建 Flutter + Supabase 项目骨架，实现完整数据库 schema（含 MVP 与预留表），底部导航 App 空壳能启动并连通 Supabase，CI 流水线绿。

**Architecture:** Flutter 单代码库双端输出 + Supabase 云托管 PostgreSQL。应用层采用 Riverpod 状态管理 + go_router 路由。数据库通过 Supabase CLI 本地开发，migration 文件纳入版本控制。所有 MVP 表与 YAGNI 预留表（conversations/messages）在本计划一次性建好，后续计划只需消费，不需再改结构。

**Tech Stack:** Flutter 3.22+ / Dart 3.4+ / supabase_flutter 2.x / flutter_riverpod 2.x / go_router 14.x / Supabase CLI / PostgreSQL 15 / GitHub Actions

---

## Prerequisites

执行本计划前，开发者机器需具备：

- Flutter SDK 3.22+（`flutter --version` 验证）
- Dart SDK 3.4+（随 Flutter 自带）
- Xcode 15+（仅 macOS，iOS 构建需要）
- Android Studio + SDK 34（Android 构建需要）
- Docker Desktop（Supabase 本地运行需要）
- Supabase CLI（`brew install supabase/tap/supabase`）
- Git 2.40+
- 一个 Supabase Cloud 账号 + 新建空项目（拿到 `SUPABASE_URL` 和 `SUPABASE_ANON_KEY`）

---

## File Structure

执行完本计划后的项目骨架：

```
demo-01/                                  # git 仓库根
├── mighty_rabbit/                        # Flutter app 根
│   ├── pubspec.yaml
│   ├── analysis_options.yaml
│   ├── lib/
│   │   ├── main.dart                     # App 入口 + ProviderScope
│   │   ├── app.dart                      # MaterialApp + 主题 + Router
│   │   ├── config/
│   │   │   ├── env.dart                  # 读取 --dart-define 的 env
│   │   │   └── theme.dart                # 亮/暗主题
│   │   ├── core/
│   │   │   └── supabase_client.dart      # Supabase 客户端单例
│   │   ├── router/
│   │   │   └── app_router.dart           # go_router 配置
│   │   └── features/
│   │       └── shell/
│   │           ├── shell_scaffold.dart   # 底部导航 Shell
│   │           └── placeholder_screen.dart  # 占位页
│   ├── test/
│   │   ├── config/env_test.dart
│   │   ├── core/supabase_client_test.dart
│   │   └── features/shell/shell_scaffold_test.dart
│   ├── integration_test/
│   │   └── smoke_test.dart
│   ├── android/                          # flutter create 生成
│   └── ios/                              # flutter create 生成
├── supabase/
│   ├── config.toml                       # Supabase 本地配置
│   ├── migrations/
│   │   ├── 20260508000001_core_schema.sql
│   │   ├── 20260508000002_reserved_schema.sql
│   │   └── 20260508000003_rls_policies.sql
│   └── seed.sql                          # 可选，测试数据
├── .github/
│   └── workflows/
│       └── ci.yml                        # PR/push 自动跑 test + analyze
├── .env.example
├── .gitignore
└── README.md
```

**文件责任：**
- `lib/main.dart`：最小，只做 `runApp(ProviderScope(child: MightyRabbitApp()))`
- `lib/app.dart`：MaterialApp.router 装配，主题、locale、router 来自各自文件
- `lib/config/env.dart`：纯静态类，读 `String.fromEnvironment`，禁止散落在业务代码里读 env
- `lib/core/supabase_client.dart`：提供 `initSupabase()` 和 `supabase` getter；禁止直接 `Supabase.instance.client` 散落
- `lib/router/app_router.dart`：Riverpod `Provider` 导出 `GoRouter`；路由常量集中在此
- `lib/features/shell/shell_scaffold.dart`：底部导航容器，包裹 5 个 Tab 的 `ShellRoute`
- 每个特性目录未来会扩展出 pages/ widgets/ providers/ models/ — 本计划仅建 shell

---

## Tasks

### Task 1: 初始化 Git 仓库

**Files:**
- Create: `/Users/neil/Documents/projects/personal/demo-01/.gitignore`
- Create: `/Users/neil/Documents/projects/personal/demo-01/README.md`

- [ ] **Step 1: 初始化仓库**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git init
git branch -M main
```

- [ ] **Step 2: 写 .gitignore**

创建 `.gitignore`：

```gitignore
# Flutter / Dart
**/.dart_tool/
**/.packages
**/.pub-cache/
**/.pub/
**/build/
**/pubspec.lock
**/.flutter-plugins
**/.flutter-plugins-dependencies

# iOS
**/ios/Pods/
**/ios/.symlinks/
**/ios/Flutter/Flutter.framework
**/ios/Flutter/Flutter.podspec
**/ios/Flutter/Generated.xcconfig
**/ios/Runner/GeneratedPluginRegistrant.*

# Android
**/android/.gradle/
**/android/captures/
**/android/gradlew
**/android/gradlew.bat
**/android/local.properties
**/android/**/GeneratedPluginRegistrant.java

# IDE
.idea/
.vscode/
*.iml

# macOS
.DS_Store

# Secrets
.env
.env.local
*.jks
*.keystore
ios/Runner/GoogleService-Info.plist
android/app/google-services.json

# Supabase
supabase/.branches/
supabase/.temp/
```

- [ ] **Step 3: 最小 README**

创建 `README.md`：

```markdown
# Mighty Rabbit

读书活动发现 + 预告 + 沉淀 移动端 App。

## 技术栈

Flutter + Supabase + go_router + Riverpod

## 本地开发

见 `docs/superpowers/plans/` 中的实现计划。
```

- [ ] **Step 4: Commit**

```bash
git add .gitignore README.md
git commit -m "chore: initialize repo with gitignore and readme"
```

---

### Task 2: 创建 Flutter 项目

**Files:**
- Create: `mighty_rabbit/` (由 `flutter create` 生成)

- [ ] **Step 1: 生成 Flutter 项目**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
flutter create \
  --org com.mightyrabbit \
  --project-name mighty_rabbit \
  --platforms=ios,android \
  --description "Mighty Rabbit: 读书活动发现+预告+沉淀" \
  mighty_rabbit
```

- [ ] **Step 2: 验证默认项目可运行**

```bash
cd mighty_rabbit
flutter pub get
flutter analyze
```

Expected: `No issues found!`

- [ ] **Step 3: 删除默认 counter 代码**

将 `mighty_rabbit/lib/main.dart` 覆盖为最小版：

```dart
import 'package:flutter/material.dart';

void main() {
  runApp(const MaterialApp(home: Scaffold(body: Center(child: Text('mighty rabbit')))));
}
```

删除 `mighty_rabbit/test/widget_test.dart`（会在后续任务中重建）。

- [ ] **Step 4: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit
git commit -m "feat: scaffold flutter project"
```

---

### Task 3: 添加核心依赖

**Files:**
- Modify: `mighty_rabbit/pubspec.yaml`
- Modify: `mighty_rabbit/analysis_options.yaml`

- [ ] **Step 1: 修改 `pubspec.yaml`**

将 `dependencies` / `dev_dependencies` 段替换为：

```yaml
environment:
  sdk: ">=3.4.0 <4.0.0"
  flutter: ">=3.22.0"

dependencies:
  flutter:
    sdk: flutter
  supabase_flutter: ^2.5.0
  flutter_riverpod: ^2.5.0
  go_router: ^14.0.0
  cupertino_icons: ^1.0.6

dev_dependencies:
  flutter_test:
    sdk: flutter
  integration_test:
    sdk: flutter
  flutter_lints: ^4.0.0
  mocktail: ^1.0.0
```

- [ ] **Step 2: 修改 `analysis_options.yaml`**

覆盖为：

```yaml
include: package:flutter_lints/flutter.yaml

linter:
  rules:
    prefer_single_quotes: true
    prefer_const_constructors: true
    avoid_print: true
    sort_constructors_first: true
```

- [ ] **Step 3: 拉取依赖**

```bash
cd mighty_rabbit
flutter pub get
```

Expected: `Got dependencies!`

- [ ] **Step 4: 验证分析**

```bash
flutter analyze
```

Expected: `No issues found!`

- [ ] **Step 5: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/pubspec.yaml mighty_rabbit/analysis_options.yaml
git commit -m "chore: add supabase/riverpod/go_router dependencies"
```

---

### Task 4: 初始化 Supabase 本地开发

**Files:**
- Create: `supabase/config.toml`（由 CLI 生成）
- Create: `supabase/seed.sql`（空文件占位）

- [ ] **Step 1: 初始化 Supabase 项目**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
supabase init
```

Expected: 在 `supabase/` 目录生成 `config.toml` 和 `seed.sql`。

- [ ] **Step 2: 启动 Supabase 本地实例**

```bash
supabase start
```

Expected: 输出 `API URL`、`DB URL`、`Studio URL`、`anon key`、`service_role key`。记下 `API URL` 和 `anon key` 给 Task 8 使用。

- [ ] **Step 3: 验证连通**

```bash
curl -s http://127.0.0.1:54321/rest/v1/ | head -c 200
```

Expected: 返回 OpenAPI JSON 片段。

- [ ] **Step 4: Commit**

```bash
git add supabase/config.toml supabase/seed.sql
git commit -m "chore: initialize supabase local dev"
```

---

### Task 5: 写入核心数据库 schema migration

**Files:**
- Create: `supabase/migrations/20260508000001_core_schema.sql`

- [ ] **Step 1: 写 migration 文件**

创建 `supabase/migrations/20260508000001_core_schema.sql`：

```sql
-- ============================================================
-- Mighty Rabbit — Core Schema (MVP tables)
-- ============================================================

-- users: 扩展 auth.users 的业务资料
create table public.users (
  id uuid primary key references auth.users(id) on delete cascade,
  nickname text not null,
  avatar_url text,
  bio text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- sessions: 读书场次（核心对象）
create type public.session_status as enum ('scheduled', 'live', 'ended', 'cancelled');
create type public.session_type as enum ('external', 'native');

create table public.sessions (
  id uuid primary key default gen_random_uuid(),
  host_id uuid not null references public.users(id) on delete cascade,
  book_title text not null,
  book_cover_url text,
  topic text not null,
  description text,
  start_at timestamptz not null,
  duration_min int not null check (duration_min > 0 and duration_min <= 600),
  external_url text,
  category text not null,
  status public.session_status not null default 'scheduled',
  session_type public.session_type not null default 'external',
  price numeric(10, 2) not null default 0 check (price >= 0),
  currency text not null default 'CNY',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- external session 必须有 url；native session 先允许为空
  constraint sessions_external_url_required
    check (session_type <> 'external' or external_url is not null)
);

create index sessions_start_at_idx on public.sessions (start_at);
create index sessions_host_id_idx on public.sessions (host_id);
create index sessions_category_idx on public.sessions (category);
create index sessions_status_idx on public.sessions (status);

-- rsvps: 用户预约场次
create table public.rsvps (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.sessions(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (session_id, user_id)
);

create index rsvps_user_id_idx on public.rsvps (user_id);
create index rsvps_session_id_idx on public.rsvps (session_id);

-- attendances: 用户实际点击入场（代理指标）
create table public.attendances (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.sessions(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  joined_at timestamptz not null default now(),
  unique (session_id, user_id)
);

create index attendances_session_id_idx on public.attendances (session_id);

-- ratings: 场次打分
create table public.ratings (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.sessions(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  score int not null check (score between 1 and 5),
  comment text check (char_length(comment) <= 50),
  created_at timestamptz not null default now(),
  unique (session_id, user_id)
);

create index ratings_session_id_idx on public.ratings (session_id);

-- comments: 场次讨论
create table public.comments (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.sessions(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  parent_id uuid references public.comments(id) on delete cascade,
  content text not null check (char_length(content) between 1 and 1000),
  created_at timestamptz not null default now()
);

create index comments_session_id_idx on public.comments (session_id);
create index comments_parent_id_idx on public.comments (parent_id);

-- follows: 用户关注主讲人
create table public.follows (
  id uuid primary key default gen_random_uuid(),
  follower_id uuid not null references public.users(id) on delete cascade,
  host_id uuid not null references public.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (follower_id, host_id),
  check (follower_id <> host_id)
);

create index follows_host_id_idx on public.follows (host_id);
create index follows_follower_id_idx on public.follows (follower_id);

-- replays: 回放内容（视频/音频/文字三选一）
create type public.replay_type as enum ('video', 'audio', 'text');

create table public.replays (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.sessions(id) on delete cascade,
  type public.replay_type not null,
  url_or_content text not null,
  created_at timestamptz not null default now(),
  unique (session_id)  -- 一个场次一条回放
);

-- ============================================================
-- Trigger: auto-update updated_at
-- ============================================================
create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger users_set_updated_at
  before update on public.users
  for each row execute function public.set_updated_at();

create trigger sessions_set_updated_at
  before update on public.sessions
  for each row execute function public.set_updated_at();
```

- [ ] **Step 2: 应用 migration**

```bash
supabase migration up --local
```

Expected: `Applied migration 20260508000001_core_schema`

- [ ] **Step 3: 验证表已创建**

```bash
supabase db execute --local --query "\dt public.*"
```

Expected: 列出 users、sessions、rsvps、attendances、ratings、comments、follows、replays 8 张表。

- [ ] **Step 4: Commit**

```bash
git add supabase/migrations/20260508000001_core_schema.sql
git commit -m "feat(db): add core mvp schema"
```

---

### Task 6: 写入预留表 schema migration

**Files:**
- Create: `supabase/migrations/20260508000002_reserved_schema.sql`

- [ ] **Step 1: 写 migration 文件**

创建 `supabase/migrations/20260508000002_reserved_schema.sql`：

```sql
-- ============================================================
-- Reserved schema — 架构预留，MVP 不写业务逻辑
-- ============================================================

-- conversations: 对话（支持未来 1v1 + 群聊）
create type public.conversation_type as enum ('direct', 'group', 'session_group');

create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  type public.conversation_type not null,
  -- session_group 类型关联到具体场次，其他为 null
  session_id uuid references public.sessions(id) on delete cascade,
  title text,
  created_at timestamptz not null default now()
);

-- conversation_members: 对话成员（1v1 是 2 行，群聊是 N 行）
create table public.conversation_members (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  role text not null default 'member',  -- member/admin/owner
  joined_at timestamptz not null default now(),
  unique (conversation_id, user_id)
);

create index conversation_members_user_id_idx on public.conversation_members (user_id);

-- messages: 消息
create type public.message_kind as enum ('text', 'image', 'system');

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.users(id) on delete cascade,
  kind public.message_kind not null default 'text',
  content text not null,
  created_at timestamptz not null default now()
);

create index messages_conversation_id_idx on public.messages (conversation_id, created_at desc);

-- 注：MVP 不写任何 RLS policy，不暴露 API，不建客户端接入；
-- 仅保证未来实现私信/群聊时无需重建表结构。
```

- [ ] **Step 2: 应用 migration**

```bash
supabase migration up --local
```

Expected: `Applied migration 20260508000002_reserved_schema`

- [ ] **Step 3: 验证**

```bash
supabase db execute --local --query "\dt public.*"
```

Expected: 在 Task 5 的 8 张表基础上新增 conversations、conversation_members、messages 共 11 张表。

- [ ] **Step 4: Commit**

```bash
git add supabase/migrations/20260508000002_reserved_schema.sql
git commit -m "feat(db): add reserved schema for dm/groupchat"
```

---

### Task 7: 写入基础 RLS 策略

**Files:**
- Create: `supabase/migrations/20260508000003_rls_policies.sql`

- [ ] **Step 1: 写 migration 文件**

创建 `supabase/migrations/20260508000003_rls_policies.sql`：

```sql
-- ============================================================
-- RLS Policies — MVP 基础策略
-- 原则：读宽松（场次/主讲人/评分/评论/回放公开）；写收紧（本人操作）
-- ============================================================

-- 开启所有 MVP 表的 RLS
alter table public.users enable row level security;
alter table public.sessions enable row level security;
alter table public.rsvps enable row level security;
alter table public.attendances enable row level security;
alter table public.ratings enable row level security;
alter table public.comments enable row level security;
alter table public.follows enable row level security;
alter table public.replays enable row level security;

-- 预留表也开启 RLS，但不写任何 policy（默认禁止所有访问）
alter table public.conversations enable row level security;
alter table public.conversation_members enable row level security;
alter table public.messages enable row level security;

-- ============================================================
-- users
-- ============================================================
create policy "users_read_all" on public.users for select using (true);
create policy "users_insert_self" on public.users for insert with check (auth.uid() = id);
create policy "users_update_self" on public.users for update using (auth.uid() = id);

-- ============================================================
-- sessions
-- ============================================================
create policy "sessions_read_all" on public.sessions for select using (true);
create policy "sessions_insert_self" on public.sessions for insert
  with check (auth.uid() = host_id);
create policy "sessions_update_host" on public.sessions for update
  using (auth.uid() = host_id);
create policy "sessions_delete_host" on public.sessions for delete
  using (auth.uid() = host_id);

-- ============================================================
-- rsvps / attendances
-- ============================================================
create policy "rsvps_read_all" on public.rsvps for select using (true);
create policy "rsvps_insert_self" on public.rsvps for insert
  with check (auth.uid() = user_id);
create policy "rsvps_delete_self" on public.rsvps for delete
  using (auth.uid() = user_id);

create policy "attendances_read_all" on public.attendances for select using (true);
create policy "attendances_insert_self" on public.attendances for insert
  with check (auth.uid() = user_id);

-- ============================================================
-- ratings
-- ============================================================
create policy "ratings_read_all" on public.ratings for select using (true);
create policy "ratings_insert_self" on public.ratings for insert
  with check (auth.uid() = user_id);
create policy "ratings_update_self" on public.ratings for update
  using (auth.uid() = user_id);

-- ============================================================
-- comments
-- ============================================================
create policy "comments_read_all" on public.comments for select using (true);
create policy "comments_insert_self" on public.comments for insert
  with check (auth.uid() = user_id);
create policy "comments_delete_self" on public.comments for delete
  using (auth.uid() = user_id);

-- ============================================================
-- follows
-- ============================================================
create policy "follows_read_all" on public.follows for select using (true);
create policy "follows_insert_self" on public.follows for insert
  with check (auth.uid() = follower_id);
create policy "follows_delete_self" on public.follows for delete
  using (auth.uid() = follower_id);

-- ============================================================
-- replays
-- ============================================================
create policy "replays_read_all" on public.replays for select using (true);
create policy "replays_insert_host" on public.replays for insert
  with check (
    exists (
      select 1 from public.sessions s
      where s.id = session_id and s.host_id = auth.uid()
    )
  );
create policy "replays_update_host" on public.replays for update
  using (
    exists (
      select 1 from public.sessions s
      where s.id = session_id and s.host_id = auth.uid()
    )
  );
```

- [ ] **Step 2: 应用 migration**

```bash
supabase migration up --local
```

Expected: `Applied migration 20260508000003_rls_policies`

- [ ] **Step 3: 验证 RLS 生效**

```bash
supabase db execute --local --query "select tablename, rowsecurity from pg_tables where schemaname = 'public';"
```

Expected: 所有 11 张表的 `rowsecurity` 都为 `t`。

- [ ] **Step 4: Commit**

```bash
git add supabase/migrations/20260508000003_rls_policies.sql
git commit -m "feat(db): add base rls policies"
```

---

### Task 8: 环境配置类

**Files:**
- Create: `mighty_rabbit/lib/config/env.dart`
- Create: `mighty_rabbit/test/config/env_test.dart`
- Create: `.env.example`

- [ ] **Step 1: 先写测试**

创建 `mighty_rabbit/test/config/env_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/config/env.dart';

void main() {
  group('Env', () {
    test('supabaseUrl is read from compile-time define', () {
      expect(Env.supabaseUrl, isA<String>());
      expect(Env.supabaseUrl.isNotEmpty, isTrue,
          reason: 'run tests with --dart-define=SUPABASE_URL=...');
    });

    test('supabaseAnonKey is read from compile-time define', () {
      expect(Env.supabaseAnonKey, isA<String>());
      expect(Env.supabaseAnonKey.isNotEmpty, isTrue,
          reason: 'run tests with --dart-define=SUPABASE_ANON_KEY=...');
    });
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

```bash
cd mighty_rabbit
flutter test test/config/env_test.dart
```

Expected: 编译失败，报 `Env` 未定义。

- [ ] **Step 3: 实现 Env**

创建 `mighty_rabbit/lib/config/env.dart`：

```dart
class Env {
  const Env._();

  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
```

- [ ] **Step 4: 跑测试确认通过**

```bash
flutter test test/config/env_test.dart \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=SUPABASE_ANON_KEY=dummy_key_for_test
```

Expected: `All tests passed!`

- [ ] **Step 5: 写 .env.example**

创建仓库根 `.env.example`：

```
# Copy this to .env.local and fill in values from `supabase start` output
# Pass to flutter via --dart-define=SUPABASE_URL=$SUPABASE_URL --dart-define=SUPABASE_ANON_KEY=$SUPABASE_ANON_KEY
SUPABASE_URL=http://127.0.0.1:54321
SUPABASE_ANON_KEY=
```

- [ ] **Step 6: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/config/env.dart mighty_rabbit/test/config/env_test.dart .env.example
git commit -m "feat(config): add env class backed by dart-define"
```

---

### Task 9: Supabase 客户端单例

**Files:**
- Create: `mighty_rabbit/lib/core/supabase_client.dart`
- Create: `mighty_rabbit/test/core/supabase_client_test.dart`

- [ ] **Step 1: 写测试**

创建 `mighty_rabbit/test/core/supabase_client_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SupabaseBootstrap', () {
    test('initSupabase completes and exposes client', () async {
      await initSupabase(
        url: 'http://127.0.0.1:54321',
        anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.dummy.dummy',
      );
      expect(supabase, isA<SupabaseClient>());
    });

    test('initSupabase is idempotent', () async {
      await initSupabase(
        url: 'http://127.0.0.1:54321',
        anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.dummy.dummy',
      );
      await initSupabase(
        url: 'http://127.0.0.1:54321',
        anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.dummy.dummy',
      );
      expect(supabase, isA<SupabaseClient>());
    });
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

```bash
flutter test test/core/supabase_client_test.dart
```

Expected: 编译失败，`initSupabase` 未定义。

- [ ] **Step 3: 实现 supabase_client.dart**

创建 `mighty_rabbit/lib/core/supabase_client.dart`：

```dart
import 'package:supabase_flutter/supabase_flutter.dart';

bool _initialized = false;

/// Initialize the Supabase singleton. Idempotent — safe to call multiple times.
Future<void> initSupabase({required String url, required String anonKey}) async {
  if (_initialized) return;
  await Supabase.initialize(url: url, anonKey: anonKey, debug: false);
  _initialized = true;
}

/// The Supabase client. Call [initSupabase] before accessing this.
SupabaseClient get supabase => Supabase.instance.client;
```

- [ ] **Step 4: 跑测试确认通过**

```bash
flutter test test/core/supabase_client_test.dart
```

Expected: `All tests passed!`

- [ ] **Step 5: Commit**

```bash
git add mighty_rabbit/lib/core/supabase_client.dart mighty_rabbit/test/core/supabase_client_test.dart
git commit -m "feat(core): add supabase client singleton"
```

---

### Task 10: 主题配置

**Files:**
- Create: `mighty_rabbit/lib/config/theme.dart`

- [ ] **Step 1: 实现 theme.dart**

创建 `mighty_rabbit/lib/config/theme.dart`：

```dart
import 'package:flutter/material.dart';

class AppTheme {
  const AppTheme._();

  static const _seedColor = Color(0xFF6B4FBB);

  static ThemeData get light => ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: _seedColor, brightness: Brightness.light),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(centerTitle: true),
      );

  static ThemeData get dark => ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: _seedColor, brightness: Brightness.dark),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(centerTitle: true),
      );
}
```

- [ ] **Step 2: 验证分析通过**

```bash
cd mighty_rabbit
flutter analyze lib/config/theme.dart
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/config/theme.dart
git commit -m "feat(config): add app theme"
```

---

### Task 11: 占位页 & Shell 底部导航

**Files:**
- Create: `mighty_rabbit/lib/features/shell/placeholder_screen.dart`
- Create: `mighty_rabbit/lib/features/shell/shell_scaffold.dart`
- Create: `mighty_rabbit/test/features/shell/shell_scaffold_test.dart`

- [ ] **Step 1: 写 Shell widget 测试**

创建 `mighty_rabbit/test/features/shell/shell_scaffold_test.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/features/shell/shell_scaffold.dart';

void main() {
  testWidgets('ShellScaffold shows 5 bottom nav items', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ShellScaffold(
          currentIndex: 0,
          onTap: (_) {},
          child: const SizedBox(),
        ),
      ),
    );

    expect(find.text('发现'), findsOneWidget);
    expect(find.text('搜索'), findsOneWidget);
    expect(find.text('发布'), findsOneWidget);
    expect(find.text('消息'), findsOneWidget);
    expect(find.text('我的'), findsOneWidget);
  });

  testWidgets('ShellScaffold invokes onTap with correct index', (tester) async {
    int? tapped;
    await tester.pumpWidget(
      MaterialApp(
        home: ShellScaffold(
          currentIndex: 0,
          onTap: (i) => tapped = i,
          child: const SizedBox(),
        ),
      ),
    );

    await tester.tap(find.text('我的'));
    await tester.pump();
    expect(tapped, 4);
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

```bash
cd mighty_rabbit
flutter test test/features/shell/shell_scaffold_test.dart
```

Expected: 编译失败，`ShellScaffold` 未定义。

- [ ] **Step 3: 实现 placeholder_screen.dart**

创建 `mighty_rabbit/lib/features/shell/placeholder_screen.dart`：

```dart
import 'package:flutter/material.dart';

class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({required this.title, super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Text('$title — 待实现',
            style: Theme.of(context).textTheme.headlineSmall),
      ),
    );
  }
}
```

- [ ] **Step 4: 实现 shell_scaffold.dart**

创建 `mighty_rabbit/lib/features/shell/shell_scaffold.dart`：

```dart
import 'package:flutter/material.dart';

class ShellScaffold extends StatelessWidget {
  const ShellScaffold({
    required this.currentIndex,
    required this.onTap,
    required this.child,
    super.key,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: currentIndex,
        onDestinationSelected: onTap,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.explore_outlined), label: '发现'),
          NavigationDestination(icon: Icon(Icons.search), label: '搜索'),
          NavigationDestination(icon: Icon(Icons.add_circle_outline), label: '发布'),
          NavigationDestination(icon: Icon(Icons.chat_bubble_outline), label: '消息'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: '我的'),
        ],
      ),
    );
  }
}
```

> 注：「消息」Tab 是预留给未来私信/群聊的位置，MVP 下跳转到"敬请期待"占位页。

- [ ] **Step 5: 跑测试确认通过**

```bash
flutter test test/features/shell/shell_scaffold_test.dart
```

Expected: `All tests passed!`

- [ ] **Step 6: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/shell mighty_rabbit/test/features/shell
git commit -m "feat(shell): add bottom nav scaffold with placeholder screens"
```

---

### Task 12: go_router 配置

**Files:**
- Create: `mighty_rabbit/lib/router/app_router.dart`

- [ ] **Step 1: 实现 app_router.dart**

创建 `mighty_rabbit/lib/router/app_router.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mighty_rabbit/features/shell/placeholder_screen.dart';
import 'package:mighty_rabbit/features/shell/shell_scaffold.dart';

class AppRoutes {
  const AppRoutes._();
  static const discover = '/discover';
  static const search = '/search';
  static const publish = '/publish';
  static const messages = '/messages';
  static const me = '/me';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.discover,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navShell) {
          return ShellScaffold(
            currentIndex: navShell.currentIndex,
            onTap: (i) => navShell.goBranch(i, initialLocation: i == navShell.currentIndex),
            child: navShell,
          );
        },
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.discover,
              builder: (_, __) => const PlaceholderScreen(title: '发现'),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.search,
              builder: (_, __) => const PlaceholderScreen(title: '搜索'),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.publish,
              builder: (_, __) => const PlaceholderScreen(title: '发布'),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.messages,
              builder: (_, __) => const PlaceholderScreen(title: '消息（敬请期待）'),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.me,
              builder: (_, __) => const PlaceholderScreen(title: '我的'),
            ),
          ]),
        ],
      ),
    ],
  );
});
```

- [ ] **Step 2: 验证分析**

```bash
cd mighty_rabbit
flutter analyze lib/router
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/router/app_router.dart
git commit -m "feat(router): add go_router with shell branches"
```

---

### Task 13: App 与 main 入口装配

**Files:**
- Create: `mighty_rabbit/lib/app.dart`
- Modify: `mighty_rabbit/lib/main.dart`

- [ ] **Step 1: 实现 app.dart**

创建 `mighty_rabbit/lib/app.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/config/theme.dart';
import 'package:mighty_rabbit/router/app_router.dart';

class MightyRabbitApp extends ConsumerWidget {
  const MightyRabbitApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    return MaterialApp.router(
      title: 'Mighty Rabbit',
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
    );
  }
}
```

- [ ] **Step 2: 覆盖 main.dart**

覆盖 `mighty_rabbit/lib/main.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/app.dart';
import 'package:mighty_rabbit/config/env.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!Env.isConfigured) {
    throw StateError(
        'Missing SUPABASE_URL / SUPABASE_ANON_KEY. Run with --dart-define=... .');
  }

  await initSupabase(url: Env.supabaseUrl, anonKey: Env.supabaseAnonKey);

  runApp(const ProviderScope(child: MightyRabbitApp()));
}
```

- [ ] **Step 3: 验证整体分析通过**

```bash
cd mighty_rabbit
flutter analyze
```

Expected: `No issues found!`

- [ ] **Step 4: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/app.dart mighty_rabbit/lib/main.dart
git commit -m "feat: wire app, router, theme, and supabase bootstrap"
```

---

### Task 14: 冒烟集成测试

**Files:**
- Create: `mighty_rabbit/integration_test/smoke_test.dart`

- [ ] **Step 1: 写集成测试**

创建 `mighty_rabbit/integration_test/smoke_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mighty_rabbit/app.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('App boots, shows 发现 tab, bottom nav switches tabs', (tester) async {
    await initSupabase(
      url: const String.fromEnvironment('SUPABASE_URL'),
      anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
    );

    await tester.pumpWidget(const ProviderScope(child: MightyRabbitApp()));
    await tester.pumpAndSettle();

    expect(find.text('发现'), findsWidgets);

    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    expect(find.textContaining('我的'), findsWidgets);
  });
}
```

- [ ] **Step 2: 启动 Supabase 本地**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
supabase start
```

从输出记录 `anon key`。

- [ ] **Step 3: 跑集成测试**

```bash
cd mighty_rabbit
flutter test integration_test/smoke_test.dart \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=SUPABASE_ANON_KEY=<上一步拿到的 anon key>
```

Expected: `All tests passed!`

- [ ] **Step 4: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/integration_test/smoke_test.dart
git commit -m "test: add smoke integration test for app boot"
```

---

### Task 15: CI 流水线

**Files:**
- Create: `.github/workflows/ci.yml`

- [ ] **Step 1: 写 CI 配置**

创建 `.github/workflows/ci.yml`：

```yaml
name: CI

on:
  push:
    branches: [main]
  pull_request:

jobs:
  flutter:
    name: Flutter analyze + test
    runs-on: ubuntu-latest
    defaults:
      run:
        working-directory: mighty_rabbit
    steps:
      - uses: actions/checkout@v4

      - uses: subosito/flutter-action@v2
        with:
          channel: stable
          flutter-version: "3.22.x"
          cache: true

      - name: Install deps
        run: flutter pub get

      - name: Analyze
        run: flutter analyze

      - name: Test (unit + widget)
        run: |
          flutter test \
            --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
            --dart-define=SUPABASE_ANON_KEY=eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.dummy.dummy

  migrations:
    name: Supabase migrations lint
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: supabase/setup-cli@v1
        with:
          version: latest
      - name: Verify migrations apply cleanly
        run: |
          supabase start
          supabase db reset --local  # 从空库应用全部 migrations
          supabase stop
```

- [ ] **Step 2: 本地验证 YAML 语法**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
python3 -c "import yaml; yaml.safe_load(open('.github/workflows/ci.yml'))"
```

Expected: 无输出表示 YAML 合法。

- [ ] **Step 3: Commit**

```bash
git add .github/workflows/ci.yml
git commit -m "ci: add flutter + migrations pipeline"
```

- [ ] **Step 4: 推送并验证 CI**

```bash
git remote add origin <GitHub 仓库地址>  # 如果还没设置
git push -u origin main
```

前往 GitHub 仓库的 Actions 页观察 `CI` 工作流两个 job 是否绿。
Expected: `flutter` 和 `migrations` job 均通过（绿勾）。

---

### Task 16: 完善 README 与运行说明

**Files:**
- Modify: `README.md`

- [ ] **Step 1: 覆盖 README**

覆盖仓库根 `README.md`：

````markdown
# Mighty Rabbit

读书活动发现 + 预告 + 沉淀 移动端 App（iOS + Android）。

## 技术栈

- Flutter 3.22+
- Supabase (PostgreSQL + Auth + Storage + Realtime)
- Riverpod + go_router

## 本地开发

### 前置

```bash
# 工具
flutter --version       # 3.22+
supabase --version      # latest
docker --version        # Docker Desktop 运行中
```

### 启动 Supabase 本地

```bash
supabase start
```

记下输出中的 `API URL` 和 `anon key`。

### 跑 App

```bash
cd mighty_rabbit
flutter pub get
flutter run \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=SUPABASE_ANON_KEY=<anon key>
```

### 跑测试

```bash
cd mighty_rabbit
flutter test \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=SUPABASE_ANON_KEY=<anon key>
```

## 目录结构

- `mighty_rabbit/` — Flutter 工程
- `supabase/` — 数据库 migration + 本地配置
- `docs/superpowers/` — 产品设计 + 实现计划
- `.github/workflows/` — CI 配置

## 实现计划

- ✅ 计划 1：基础设施（本计划）
- ⏳ 计划 2：认证 + 用户主页
- ⏳ 计划 3：场次核心
- …
````

- [ ] **Step 2: Commit**

```bash
git add README.md
git commit -m "docs: add dev setup instructions to readme"
```

---

## Verification（MVP 基础设施验收）

本计划全部任务完成后，以下应同时成立：

### 功能性验收

- [ ] `flutter analyze` 在 `mighty_rabbit/` 下无任何警告或错误
- [ ] `flutter test` 全绿（所有 widget/unit 测试通过）
- [ ] `flutter run` 能启动 App，底部 5 个 Tab 显示正常并可切换
- [ ] `supabase start` + `supabase migration up --local` 三个 migration 全部成功
- [ ] `supabase db execute --local --query "\dt public.*"` 列出 11 张表（8 MVP + 3 预留）
- [ ] 所有 11 张表 RLS 已开启（`rowsecurity = t`）
- [ ] 集成测试 `smoke_test.dart` 通过（App 启动 + Tab 切换）
- [ ] GitHub Actions CI 两个 job 全绿

### 结构性验收

- [ ] 仓库 git log 清晰，每个 Task 至少一个 commit
- [ ] `lib/` 目录按 `config/core/router/features/` 分层，没有散落代码
- [ ] Supabase 客户端只在 `core/supabase_client.dart` 实例化，应用层不直接访问 `Supabase.instance`
- [ ] 所有 `Env.*` 访问只出现在 `main.dart` 和 `env_test.dart`
- [ ] 预留表 `conversations` / `conversation_members` / `messages` 存在但无 RLS policy（默认拒绝）、无客户端代码引用

### 手测清单

1. 冷启动 App → 停在"发现"占位页（AppBar 显示"发现"）
2. 点"搜索" → 切到"搜索"占位页
3. 点"消息" → 显示"消息（敬请期待）"占位页
4. Kill App → 再次启动 → 状态恢复到"发现"（initialLocation 生效）
5. 切到暗色模式 → App 跟随系统主题切换

---

## 本计划明确不做（推到后续计划）

- ❌ 登录/注册 UI（计划 2）
- ❌ 场次模型 + CRUD（计划 3）
- ❌ 真实业务页面（所有 Tab 都是占位）
- ❌ 推送配置（FCM/APNs，推到计划 5）
- ❌ 双端构建签名（推到计划 8 打磨发布）
- ❌ Fastlane / 自动发版（推到计划 8）
- ❌ 错误监控 / Analytics（推到计划 8）
- ❌ 国际化（MVP 中文先行）
