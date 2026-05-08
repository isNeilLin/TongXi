# Mighty Rabbit — 计划 4：主讲人主页 + 关注 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 实现主讲人主页（Host Profile Page）、关注/取关关系、发现页"关注的主讲人即将开场"section、我的页"我关注的"和"我发布的场次"两个 section。建立可被 Plan 5（推送）/ Plan 6（评分回灌）/ Plan 8（发布打磨）直接复用的 `FollowRepository` 及 provider 家族。

**Architecture:** `follows` 表（Plan 1 已建）为关注关系单一真相源，对 `(follower_id, host_id)` 唯一约束做幂等 follow；关注按钮走 `FollowController`（AsyncNotifier）做 optimistic-free 的 toggle + invalidate；主讲人主页从 `profileByIdProvider`（Plan 2）+ `sessionsByHostProvider`（Plan 3）两个现有 provider 组合出数据；发现页"关注动态"section 用派生 provider `followedHostsUpcomingSessionsProvider`（先拿 hosts 再批量查 sessions）。

**Tech Stack:** Flutter 3.22+ / Dart 3.4+ / supabase_flutter 2.x / flutter_riverpod 2.x / go_router 14.x / PostgreSQL 15

**Dependency:** Plan 1 + Plan 2 + Plan 3 完成，下列前置条件满足：

- Plan 1：11 张表 + RLS，`follows (id, follower_id, host_id, created_at, unique(follower_id, host_id), check(follower_id <> host_id))`
- Plan 2：`lib/features/auth/data/auth_repository.dart`（`authRepositoryProvider`）、`lib/features/auth/application/auth_state_provider.dart`（`currentAuthUserProvider`, `isSignedInProvider`）、`lib/features/profile/data/user_model.dart`（`UserModel`）、`lib/features/profile/data/profile_repository.dart`（`profileByIdProvider`）
- Plan 3：`lib/features/session/data/session_model.dart`（`Session`, `SessionStatus`, `SessionType`）、`lib/features/session/data/session_repository.dart`（`sessionRepositoryProvider`，含 `listByHost(hostId)` 方法）、`lib/features/session/application/session_providers.dart`（`sessionsByHostProvider.family<List<Session>, String>`）、`SessionCard` 可复用 widget、路由 `/session/:id`、`/host/:id`（当前为 `PlaceholderScreen`）、`/discover` 主页 `DiscoverPage`

**Out of Scope（明确推迟）：**

- ❌ 主讲人平均评分（Plan 6 计算 ratings 加权平均并填入 Host Page 的"评分"位置，本计划仅放占位文本"暂无评分"）
- ❌ 关注的人发新场次时推送（Plan 5 会消费本计划产出的 `hostsIFollowProvider` 触发 FCM/APNs）
- ❌ 私信（架构预留，本计划不做；后续在 Host Page 上加"私信"按钮由专门计划处理）
- ❌ 关注列表分页（MVP 关注数 < 200，一次拉完；Plan 8 若发现性能问题再加分页）
- ❌ 主讲人举报 / 拉黑 / 屏蔽（计划 8 合规阶段）

---

## File Structure

```
mighty_rabbit/lib/
├── features/
│   └── follow/                                  # 本计划新增
│       ├── application/
│       │   ├── follow_controller.dart           # AsyncNotifier：toggle 关注
│       │   └── follow_providers.dart            # isFollowing / followerCount / hostsIFollow / followedHostsUpcomingSessions
│       ├── data/
│       │   └── follow_repository.dart           # supabase.from('follows').*
│       └── presentation/
│           └── widgets/
│               └── follow_button.dart           # 未登录跳登录；登录 toggle
├── features/
│   └── host/                                    # 本计划新增
│       └── presentation/
│           ├── host_profile_page.dart           # /host/:id
│           └── widgets/
│               └── host_header.dart             # 头像+昵称+bio+统计+FollowButton
├── features/
│   └── discover/                                # Plan 3 已建
│       └── presentation/
│           └── widgets/
│               └── followed_sessions_section.dart  # 本计划新增：关注动态 section
├── features/
│   └── profile/                                 # Plan 2 已建
│       └── presentation/
│           ├── my_profile_page.dart             # 本计划修改：加两个 section
│           └── widgets/
│               ├── followed_hosts_strip.dart    # 本计划新增：横滑头像条
│               └── my_sessions_section.dart     # 本计划新增：我发布的场次
└── router/
    └── app_router.dart                          # 修改：/host/:id 换成 HostProfilePage
```

**新增文件责任：**

