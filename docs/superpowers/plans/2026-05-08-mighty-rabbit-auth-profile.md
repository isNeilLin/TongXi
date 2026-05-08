# Mighty Rabbit — 计划 2：认证 + 用户主页 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 接入 Supabase Auth 手机号 OTP 登录，用户注册后自动建业务资料行；实现完整的"我的"Tab（查看/编辑/登出/换头像）；通过路由守卫对需登录路由做重定向。

**Architecture:** Supabase Auth 的 `auth.users` 为身份源，通过 Postgres `AFTER INSERT` 触发器在业务表 `public.users` 自动建对应行；Flutter 端用 Riverpod `StreamProvider` 订阅 `onAuthStateChange`；`go_router` 的 `redirect` 拦截未登录访问我的页面；资料修改走 REST，头像通过 Supabase Storage `avatars` bucket。

**Tech Stack:** supabase_flutter 2.x Auth + Storage / flutter_riverpod 2.x / go_router redirect / image_picker / PostgreSQL 触发器

**Dependency:** 计划 1（基础设施）完成，下列前置条件满足：
- `public.users` / `sessions` / ... / `messages` 11 张表 + RLS 已就绪
- Flutter Shell + go_router + Supabase 客户端已装配
- 底部 Tab 中的"我的"为 `PlaceholderScreen`

**Out of Scope（明确推迟）：**
- ❌ Apple Sign-In、Google Sign-In（需 Apple Developer 账号 + OAuth 证书，推到计划 8 打磨发布一起处理）
- ❌ 密码登录（MVP 只用 OTP）
- ❌ 账号注销 / 封禁 / 实名制（MVP 后运营需求触发时做）

---

## File Structure

```
mighty_rabbit/lib/
├── features/
│   └── auth/
│       ├── application/
│       │   ├── auth_controller.dart           # OTP 发起/验证
│       │   └── auth_state_provider.dart       # 全局 auth 状态 Stream
│       ├── data/
│       │   └── auth_repository.dart           # 封装 supabase.auth.*
│       └── presentation/
│           ├── login_page.dart                # 手机号输入
│           └── otp_verify_page.dart           # 6 位验证码输入
├── features/
│   └── profile/
│       ├── application/
│       │   └── profile_controller.dart        # 编辑资料
│       ├── data/
│       │   ├── profile_repository.dart        # CRUD + 头像上传
│       │   └── user_model.dart                # 业务用户数据类
│       └── presentation/
│           ├── my_profile_page.dart           # 我的 Tab 主页
│           ├── profile_edit_page.dart         # 编辑
│           └── widgets/
│               └── avatar_picker.dart
└── router/
    └── app_router.dart                        # 增加 login / verify / edit profile 路由 + 重定向
```

**新增文件责任：**
- `auth_repository.dart`：所有 `supabase.auth.*` 调用集中在此；其他层只调 repository
- `auth_state_provider.dart`：暴露 `authStateChangesProvider`（StreamProvider<AuthState>）和派生的 `currentUserProvider`
- `profile_repository.dart`：读写 `public.users` 表；上传到 `avatars` Storage bucket
- 路由层新增 `/login`、`/login/verify`、`/me/edit`；`/me` 根据登录状态决定跳转

---

## Tasks

### Task 1: Auth 配置 + 用户触发器 migration

**Files:**
- Create: `supabase/migrations/20260515000001_auth_and_user_trigger.sql`

- [ ] **Step 1: 写 migration**

创建 `supabase/migrations/20260515000001_auth_and_user_trigger.sql`：

```sql
-- ============================================================
-- 注册后自动建业务 users 行
-- 取默认昵称：手机号后 4 位或 auth.users 的 email 前缀
-- ============================================================
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  default_nickname text;
begin
  if new.phone is not null and length(new.phone) >= 4 then
    default_nickname := '读友' || right(new.phone, 4);
  elsif new.email is not null then
    default_nickname := split_part(new.email, '@', 1);
  else
    default_nickname := '读友' || substr(new.id::text, 1, 6);
  end if;

  insert into public.users (id, nickname)
  values (new.id, default_nickname)
  on conflict (id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ============================================================
-- avatars Storage bucket（公开读 + 本人上传）
-- ============================================================
insert into storage.buckets (id, name, public)
values ('avatars', 'avatars', true)
on conflict (id) do nothing;

create policy "avatars_read_all"
  on storage.objects for select
  using (bucket_id = 'avatars');

create policy "avatars_insert_self"
  on storage.objects for insert
  with check (
    bucket_id = 'avatars'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

create policy "avatars_update_self"
  on storage.objects for update
  using (
    bucket_id = 'avatars'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

create policy "avatars_delete_self"
  on storage.objects for delete
  using (
    bucket_id = 'avatars'
    and auth.uid()::text = (storage.foldername(name))[1]
  );
```

- [ ] **Step 2: 重置本地 DB 应用所有 migration**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
supabase db reset --local
```

Expected: 全部 4 个 migration 依次应用成功。

- [ ] **Step 3: 验证触发器**

```bash
supabase db execute --local --query "select tgname from pg_trigger where tgname = 'on_auth_user_created';"
```

Expected: 返回一行 `on_auth_user_created`。

- [ ] **Step 4: 验证 bucket**

```bash
supabase db execute --local --query "select id, public from storage.buckets where id = 'avatars';"
```

Expected: `avatars | t`。

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/20260515000001_auth_and_user_trigger.sql
git commit -m "feat(db): add user auto-provision trigger and avatars bucket"
```

---

### Task 2: 新增依赖

**Files:**
- Modify: `mighty_rabbit/pubspec.yaml`

- [ ] **Step 1: 增加依赖**

在 `pubspec.yaml` 的 `dependencies` 段新增：

```yaml
dependencies:
  # ... 已有 ...
  image_picker: ^1.1.0
```

- [ ] **Step 2: 拉取**

```bash
cd mighty_rabbit
flutter pub get
flutter analyze
```

Expected: `No issues found!`

- [ ] **Step 3: iOS Info.plist 权限文案**

编辑 `mighty_rabbit/ios/Runner/Info.plist`，在 `</dict>` 前插入：

```xml
<key>NSPhotoLibraryUsageDescription</key>
<string>上传头像需要读取相册</string>
<key>NSCameraUsageDescription</key>
<string>拍摄头像需要使用相机</string>
```

- [ ] **Step 4: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/pubspec.yaml mighty_rabbit/ios/Runner/Info.plist
git commit -m "chore: add image_picker dep and ios privacy strings"
```

---

### Task 3: UserModel 业务数据类

**Files:**
- Create: `mighty_rabbit/lib/features/profile/data/user_model.dart`
- Create: `mighty_rabbit/test/features/profile/data/user_model_test.dart`

- [ ] **Step 1: 写测试**

创建 `mighty_rabbit/test/features/profile/data/user_model_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/features/profile/data/user_model.dart';