- `follow_repository.dart`：所有 `supabase.from('follows').*` 调用集中在此；其他层只调 repository
- `follow_providers.dart`：5 个 provider（`followRepositoryProvider` / `isFollowingProvider` / `followerCountProvider` / `hostsIFollowProvider` / `followedHostsUpcomingSessionsProvider`）
- `follow_controller.dart`：封装 toggle 的 loading / error；成功时 invalidate 相关 provider
- `follow_button.dart`：`ConsumerWidget`；未登录 → 跳 `/login`；登录 → 调 controller
- `host_profile_page.dart`：组合 `profileByIdProvider` + `sessionsByHostProvider` + `followerCountProvider` + `FollowButton`
- `host_header.dart`：头像/昵称/bio/粉丝数/场次数/评分占位/关注按钮（本人则显示"编辑资料"）
- `followed_sessions_section.dart`：发现页顶部"关注的主讲人即将开场"section；未登录或空态隐藏
- `followed_hosts_strip.dart`：横滑头像+昵称列表，点头像跳 `/host/:id`
- `my_sessions_section.dart`：调 `sessionsByHostProvider(myId)`，空时隐藏

---

## Tasks

### Task 1: FollowRepository

**Files:**
- Create: `mighty_rabbit/lib/features/follow/data/follow_repository.dart`
- Create: `mighty_rabbit/test/features/follow/data/follow_repository_test.dart`

- [ ] **Step 1: 先写测试骨架**

创建 `mighty_rabbit/test/features/follow/data/follow_repository_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/features/follow/data/follow_repository.dart';

void main() {
  group('FollowRepository signature contract', () {
    test('exposes expected async methods', () {
      // 纯签名校验，避免在单测里真连 Supabase；E2E 在 Task 10 的 integration test 里覆盖
      const repo = FollowRepository();
      expect(repo.follow, isA<Function>());
      expect(repo.unfollow, isA<Function>());
      expect(repo.isFollowing, isA<Function>());
      expect(repo.followerCount, isA<Function>());
      expect(repo.hostsIFollow, isA<Function>());
    });
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

```bash
cd mighty_rabbit
flutter test test/features/follow/data/follow_repository_test.dart
```

Expected: 编译失败，`FollowRepository` 未定义。

- [ ] **Step 3: 实现 follow_repository.dart**

创建 `mighty_rabbit/lib/features/follow/data/follow_repository.dart`：

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';
import 'package:mighty_rabbit/features/auth/data/auth_repository.dart';

class FollowRepository {
  const FollowRepository();

  /// 关注某主讲人。幂等：唯一约束 (follower_id, host_id) 冲突时 swallow。
  Future<void> follow(String hostId) async {
    final me = supabase.auth.currentUser;
    if (me == null) {
      throw StateError('Must be signed in to follow');
    }
    if (me.id == hostId) {
      throw ArgumentError('Cannot follow self');
    }
    await supabase.from('follows').upsert(
      {'follower_id': me.id, 'host_id': hostId},
      onConflict: 'follower_id,host_id',
      ignoreDuplicates: true,
    );
  }

  /// 取关。幂等：不存在时也不报错。
  Future<void> unfollow(String hostId) async {
    final me = supabase.auth.currentUser;
    if (me == null) {
      throw StateError('Must be signed in to unfollow');
    }
    await supabase
        .from('follows')
        .delete()
        .eq('follower_id', me.id)
        .eq('host_id', hostId);
  }

  /// 当前用户是否关注了 hostId。未登录返回 false。
  Future<bool> isFollowing(String hostId) async {
    final me = supabase.auth.currentUser;
    if (me == null) return false;
    final rows = await supabase
        .from('follows')
        .select('id')
        .eq('follower_id', me.id)
        .eq('host_id', hostId)
        .limit(1);
    return (rows as List).isNotEmpty;
  }

  /// hostId 的粉丝数。
  Future<int> followerCount(String hostId) async {
    final res = await supabase
        .from('follows')
        .select('id')
        .eq('host_id', hostId)
        .count();
    return res.count;
  }

  /// 当前用户关注的所有 host_id。未登录返回空列表。
  Future<List<String>> hostsIFollow() async {
    final me = supabase.auth.currentUser;
    if (me == null) return const [];
    final rows = await supabase
        .from('follows')
        .select('host_id')
        .eq('follower_id', me.id);
    return [
      for (final r in rows as List) r['host_id'] as String,
    ];
  }
}

final followRepositoryProvider = Provider<FollowRepository>((ref) {
  // 通过 ref.watch(authRepositoryProvider) 确保 auth 层存在；repository 本身无依赖状态
  ref.watch(authRepositoryProvider);
  return const FollowRepository();
});
```

- [ ] **Step 4: 跑测试确认通过**

```bash
flutter test test/features/follow/data/follow_repository_test.dart
```

Expected: `All tests passed!`

- [ ] **Step 5: 验证分析**

```bash
flutter analyze lib/features/follow/data
```

Expected: `No issues found!`