void main() {
  group('UserModel', () {
    test('fromMap parses all fields', () {
      final m = {
        'id': '00000000-0000-0000-0000-000000000001',
        'nickname': '读友1234',
        'avatar_url': 'https://x/y.png',
        'bio': 'hello',
        'created_at': '2026-05-08T12:00:00Z',
        'updated_at': '2026-05-08T12:00:00Z',
      };
      final u = UserModel.fromMap(m);
      expect(u.id, '00000000-0000-0000-0000-000000000001');
      expect(u.nickname, '读友1234');
      expect(u.avatarUrl, 'https://x/y.png');
      expect(u.bio, 'hello');
    });

    test('fromMap tolerates null avatar and bio', () {
      final u = UserModel.fromMap({
        'id': 'uuid',
        'nickname': '读友',
        'avatar_url': null,
        'bio': null,
        'created_at': '2026-05-08T12:00:00Z',
        'updated_at': '2026-05-08T12:00:00Z',
      });
      expect(u.avatarUrl, isNull);
      expect(u.bio, isNull);
    });

    test('toMap serializes back', () {
      final u = UserModel(
        id: 'uuid',
        nickname: 'N',
        avatarUrl: null,
        bio: null,
        createdAt: DateTime.parse('2026-05-08T12:00:00Z'),
        updatedAt: DateTime.parse('2026-05-08T12:00:00Z'),
      );
      final m = u.toMap();
      expect(m['id'], 'uuid');
      expect(m['nickname'], 'N');
      expect(m.containsKey('avatar_url'), true);
    });
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

```bash
cd mighty_rabbit
flutter test test/features/profile/data/user_model_test.dart
```

Expected: 编译错误，`UserModel` 未定义。

- [ ] **Step 3: 实现 user_model.dart**

创建 `mighty_rabbit/lib/features/profile/data/user_model.dart`：

```dart
class UserModel {
  const UserModel({
    required this.id,
    required this.nickname,
    required this.avatarUrl,
    required this.bio,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String nickname;
  final String? avatarUrl;
  final String? bio;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory UserModel.fromMap(Map<String, dynamic> m) => UserModel(
        id: m['id'] as String,
        nickname: m['nickname'] as String,
        avatarUrl: m['avatar_url'] as String?,
        bio: m['bio'] as String?,
        createdAt: DateTime.parse(m['created_at'] as String),
        updatedAt: DateTime.parse(m['updated_at'] as String),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'nickname': nickname,
        'avatar_url': avatarUrl,
        'bio': bio,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  UserModel copyWith({String? nickname, String? avatarUrl, String? bio}) =>
      UserModel(
        id: id,
        nickname: nickname ?? this.nickname,
        avatarUrl: avatarUrl ?? this.avatarUrl,
        bio: bio ?? this.bio,
        createdAt: createdAt,
        updatedAt: DateTime.now(),
      );
}
```

- [ ] **Step 4: 跑测试确认通过**

```bash
flutter test test/features/profile/data/user_model_test.dart
```

Expected: `All tests passed!`

- [ ] **Step 5: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/profile/data/user_model.dart mighty_rabbit/test/features/profile/data/user_model_test.dart
git commit -m "feat(profile): add user model"
```

---

### Task 4: AuthRepository

**Files:**
- Create: `mighty_rabbit/lib/features/auth/data/auth_repository.dart`

- [ ] **Step 1: 实现 auth_repository.dart**

创建 `mighty_rabbit/lib/features/auth/data/auth_repository.dart`：

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthRepository {
  const AuthRepository();

  /// 发起 OTP。Supabase 会向手机号发送 6 位验证码。
  Future<void> sendOtp(String phone) async {
    await supabase.auth.signInWithOtp(phone: phone);
  }

  /// 使用 OTP 验证并完成登录。成功时 Supabase 会在 auth.users 建用户，
  /// 触发器自动创建 public.users 行。
  Future<AuthResponse> verifyOtp({required String phone, required String token}) {
    return supabase.auth.verifyOTP(
      phone: phone,
      token: token,
      type: OtpType.sms,
    );
  }

  Future<void> signOut() => supabase.auth.signOut();

  User? get currentUser => supabase.auth.currentUser;

  Stream<AuthState> authStateChanges() => supabase.auth.onAuthStateChange;
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return const AuthRepository();
});
```

- [ ] **Step 2: 验证分析**

```bash
cd mighty_rabbit
flutter analyze lib/features/auth/data/auth_repository.dart
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/auth/data/auth_repository.dart
git commit -m "feat(auth): add auth repository"
```

---

### Task 5: Auth 状态 Provider

**Files:**
- Create: `mighty_rabbit/lib/features/auth/application/auth_state_provider.dart`

- [ ] **Step 1: 实现**

创建 `mighty_rabbit/lib/features/auth/application/auth_state_provider.dart`：

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/features/auth/data/auth_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Stream of auth state changes. Starts with current value.
final authStateChangesProvider = StreamProvider<AuthState>((ref) {
  final repo = ref.watch(authRepositoryProvider);
  return repo.authStateChanges();
});

/// The current Supabase auth user, null if signed out. Reactive.
final currentAuthUserProvider = Provider<User?>((ref) {
  final state = ref.watch(authStateChangesProvider).valueOrNull;
  return state?.session?.user ?? ref.watch(authRepositoryProvider).currentUser;
});

/// Convenience boolean: is someone signed in?
final isSignedInProvider = Provider<bool>((ref) {
  return ref.watch(currentAuthUserProvider) != null;
});
```

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/auth/application
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/auth/application/auth_state_provider.dart
git commit -m "feat(auth): add auth state providers"
```

---

### Task 6: AuthController（登录流程状态机）

**Files:**
- Create: `mighty_rabbit/lib/features/auth/application/auth_controller.dart`

- [ ] **Step 1: 实现**

创建 `mighty_rabbit/lib/features/auth/application/auth_controller.dart`：

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/features/auth/data/auth_repository.dart';

class AuthController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<void> sendOtp(String phone) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(authRepositoryProvider).sendOtp(phone);
    });
  }

  Future<bool> verifyOtp({required String phone, required String code}) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await ref.read(authRepositoryProvider).verifyOtp(phone: phone, token: code);
    });
    state = result;
    return !result.hasError;
  }

  Future<void> signOut() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(authRepositoryProvider).signOut();
    });
  }
}