- [ ] **Step 6: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/follow/data/follow_repository.dart mighty_rabbit/test/features/follow/data/follow_repository_test.dart
git commit -m "feat(follow): add follow repository"
```

---

### Task 2: Follow Providers

**Files:**
- Create: `mighty_rabbit/lib/features/follow/application/follow_providers.dart`

- [ ] **Step 1: 实现 follow_providers.dart**

创建 `mighty_rabbit/lib/features/follow/application/follow_providers.dart`：

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/features/auth/application/auth_state_provider.dart';
import 'package:mighty_rabbit/features/follow/data/follow_repository.dart';
import 'package:mighty_rabbit/features/session/application/session_providers.dart';
import 'package:mighty_rabbit/features/session/data/session_model.dart';

/// 当前用户是否关注了 hostId。未登录时恒为 false。Reactive：auth 状态变化时重建。
final isFollowingProvider =
    FutureProvider.family<bool, String>((ref, hostId) async {
  ref.watch(currentAuthUserProvider); // 登录状态变化时重算
  return ref.watch(followRepositoryProvider).isFollowing(hostId);
});

/// hostId 的粉丝数。
final followerCountProvider =
    FutureProvider.family<int, String>((ref, hostId) async {
  return ref.watch(followRepositoryProvider).followerCount(hostId);
});

/// 当前用户关注的所有 host_id。未登录返回空列表。
final hostsIFollowProvider = FutureProvider<List<String>>((ref) async {
  ref.watch(currentAuthUserProvider); // 登录状态变化时重算
  return ref.watch(followRepositoryProvider).hostsIFollow();
});

/// 我关注的 hosts 未来 7 天内的 sessions，按 start_at 升序。
/// 未登录或无关注 host 或无 upcoming session → 返回空列表。
final followedHostsUpcomingSessionsProvider =
    FutureProvider<List<Session>>((ref) async {
  final hostIds = await ref.watch(hostsIFollowProvider.future);
  if (hostIds.isEmpty) return const [];

  final now = DateTime.now();
  final weekLater = now.add(const Duration(days: 7));

  // 并行拉每个 host 的 sessions（MVP 关注数不多，避免做 server-side in 查询跟 Plan 3 repo 耦合）
  final lists = await Future.wait([
    for (final id in hostIds) ref.watch(sessionsByHostProvider(id).future),
  ]);

  final merged = <Session>[
    for (final list in lists)
      ...list.where((s) =>
          s.status == SessionStatus.scheduled &&
          s.startAt.isAfter(now) &&
          s.startAt.isBefore(weekLater)),
  ];
  merged.sort((a, b) => a.startAt.compareTo(b.startAt));
  return merged;
});
```

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/follow/application
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/follow/application/follow_providers.dart
git commit -m "feat(follow): add follow state providers"
```

---

### Task 3: FollowController

**Files:**
- Create: `mighty_rabbit/lib/features/follow/application/follow_controller.dart`

- [ ] **Step 1: 实现 follow_controller.dart**

创建 `mighty_rabbit/lib/features/follow/application/follow_controller.dart`：

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/features/follow/application/follow_providers.dart';
import 'package:mighty_rabbit/features/follow/data/follow_repository.dart';

/// 负责 follow/unfollow 的 toggle；成功后 invalidate 相关 family。
class FollowController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  /// Toggle 关注状态。返回是否最终处于"已关注"。
  Future<bool> toggle(String hostId) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      final repo = ref.read(followRepositoryProvider);
      final already = await repo.isFollowing(hostId);
      if (already) {
        await repo.unfollow(hostId);
        return false;
      } else {
        await repo.follow(hostId);
        return true;
      }
    });
    if (result.hasError) {
      state = AsyncError(result.error!, result.stackTrace ?? StackTrace.current);
      return false;
    }
    // 成功：刷新该 host 的关注状态、粉丝数，以及我关注的 host 列表（影响发现页 section）
    ref.invalidate(isFollowingProvider(hostId));
    ref.invalidate(followerCountProvider(hostId));
    ref.invalidate(hostsIFollowProvider);
    ref.invalidate(followedHostsUpcomingSessionsProvider);
    state = const AsyncData(null);
    return result.value ?? false;
  }
}

final followControllerProvider =
    AsyncNotifierProvider<FollowController, void>(FollowController.new);
```

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/follow/application/follow_controller.dart
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/follow/application/follow_controller.dart
git commit -m "feat(follow): add follow controller"
```

---

### Task 4: FollowButton widget

**Files:**
- Create: `mighty_rabbit/lib/features/follow/presentation/widgets/follow_button.dart`

- [ ] **Step 1: 实现 FollowButton**

创建 `mighty_rabbit/lib/features/follow/presentation/widgets/follow_button.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mighty_rabbit/features/auth/application/auth_state_provider.dart';
import 'package:mighty_rabbit/features/follow/application/follow_controller.dart';
import 'package:mighty_rabbit/features/follow/application/follow_providers.dart';

/// 关注按钮。未登录时点击跳 /login；登录时切换 follow/unfollow。
/// 不负责"本人主页不显示"的决策 —— 由上层容器判断是否渲染本组件。
class FollowButton extends ConsumerWidget {
  const FollowButton({required this.hostId, super.key});

  final String hostId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn = ref.watch(isSignedInProvider);
    final isFollowingAsync = ref.watch(isFollowingProvider(hostId));
    final toggleState = ref.watch(followControllerProvider);
    final busy = toggleState.isLoading;

    return isFollowingAsync.when(
      loading: () => const SizedBox(
        width: 80,
        height: 36,
        child: Center(
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (e, _) => OutlinedButton(
        onPressed: () => ref.invalidate(isFollowingProvider(hostId)),
        child: const Text('重试'),
      ),
      data: (following) {
        final label = !signedIn
            ? '关注'
            : (following ? '已关注' : '关注');
        final onPressed = busy
            ? null
            : () async {
                if (!signedIn) {
                  context.push('/login');
                  return;
                }
                await ref.read(followControllerProvider.notifier).toggle(hostId);
                final err = ref.read(followControllerProvider).error;
                if (err != null && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('操作失败：$err')),
                  );
                }
              };
        if (following && signedIn) {
          return OutlinedButton(onPressed: onPressed, child: Text(label));
        }
        return FilledButton(onPressed: onPressed, child: Text(label));
      },
    );
  }
}
```

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/follow/presentation
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/follow/presentation/widgets/follow_button.dart
git commit -m "feat(follow): add follow button widget"
```

---

### Task 5: HostHeader widget

**Files:**
- Create: `mighty_rabbit/lib/features/host/presentation/widgets/host_header.dart`

- [ ] **Step 1: 实现 HostHeader**

创建 `mighty_rabbit/lib/features/host/presentation/widgets/host_header.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mighty_rabbit/features/auth/application/auth_state_provider.dart';
import 'package:mighty_rabbit/features/follow/application/follow_providers.dart';
import 'package:mighty_rabbit/features/follow/presentation/widgets/follow_button.dart';
import 'package:mighty_rabbit/features/profile/data/user_model.dart';
import 'package:mighty_rabbit/features/session/application/session_providers.dart';

/// 主讲人主页顶部信息块。
class HostHeader extends ConsumerWidget {
  const HostHeader({required this.host, super.key});

  final UserModel host;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentAuthUserProvider);
    final isSelf = me?.id == host.id;
    final followerCountAsync = ref.watch(followerCountProvider(host.id));
    final sessionsAsync = ref.watch(sessionsByHostProvider(host.id));

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 36,
                backgroundImage: host.avatarUrl != null
                    ? NetworkImage(host.avatarUrl!)
                    : null,
                child: host.avatarUrl == null
                    ? const Icon(Icons.person, size: 36)
                    : null,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(host.nickname,
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 4),
                    if (host.bio != null && host.bio!.isNotEmpty)
                      Text(host.bio!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _Stat(
                label: '粉丝',
                value: followerCountAsync.when(
                  data: (n) => '$n',
                  loading: () => '…',
                  error: (_, __) => '-',
                ),
              ),
              const SizedBox(width: 24),
              _Stat(
                label: '场次',
                value: sessionsAsync.when(
                  data: (list) => '${list.length}',
                  loading: () => '…',
                  error: (_, __) => '-',
                ),
              ),
              const SizedBox(width: 24),
              const _Stat(label: '评分', value: '暂无评分'),
            ],
          ),
          const SizedBox(height: 16),
          if (isSelf)
            OutlinedButton(
              onPressed: () => context.push('/me/edit'),
              child: const Text('编辑资料'),
            )
          else
            FollowButton(hostId: host.id),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: Theme.of(context).textTheme.titleMedium),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
```

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/host/presentation/widgets/host_header.dart
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/host/presentation/widgets/host_header.dart
git commit -m "feat(host): add host header widget"
```

---

### Task 6: HostProfilePage

**Files:**
- Create: `mighty_rabbit/lib/features/host/presentation/host_profile_page.dart`

- [ ] **Step 1: 实现 HostProfilePage**

创建 `mighty_rabbit/lib/features/host/presentation/host_profile_page.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/features/host/presentation/widgets/host_header.dart';
import 'package:mighty_rabbit/features/profile/data/profile_repository.dart';
import 'package:mighty_rabbit/features/session/application/session_providers.dart';
import 'package:mighty_rabbit/features/session/data/session_model.dart';
import 'package:mighty_rabbit/features/session/presentation/widgets/session_card.dart';

class HostProfilePage extends ConsumerWidget {
  const HostProfilePage({required this.hostId, super.key});