final authControllerProvider =
    AsyncNotifierProvider<AuthController, void>(AuthController.new);
```

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/auth/application/auth_controller.dart
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/auth/application/auth_controller.dart
git commit -m "feat(auth): add auth controller"
```

---

### Task 7: LoginPage（手机号输入）

**Files:**
- Create: `mighty_rabbit/lib/features/auth/presentation/login_page.dart`

- [ ] **Step 1: 实现 LoginPage**

创建 `mighty_rabbit/lib/features/auth/presentation/login_page.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mighty_rabbit/features/auth/application/auth_controller.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _phoneCtrl = TextEditingController(text: '+86');
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final phone = _phoneCtrl.text.trim();
    await ref.read(authControllerProvider.notifier).sendOtp(phone);
    final state = ref.read(authControllerProvider);
    if (!mounted) return;
    state.when(
      data: (_) => context.push('/login/verify', extra: phone),
      error: (e, _) => ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('发送失败：$e'))),
      loading: () {},
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(authControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('登录 Mighty Rabbit')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 16),
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: '手机号（含国家码）',
                  hintText: '+8613812345678',
                  border: OutlineInputBorder(),
                ),
                validator: (v) {
                  if (v == null || v.isEmpty) return '请输入手机号';
                  if (!v.startsWith('+')) return '请以 + 开头，如 +86';
                  if (v.length < 8) return '手机号太短';
                  return null;
                },
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: async.isLoading ? null : _submit,
                child: async.isLoading
                    ? const SizedBox(
                        width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('获取验证码'),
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
flutter analyze lib/features/auth/presentation/login_page.dart
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/auth/presentation/login_page.dart
git commit -m "feat(auth): add login page"
```

---

### Task 8: OtpVerifyPage（验证码输入）

**Files:**
- Create: `mighty_rabbit/lib/features/auth/presentation/otp_verify_page.dart`

- [ ] **Step 1: 实现**

创建 `mighty_rabbit/lib/features/auth/presentation/otp_verify_page.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mighty_rabbit/features/auth/application/auth_controller.dart';

class OtpVerifyPage extends ConsumerStatefulWidget {
  const OtpVerifyPage({required this.phone, super.key});

  final String phone;

  @override
  ConsumerState<OtpVerifyPage> createState() => _OtpVerifyPageState();
}

class _OtpVerifyPageState extends ConsumerState<OtpVerifyPage> {
  final _codeCtrl = TextEditingController();

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final code = _codeCtrl.text.trim();
    if (code.length != 6) return;
    final ok = await ref
        .read(authControllerProvider.notifier)
        .verifyOtp(phone: widget.phone, code: code);
    if (!mounted) return;
    if (ok) {
      context.go('/discover');
    } else {
      final err = ref.read(authControllerProvider).error;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('验证失败：$err')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(authControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('输入验证码')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('已发送至 ${widget.phone}'),
            const SizedBox(height: 24),
            TextField(
              controller: _codeCtrl,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: '6 位验证码',
                border: OutlineInputBorder(),
              ),
              onChanged: (v) {
                if (v.length == 6) _verify();
              },
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: async.isLoading ? null : _verify,
              child: async.isLoading
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('确认登录'),
            ),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/auth/presentation/otp_verify_page.dart
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/auth/presentation/otp_verify_page.dart
git commit -m "feat(auth): add otp verify page"
```