  final String hostId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileByIdProvider(hostId));
    final sessionsAsync = ref.watch(sessionsByHostProvider(hostId));

    return Scaffold(
      appBar: AppBar(title: const Text('主讲人主页')),
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (host) {
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(profileByIdProvider(hostId));
              ref.invalidate(sessionsByHostProvider(hostId));
            },
            child: sessionsAsync.when(
              loading: () => ListView(children: [HostHeader(host: host)]),
              error: (e, _) => ListView(children: [
                HostHeader(host: host),
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('场次加载失败：$e'),
                ),
              ]),
              data: (all) {
                final now = DateTime.now();
                final upcoming = all
                    .where((s) =>
                        s.status == SessionStatus.scheduled &&
                        s.startAt.isAfter(now))
                    .toList()
                  ..sort((a, b) => a.startAt.compareTo(b.startAt));
                final ended = all
                    .where((s) => s.status == SessionStatus.ended)
                    .toList()
                  ..sort((a, b) => b.startAt.compareTo(a.startAt));

                return ListView(
                  children: [
                    HostHeader(host: host),
                    const Divider(height: 1),
                    _SectionTitle(title: '即将举办（${upcoming.length}）'),
                    if (upcoming.isEmpty)
                      const _EmptyHint(text: '暂无即将举办的场次'),
                    for (final s in upcoming) SessionCard(session: s),
                    const Divider(height: 1),
                    _SectionTitle(title: '已结束（${ended.length}）'),
                    if (ended.isEmpty) const _EmptyHint(text: '暂无历史场次'),
                    for (final s in ended) SessionCard(session: s),
                    const SizedBox(height: 32),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
      ),
    );
  }
}
```

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/host
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/host/presentation/host_profile_page.dart
git commit -m "feat(host): add host profile page"
```

---

### Task 7: Router 接入 HostProfilePage

**Files:**
- Modify: `mighty_rabbit/lib/router/app_router.dart`

- [ ] **Step 1: 打开 app_router.dart，定位 `/host/:id` 占位 builder**

Plan 3 中该路由为 `PlaceholderScreen(title: '主讲人')`（或等价占位）。

- [ ] **Step 2: 替换 import 与 builder**

在 `lib/router/app_router.dart` 顶部 import 段加入：

```dart
import 'package:mighty_rabbit/features/host/presentation/host_profile_page.dart';
```

找到 `/host/:id` 的 `GoRoute`，将其 builder 从占位替换为：

```dart
GoRoute(
  path: '/host/:id',
  builder: (context, state) =>
      HostProfilePage(hostId: state.pathParameters['id']!),
),
```

- [ ] **Step 3: 验证**

```bash
cd mighty_rabbit
flutter analyze
```

Expected: `No issues found!`

- [ ] **Step 4: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/router/app_router.dart
git commit -m "feat(router): wire host profile page"
```

---

### Task 8: FollowedSessionsSection（发现页关注动态）

**Files:**
- Create: `mighty_rabbit/lib/features/discover/presentation/widgets/followed_sessions_section.dart`
- Modify: `mighty_rabbit/lib/features/discover/presentation/discover_page.dart`（Plan 3 产物）

- [ ] **Step 1: 实现 FollowedSessionsSection**

创建 `mighty_rabbit/lib/features/discover/presentation/widgets/followed_sessions_section.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/features/auth/application/auth_state_provider.dart';
import 'package:mighty_rabbit/features/follow/application/follow_providers.dart';
import 'package:mighty_rabbit/features/session/presentation/widgets/session_card.dart';

/// 发现页顶部"关注的主讲人即将开场"section。
/// - 未登录：整个 section 隐藏
/// - 无关注 host / 无 upcoming：隐藏
/// - 加载 / 错误：隐藏（避免顶部抖动影响首屏）
class FollowedSessionsSection extends ConsumerWidget {
  const FollowedSessionsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn = ref.watch(isSignedInProvider);
    if (!signedIn) return const SizedBox.shrink();

    final sessionsAsync = ref.watch(followedHostsUpcomingSessionsProvider);
    return sessionsAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (sessions) {
        if (sessions.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                '关注的主讲人即将开场',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final s in sessions) SessionCard(session: s),
            const Divider(height: 24),
          ],
        );
      },
    );
  }
}
```

- [ ] **Step 2: 在 DiscoverPage 顶部挂上 section**

打开 `mighty_rabbit/lib/features/discover/presentation/discover_page.dart`（Plan 3 产物），在主时间线 `ListView` 的 `children` 最前面插入：

```dart
import 'package:mighty_rabbit/features/discover/presentation/widgets/followed_sessions_section.dart';

// ... ListView(children: [
//   const FollowedSessionsSection(),  // <-- 新增这一行作为第 0 项
//   ...existingChildren,
// ])
```

具体接入位置：找到 `DiscoverPage` 的 `build` 方法里构建首页列表的地方（Plan 3 应该是 `ListView` 或 `CustomScrollView`），在列表 children 的最前插入 `const FollowedSessionsSection()`。若 Plan 3 使用 `CustomScrollView` + `SliverList`，则改为在前面插入一个 `SliverToBoxAdapter(child: FollowedSessionsSection())`。

- [ ] **Step 3: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/discover
```

Expected: `No issues found!`