---

### Task 9: ProfileRepository

**Files:**
- Create: `mighty_rabbit/lib/features/profile/data/profile_repository.dart`

- [ ] **Step 1: 实现**

创建 `mighty_rabbit/lib/features/profile/data/profile_repository.dart`：

```dart
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';
import 'package:mighty_rabbit/features/profile/data/user_model.dart';

class ProfileRepository {
  const ProfileRepository();

  Future<UserModel> fetchById(String id) async {
    final row = await supabase.from('users').select().eq('id', id).single();
    return UserModel.fromMap(row);
  }

  Future<UserModel> updateProfile({
    required String id,
    String? nickname,
    String? bio,
    String? avatarUrl,
  }) async {
    final patch = <String, dynamic>{};
    if (nickname != null) patch['nickname'] = nickname;
    if (bio != null) patch['bio'] = bio;
    if (avatarUrl != null) patch['avatar_url'] = avatarUrl;

    final row = await supabase
        .from('users')
        .update(patch)
        .eq('id', id)
        .select()
        .single();
    return UserModel.fromMap(row);
  }

  /// 上传头像到 avatars/{user_id}/avatar.jpg。返回 public URL。
  Future<String> uploadAvatar({required String userId, required File file}) async {
    final path = '$userId/avatar.jpg';
    await supabase.storage.from('avatars').upload(
          path,
          file,
          fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'),
        );
    return supabase.storage.from('avatars').getPublicUrl(path);
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return const ProfileRepository();
});

final profileByIdProvider =
    FutureProvider.family<UserModel, String>((ref, id) async {
  return ref.watch(profileRepositoryProvider).fetchById(id);
});
```

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/profile/data/profile_repository.dart
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/profile/data/profile_repository.dart
git commit -m "feat(profile): add profile repository"
```

---

### Task 10: MyProfilePage（我的 Tab）

**Files:**
- Create: `mighty_rabbit/lib/features/profile/presentation/my_profile_page.dart`

- [ ] **Step 1: 实现**

创建 `mighty_rabbit/lib/features/profile/presentation/my_profile_page.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mighty_rabbit/features/auth/application/auth_controller.dart';
import 'package:mighty_rabbit/features/auth/application/auth_state_provider.dart';
import 'package:mighty_rabbit/features/profile/data/profile_repository.dart';