- [ ] **Step 4: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/discover
git commit -m "feat(discover): add followed hosts upcoming section"
```

---

### Task 9: MyProfilePage 新增两个 section

**Files:**
- Create: `mighty_rabbit/lib/features/profile/presentation/widgets/followed_hosts_strip.dart`
- Create: `mighty_rabbit/lib/features/profile/presentation/widgets/my_sessions_section.dart`
- Modify: `mighty_rabbit/lib/features/profile/presentation/my_profile_page.dart`

- [ ] **Step 1: 实现 FollowedHostsStrip**

创建 `mighty_rabbit/lib/features/profile/presentation/widgets/followed_hosts_strip.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mighty_rabbit/features/follow/application/follow_providers.dart';
import 'package:mighty_rabbit/features/profile/data/profile_repository.dart';

/// "我关注的"横滑条。头像 + 昵称，点头像跳 /host/:id。
class FollowedHostsStrip extends ConsumerWidget {
  const FollowedHostsStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final idsAsync = ref.watch(hostsIFollowProvider);
    return idsAsync.when(
      loading: () => const SizedBox(
        height: 96,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Text('加载失败：$e'),
      ),
      data: (ids) {
        if (ids.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Text('还没关注任何主讲人'),
          );
        }
        return SizedBox(
          height: 104,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: ids.length,
            separatorBuilder: (_, __) => const SizedBox(width: 16),
            itemBuilder: (context, i) => _HostAvatarTile(hostId: ids[i]),
          ),
        );
      },
    );
  }
}

class _HostAvatarTile extends ConsumerWidget {
  const _HostAvatarTile({required this.hostId});

  final String hostId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileByIdProvider(hostId));
    return profileAsync.when(
      loading: () => const SizedBox(
        width: 64,
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (_, __) => const SizedBox(width: 64),
      data: (u) => GestureDetector(
        onTap: () => context.push('/host/${u.id}'),
        child: SizedBox(
          width: 64,
          child: Column(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundImage:
                    u.avatarUrl != null ? NetworkImage(u.avatarUrl!) : null,
                child: u.avatarUrl == null ? const Icon(Icons.person) : null,
              ),
              const SizedBox(height: 6),
              Text(
                u.nickname,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
```

- [ ] **Step 2: 实现 MySessionsSection**

创建 `mighty_rabbit/lib/features/profile/presentation/widgets/my_sessions_section.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/features/auth/application/auth_state_provider.dart';
import 'package:mighty_rabbit/features/session/application/session_providers.dart';
import 'package:mighty_rabbit/features/session/presentation/widgets/session_card.dart';

/// "我发布的场次" section。未做过主讲人（list 为空）时整块隐藏。
class MySessionsSection extends ConsumerWidget {
  const MySessionsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentAuthUserProvider);
    if (me == null) return const SizedBox.shrink();

    final sessionsAsync = ref.watch(sessionsByHostProvider(me.id));
    return sessionsAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (list) {
        if (list.isEmpty) return const SizedBox.shrink();
        final sorted = [...list]
          ..sort((a, b) => b.startAt.compareTo(a.startAt));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
              child: Text(
                '我发布的场次',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final s in sorted) SessionCard(session: s),
          ],
        );
      },
    );
  }
}
```

- [ ] **Step 3: 修改 MyProfilePage，接入两个 section**

打开 `mighty_rabbit/lib/features/profile/presentation/my_profile_page.dart`（Plan 2 产物）。在 import 段加入：

```dart
import 'package:mighty_rabbit/features/profile/presentation/widgets/followed_hosts_strip.dart';
import 'package:mighty_rabbit/features/profile/presentation/widgets/my_sessions_section.dart';
```

在已登录分支的 `ListView` children 中，现有头像/昵称/bio 之后加入：

```dart
const SizedBox(height: 24),
const Divider(),
Padding(
  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
  child: Text('我关注的', style: Theme.of(context).textTheme.titleMedium),
),
const FollowedHostsStrip(),
const Divider(),
const MySessionsSection(),
const SizedBox(height: 32),
```

- [ ] **Step 4: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/profile
```

Expected: `No issues found!`

- [ ] **Step 5: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/profile/presentation
git commit -m "feat(profile): add followed hosts strip and my sessions section"
```

---

### Task 10: Widget test — FollowButton 交互

**Files:**
- Create: `mighty_rabbit/test/features/follow/presentation/follow_button_test.dart`

- [ ] **Step 1: 写 widget 测试**

创建 `mighty_rabbit/test/features/follow/presentation/follow_button_test.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mighty_rabbit/features/auth/application/auth_state_provider.dart';
import 'package:mighty_rabbit/features/follow/application/follow_controller.dart';
import 'package:mighty_rabbit/features/follow/application/follow_providers.dart';
import 'package:mighty_rabbit/features/follow/data/follow_repository.dart';
import 'package:mighty_rabbit/features/follow/presentation/widgets/follow_button.dart';

class _FakeRepo implements FollowRepository {
  _FakeRepo({bool following = false}) : _following = following;

  bool _following;
  int followCalls = 0;
  int unfollowCalls = 0;

  @override
  Future<void> follow(String hostId) async {
    followCalls++;
    _following = true;
  }

  @override
  Future<void> unfollow(String hostId) async {
    unfollowCalls++;
    _following = false;
  }

  @override
  Future<bool> isFollowing(String hostId) async => _following;

  @override
  Future<int> followerCount(String hostId) async => _following ? 1 : 0;

  @override
  Future<List<String>> hostsIFollow() async =>
      _following ? const ['host-1'] : const [];
}

Widget _wrap(Widget child, {required List<Override> overrides}) {
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (_, __) => Scaffold(body: child)),
      GoRoute(
        path: '/login',
        builder: (_, __) =>
            const Scaffold(body: Center(child: Text('LOGIN_PAGE'))),
      ),
    ],
  );
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  testWidgets('未登录时点击跳 /login', (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(_wrap(
      const FollowButton(hostId: 'host-1'),
      overrides: [
        followRepositoryProvider.overrideWithValue(repo),
        isSignedInProvider.overrideWith((_) => false),
      ],
    ));
    await tester.pumpAndSettle();

    expect(find.text('关注'), findsOneWidget);
    await tester.tap(find.text('关注'));
    await tester.pumpAndSettle();

    expect(find.text('LOGIN_PAGE'), findsOneWidget);
    expect(repo.followCalls, 0);
  });

  testWidgets('已登录未关注 → 点击 toggle 为已关注', (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(_wrap(
      const FollowButton(hostId: 'host-1'),
      overrides: [
        followRepositoryProvider.overrideWithValue(repo),
        isSignedInProvider.overrideWith((_) => true),
      ],
    ));
    await tester.pumpAndSettle();

    expect(find.text('关注'), findsOneWidget);
    await tester.tap(find.text('关注'));
    await tester.pumpAndSettle();

    expect(repo.followCalls, 1);
    expect(find.text('已关注'), findsOneWidget);
  });

  testWidgets('已关注 → 点击 toggle 为未关注', (tester) async {
    final repo = _FakeRepo(following: true);
    await tester.pumpWidget(_wrap(
      const FollowButton(hostId: 'host-1'),
      overrides: [
        followRepositoryProvider.overrideWithValue(repo),
        isSignedInProvider.overrideWith((_) => true),
      ],
    ));
    await tester.pumpAndSettle();

    expect(find.text('已关注'), findsOneWidget);
    await tester.tap(find.text('已关注'));
    await tester.pumpAndSettle();

    expect(repo.unfollowCalls, 1);
    expect(find.text('关注'), findsOneWidget);
  });
}
```

- [ ] **Step 2: 跑测试**

```bash
cd mighty_rabbit
flutter test test/features/follow/presentation/follow_button_test.dart
```

Expected: `All tests passed!`（3 tests）

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/test/features/follow/presentation/follow_button_test.dart
git commit -m "test(follow): add follow button widget tests"
```

---

### Task 11: Integration test — 跨用户关注动态

**Files:**
- Create: `mighty_rabbit/integration_test/follow_flow_test.dart`

- [ ] **Step 1: 准备本地 test OTP（两位用户）**

打开 `supabase/config.toml`，在 `[auth.sms.test_otp]` 段补全：

```toml
[auth.sms.test_otp]
13812345678 = "123456"
13800000002 = "222222"
```

重启 Supabase：

```bash
cd /Users/neil/Documents/projects/personal/demo-01
supabase stop
supabase start
```

- [ ] **Step 2: 写 integration test**

创建 `mighty_rabbit/integration_test/follow_flow_test.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mighty_rabbit/app.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';

Future<String> _signIn({
  required WidgetTester tester,
  required String phone,
  required String code,
}) async {
  await tester.tap(find.text('我的'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('登录 / 注册'));
  await tester.pumpAndSettle();

  await tester.enterText(find.byType(TextFormField).first, phone);
  await tester.tap(find.text('获取验证码'));
  await tester.pumpAndSettle();

  await tester.enterText(find.byType(TextField).first, code);
  await tester.pumpAndSettle(const Duration(seconds: 2));

  return supabase.auth.currentUser!.id;
}

Future<void> _signOut() async {
  await supabase.auth.signOut();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initSupabase(
      url: const String.fromEnvironment('SUPABASE_URL'),
      anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
    );
  });

  testWidgets(
    'UserA 关注 UserB → UserB 发场次 → UserA 在发现页顶部看到',
    (tester) async {
      await _signOut();

      // --- UserB 登录并发一场 upcoming session ---
      await tester.pumpWidget(const ProviderScope(child: MightyRabbitApp()));
      await tester.pumpAndSettle();
      final userBId =
          await _signIn(tester: tester, phone: '+8613800000002', code: '222222');

      final startAt =
          DateTime.now().add(const Duration(days: 2)).toIso8601String();
      await supabase.from('sessions').insert({
        'host_id': userBId,
        'book_title': '被观察者',
        'topic': '测试主题',
        'start_at': startAt,
        'duration_min': 60,
        'external_url': 'https://meet.example.com/abc',
        'category': '社科',
        'status': 'scheduled',
        'session_type': 'external',
      });

      await _signOut();

      // --- UserA 登录 ---
      await tester.pumpWidget(const ProviderScope(child: MightyRabbitApp()));
      await tester.pumpAndSettle();
      await _signIn(tester: tester, phone: '+8613812345678', code: '123456');

      // --- UserA 去 UserB 的主页点关注 ---
      // 直接通过 context.go 不容易；用 DB 直插 follow 模拟点击副作用，
      // 或跑 DiscoverPage 点击入口。MVP integration 这里走直插路径，
      // 保证断言"关注后发现页出现 UserB 的场次"
      await supabase.from('follows').insert({
        'follower_id': supabase.auth.currentUser!.id,
        'host_id': userBId,
      });

      // --- 切回发现页验证 section 出现 ---
      await tester.tap(find.text('发现'));
      await tester.pumpAndSettle(const Duration(seconds: 2));

      // 下拉刷新触发 provider 重算
      await tester.drag(find.byType(CustomScrollView).first,
          const Offset(0, 300));
      await tester.pumpAndSettle(const Duration(seconds: 2));

      expect(find.text('关注的主讲人即将开场'), findsOneWidget);
      expect(find.text('被观察者'), findsOneWidget);
    },
  );
}
```