class MyProfilePage extends ConsumerWidget {
  const MyProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authUser = ref.watch(currentAuthUserProvider);
    if (authUser == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('我的')),
        body: Center(
          child: FilledButton(
            onPressed: () => context.push('/login'),
            child: const Text('登录 / 注册'),
          ),
        ),
      );
    }

    final profileAsync = ref.watch(profileByIdProvider(authUser.id));
    return Scaffold(
      appBar: AppBar(
        title: const Text('我的'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.push('/me/edit'),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await ref.read(authControllerProvider.notifier).signOut();
            },
          ),
        ],
      ),
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (u) => ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Center(
              child: CircleAvatar(
                radius: 48,
                backgroundImage: u.avatarUrl != null ? NetworkImage(u.avatarUrl!) : null,
                child: u.avatarUrl == null ? const Icon(Icons.person, size: 48) : null,
              ),
            ),
            const SizedBox(height: 16),
            Center(
              child: Text(u.nickname,
                  style: Theme.of(context).textTheme.headlineSmall),
            ),
            const SizedBox(height: 8),
            if (u.bio != null)
              Center(child: Text(u.bio!, style: Theme.of(context).textTheme.bodyMedium)),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/profile/presentation/my_profile_page.dart
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/profile/presentation/my_profile_page.dart
git commit -m "feat(profile): add my profile page"
```

---

### Task 11: AvatarPicker 组件

**Files:**
- Create: `mighty_rabbit/lib/features/profile/presentation/widgets/avatar_picker.dart`

- [ ] **Step 1: 实现**

创建 `mighty_rabbit/lib/features/profile/presentation/widgets/avatar_picker.dart`：

```dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class AvatarPicker extends StatelessWidget {
  const AvatarPicker({
    required this.currentUrl,
    required this.pickedFile,
    required this.onPicked,
    super.key,
  });

  final String? currentUrl;
  final File? pickedFile;
  final ValueChanged<File> onPicked;

  Future<void> _pick(BuildContext context) async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1024,
    );
    if (x != null) onPicked(File(x.path));
  }

  @override
  Widget build(BuildContext context) {
    ImageProvider? img;
    if (pickedFile != null) {
      img = FileImage(pickedFile!);
    } else if (currentUrl != null) {
      img = NetworkImage(currentUrl!);
    }
    return GestureDetector(
      onTap: () => _pick(context),
      child: Stack(
        alignment: Alignment.bottomRight,
        children: [
          CircleAvatar(
            radius: 48,
            backgroundImage: img,
            child: img == null ? const Icon(Icons.person, size: 48) : null,
          ),
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.camera_alt, size: 18, color: Colors.white),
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
flutter analyze lib/features/profile/presentation/widgets/avatar_picker.dart
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/profile/presentation/widgets/avatar_picker.dart
git commit -m "feat(profile): add avatar picker widget"
```

---

### Task 12: ProfileEditPage

**Files:**
- Create: `mighty_rabbit/lib/features/profile/application/profile_controller.dart`
- Create: `mighty_rabbit/lib/features/profile/presentation/profile_edit_page.dart`

- [ ] **Step 1: 写 ProfileController**

创建 `mighty_rabbit/lib/features/profile/application/profile_controller.dart`：

```dart
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/features/profile/data/profile_repository.dart';
import 'package:mighty_rabbit/features/profile/data/user_model.dart';

class ProfileController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<UserModel?> save({
    required String userId,
    required String nickname,
    required String? bio,
    required File? newAvatar,
  }) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      final repo = ref.read(profileRepositoryProvider);
      String? avatarUrl;
      if (newAvatar != null) {
        avatarUrl = await repo.uploadAvatar(userId: userId, file: newAvatar);
      }
      return repo.updateProfile(
        id: userId,
        nickname: nickname,
        bio: bio,
        avatarUrl: avatarUrl,
      );
    });
    state = AsyncData(null);
    if (result.hasError) {
      state = AsyncError(result.error!, result.stackTrace ?? StackTrace.current);
      return null;
    }
    ref.invalidate(profileByIdProvider(userId));
    return result.value;
  }
}

final profileControllerProvider =
    AsyncNotifierProvider<ProfileController, void>(ProfileController.new);
```

- [ ] **Step 2: 写 ProfileEditPage**

创建 `mighty_rabbit/lib/features/profile/presentation/profile_edit_page.dart`：

```dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mighty_rabbit/features/auth/application/auth_state_provider.dart';
import 'package:mighty_rabbit/features/profile/application/profile_controller.dart';
import 'package:mighty_rabbit/features/profile/data/profile_repository.dart';
import 'package:mighty_rabbit/features/profile/presentation/widgets/avatar_picker.dart';

class ProfileEditPage extends ConsumerStatefulWidget {
  const ProfileEditPage({super.key});

  @override
  ConsumerState<ProfileEditPage> createState() => _ProfileEditPageState();
}

class _ProfileEditPageState extends ConsumerState<ProfileEditPage> {
  final _nicknameCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  File? _pickedAvatar;
  bool _prefilled = false;