> 说明：本测试使用 DB 直插 `follows` 行模拟"关注点击"，目的是验证 `followedHostsUpcomingSessionsProvider` 的端到端正确性（即"关注 → 发现页能看到"）。FollowButton 自身的交互由 Task 10 的 widget test 覆盖。

- [ ] **Step 3: 跑测试**

```bash
cd mighty_rabbit
flutter test integration_test/follow_flow_test.dart \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=SUPABASE_ANON_KEY=<本地 anon key>
```

Expected: `All tests passed!`

- [ ] **Step 4: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/integration_test/follow_flow_test.dart supabase/config.toml
git commit -m "test(follow): add cross-user follow discover integration test"
```

---

## Verification（计划 4 总验收）

### 功能性

- [ ] `flutter analyze` 在 `mighty_rabbit/` 下无任何警告或错误
- [ ] `flutter test` 全绿，含 `follow_repository_test.dart`（5 个签名断言）和 `follow_button_test.dart`（3 个交互断言）
- [ ] `flutter test integration_test/follow_flow_test.dart` 通过
- [ ] CI 推送后依然绿

### 结构性

- [ ] `supabase.from('follows').*` 的调用只出现在 `follow_repository.dart`
- [ ] 业务层（widget / page）不直接引用 `Supabase.instance` 或 `supabase.from`
- [ ] `FollowButton` / `HostHeader` / `HostProfilePage` 三层无状态（只持有 `hostId` / `UserModel`）；业务状态在 Riverpod
- [ ] `/host/:id` 路由 builder 指向 `HostProfilePage`（非 `PlaceholderScreen`）
- [ ] `hostsIFollowProvider` 有稳定导出位置（`features/follow/application/follow_providers.dart`），Plan 5 可直接 `ref.watch`

### 手测清单

以下在开发机（配合本地 Supabase + test OTP `+8613812345678`/`123456`、`+8613800000002`/`222222`）手动跑：

1. 冷启动 → 未登录 → 进入任意 Host 主页 → 点"关注" → 跳 /login（redirect 生效）
2. 用 A 登录 → 进入 B 的主页 → 粉丝数显示 0、评分显示"暂无评分"
3. 点"关注" → 按钮变"已关注" + 粉丝数变 1 + 我的页出现"我关注的"条目
4. 再点"已关注" → 按钮变"关注" + 粉丝数归 0 + 我的页"我关注的"消失
5. A 登录 → 关注 B → B 发一场 3 天后的 session → A 切回发现页顶部出现"关注的主讲人即将开场"section 含该场次
6. 进自己主页 → 不显示 FollowButton，显示"编辑资料"按钮
7. 自己未发过场次 → 我的页不出现"我发布的场次" section；发过一场后刷新 → 出现该 section 并按 start_at desc 排

---

## 本计划明确不做（推到后续计划）

- ❌ 主讲人平均评分真实计算（Plan 6 — `ratings` 加权平均并填入 Host Header 的评分位置）
- ❌ 关注的主讲人发新场时的推送通知（Plan 5 — 消费本计划的 `hostsIFollowProvider` + FCM/APNs）
- ❌ 私信入口 / 消息 Tab 真实实装（仍用 Plan 1 的预留表 + 占位页；专门计划处理）
- ❌ 关注列表分页 / 无限滚动（Plan 8 性能打磨阶段按实测数据决定）
- ❌ "互相关注"/"我的粉丝"列表（MVP 不做，关注是单向动作）
- ❌ 关注动态的未读红点 / 聚合通知中心（Plan 5 推送时再做）
- ❌ 主讲人举报 / 拉黑 / 屏蔽（Plan 8 合规）