  @override
  void dispose() {
    _nicknameCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _save(String userId) async {
    final u = await ref.read(profileControllerProvider.notifier).save(
          userId: userId,
          nickname: _nicknameCtrl.text.trim(),
          bio: _bioCtrl.text.trim().isEmpty ? null : _bioCtrl.text.trim(),
          newAvatar: _pickedAvatar,
        );
    if (!mounted) return;
    if (u != null) {
      context.pop();
    } else {
      final err = ref.read(profileControllerProvider).error;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('保存失败：$err')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final authUser = ref.watch(currentAuthUserProvider);
    if (authUser == null) {
      return const Scaffold(body: Center(child: Text('未登录')));
    }
    final profileAsync = ref.watch(profileByIdProvider(authUser.id));
    final async = ref.watch(profileControllerProvider);

    return profileAsync.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(body: Center(child: Text('加载失败：$e'))),
      data: (u) {
        if (!_prefilled) {
          _nicknameCtrl.text = u.nickname;
          _bioCtrl.text = u.bio ?? '';
          _prefilled = true;
        }
        return Scaffold(
          appBar: AppBar(
            title: const Text('编辑资料'),
            actions: [
              TextButton(
                onPressed: async.isLoading ? null : () => _save(u.id),
                child: const Text('保存'),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Center(
                child: AvatarPicker(
                  currentUrl: u.avatarUrl,
                  pickedFile: _pickedAvatar,
                  onPicked: (f) => setState(() => _pickedAvatar = f),
                ),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _nicknameCtrl,
                maxLength: 20,
                decoration: const InputDecoration(
                  labelText: '昵称',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _bioCtrl,
                maxLength: 200,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: '简介',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
```

- [ ] **Step 3: 验证**

```bash
cd mighty_rabbit
flutter analyze lib/features/profile
```

Expected: `No issues found!`

- [ ] **Step 4: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/features/profile
git commit -m "feat(profile): add profile edit page and controller"
```

---

### Task 13: 路由接入（新增登录/编辑路由 + redirect 守卫）

**Files:**
- Modify: `mighty_rabbit/lib/router/app_router.dart`

- [ ] **Step 1: 重写 app_router.dart**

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
}

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.discover,
    refreshListenable: _AuthNotifier(ref),
    redirect: (context, state) {
      final signedIn = ref.read(isSignedInProvider);
      final goingToAuthPage = state.matchedLocation == AppRoutes.login ||
          state.matchedLocation == AppRoutes.loginVerify;
      final goingToEditProfile = state.matchedLocation == AppRoutes.meEdit;

      if (!signedIn && goingToEditProfile) return AppRoutes.login;
      if (signedIn && goingToAuthPage) return AppRoutes.me;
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
        builder: (_, __) => const ProfileEditPage(),
      ),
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
            GoRoute(path: AppRoutes.discover, builder: (_, __) => const PlaceholderScreen(title: '发现')),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: AppRoutes.search, builder: (_, __) => const PlaceholderScreen(title: '搜索')),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: AppRoutes.publish, builder: (_, __) => const PlaceholderScreen(title: '发布')),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: AppRoutes.messages, builder: (_, __) => const PlaceholderScreen(title: '消息（敬请期待）')),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: AppRoutes.me, builder: (_, __) => const MyProfilePage()),
          ]),
        ],
      ),
    ],
  );
});

/// 把 Riverpod 的 auth 状态变化桥接为 go_router 的 Listenable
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

- [ ] **Step 2: 验证**

```bash
cd mighty_rabbit
flutter analyze
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/router/app_router.dart
git commit -m "feat(router): add auth routes and redirect guard"
```

---

### Task 14: 集成测试：登录闭环

**Files:**
- Create: `mighty_rabbit/integration_test/auth_flow_test.dart`

- [ ] **Step 1: 写集成测试**

创建 `mighty_rabbit/integration_test/auth_flow_test.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/app.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // 本地 Supabase 默认开启 "phone auth with test OTP"：
  // 任何 +8613XXXXXXXXX 号码使用 token 123456 均可通过（见 supabase/config.toml）。
  // 如未开启，本测试仅跑 UI 跳转，登录部分可跳过。

  testWidgets('未登录 → 我的 Tab 显示登录按钮；点击跳 /login', (tester) async {
    await initSupabase(
      url: const String.fromEnvironment('SUPABASE_URL'),
      anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
    );
    await supabase.auth.signOut();

    await tester.pumpWidget(const ProviderScope(child: MightyRabbitApp()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();

    expect(find.text('登录 / 注册'), findsOneWidget);

    await tester.tap(find.text('登录 / 注册'));
    await tester.pumpAndSettle();

    expect(find.text('登录 Mighty Rabbit'), findsOneWidget);
    expect(find.text('获取验证码'), findsOneWidget);
  });
}
```

> 完整 OTP 端到端测试需要配置 Supabase CLI 的 test OTP（`[auth.sms.test_otp]` 在 `supabase/config.toml`），本任务先验证 UI 跳转。OTP 真实流程在 Task 15 做手动验收。

- [ ] **Step 2: 跑测试**

```bash
cd mighty_rabbit
flutter test integration_test/auth_flow_test.dart \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=SUPABASE_ANON_KEY=<本地 anon key>
```

Expected: `All tests passed!`

- [ ] **Step 3: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/integration_test/auth_flow_test.dart
git commit -m "test: add auth flow navigation integration test"
```

---

### Task 15: 手动验收（开发机）

> 本任务无代码改动；是验收清单。

- [ ] **Step 1: 配置本地 test OTP**

在 `supabase/config.toml` 中找到 `[auth.sms]` 段，加入：

```toml
[auth.sms.test_otp]
13812345678 = "123456"
```

- [ ] **Step 2: 重启 Supabase**

```bash
supabase stop
supabase start
```

- [ ] **Step 3: 跑 App 走完黄金路径**

```bash
cd mighty_rabbit
flutter run \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=SUPABASE_ANON_KEY=<anon key>
```

在 iOS 模拟器/Android 模拟器上依次验证：

1. ✅ 冷启动 → "发现"页
2. ✅ 切到"我的" → 显示"登录 / 注册"
3. ✅ 点"登录 / 注册" → 进入 /login
4. ✅ 输入 `+8613812345678` → 点"获取验证码" → 进入 /login/verify
5. ✅ 输入 `123456` → 自动提交 → 跳回 /discover
6. ✅ 切到"我的" → 显示"读友5678"（手机号后 4 位）
7. ✅ 点右上角编辑 → 改昵称为 "测试用户" → 保存 → 回到我的页看到新昵称
8. ✅ 再次进编辑 → 换头像（从相册选一张图）→ 保存 → 我的页头像已变
9. ✅ 点右上角登出图标 → 我的页回到"登录 / 注册"状态
10. ✅ Kill App 再开 → 登录态持久化（step 5 后之前的 session 应恢复，即仍然登录；若已登出则显示登录按钮）

- [ ] **Step 4: DB 一致性检查**

```bash
supabase db execute --local --query "select id, nickname, bio, avatar_url from public.users;"
```

Expected: 登录时建的用户行存在，昵称/简介/头像 URL 反映上述操作。

- [ ] **Step 5: Commit 验收配置**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add supabase/config.toml
git commit -m "chore: add local test otp config"
```

---

## Verification（计划 2 总验收）

### 功能性

- [ ] `flutter analyze` 无警告
- [ ] `flutter test` 全绿（单元 + widget）
- [ ] 集成测试 `auth_flow_test.dart` 通过
- [ ] Task 15 的 10 项手动验收全部 ✅
- [ ] CI 在推送后依然绿（migrations job 应用了第 4 个 migration）

### 结构性

- [ ] `supabase.auth.*` 的调用只出现在 `auth_repository.dart`
- [ ] `supabase.from('users')` / `supabase.storage` 的调用只出现在 `profile_repository.dart`
- [ ] `_pickedAvatar`、`_prefilled` 等本地状态仅存在于 widget，业务数据在 Riverpod
- [ ] 路由重定向生效：未登录访问 `/me/edit` → 跳 `/login`；已登录访问 `/login` → 跳 `/me`

### 数据侧

- [ ] `on_auth_user_created` 触发器存在
- [ ] `avatars` bucket 存在且 public=true
- [ ] 4 个 storage policy 存在（avatars_read_all / avatars_insert_self / avatars_update_self / avatars_delete_self）

---

## 本计划明确不做

- ❌ Apple Sign-In（计划 8 统一处理原生登录 + 签名配置）
- ❌ Google Sign-In（同上）
- ❌ 手机号变更 / 绑定第二个登录方式
- ❌ 账号注销 / 删除
- ❌ 实名制 / 年龄校验
- ❌ 邮箱登录（MVP 不规划）
- ❌ 修改昵称的敏感词过滤（计划 8 合规阶段）
