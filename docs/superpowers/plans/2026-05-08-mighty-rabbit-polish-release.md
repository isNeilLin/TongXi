# Mighty Rabbit — 计划 8：打磨 + 发布 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 把已跑通的 MVP 从"开发机可运行"推进到"App Store / Play Store 可上架"。补齐 Apple / Google 登录、深链、图标启动页、统一空/错态、可访问性、极简埋点、崩溃上报、举报合规、隐私政策、关于页，并用 Fastlane + GitHub Actions 把双端发包流水线跑起来，最后交付一份上线检查清单。

**Architecture:** 外层不再新增后端业务；认证侧在 `AuthRepository` 补 `signInWithApple` / `signInWithGoogle`，统一走 `supabase.auth.signInWithIdToken`；合规侧新增 `events` / `reports` 两张表 + RLS。应用层引入 `lib/core/analytics.dart` 单例作为全局打点出口，`lib/core/widgets/` 下新增 `ErrorView` / `EmptyView` 并替换既有空/错文本；`sentry_flutter` 在 `main` 外层包裹 runApp。发布侧用 Fastlane（`ios/fastlane` + `android/fastlane`）对接 App Store Connect / Play Console，GitHub Actions 的 `release.yml` 通过 push tag `v*` 触发双端 beta/release lane。

**Tech Stack:** sign_in_with_apple 6.x / google_sign_in 6.x / sentry_flutter 8.x / flutter_launcher_icons 0.13.x / flutter_native_splash 2.4.x / flutter_markdown 0.7.x / package_info_plus 8.x / flutter_oss_licenses 3.x / Fastlane (match, gym, supply, pilot) / GitHub Actions macOS + ubuntu runner

**Dependency:** 计划 1–7 完成，以下事实成立：
- 所有 MVP 功能闭环（场次 / 预约 / 评分 / 评论 / 关注 / 回放 / 推送）
- `AuthRepository` 已封装 `supabase.auth.*`（Plan 2）；LoginPage 有手机号 OTP + "获取验证码"按钮
- `DiscoverPage` / `SearchPage` / `HostProfilePage` / `MyProfilePage` 已实装（Plan 3–7），但空态/错态是临时文本
- `go_router` 已有 `/session/:id` / `/host/:id` 等路由
- Firebase 项目已建，FCM 配置（Plan 5）已生效，Android `google-services.json` / iOS `GoogleService-Info.plist` 存在
- Supabase Console 可访问；Apple Developer / Google Play 开发者账号均已开通

**Out of Scope（明确推迟）：**
- ❌ 付费 / 订阅 / 打赏（计划外，需结合合规与退款机制）
- ❌ 原生实时直播（MVP 后内化议题）
- ❌ 私信 / 群聊 UI（Plan 1 已预留表，本计划不做）
- ❌ 国际化 / 多语言（MVP 中文先行）
- ❌ 多环境分离 prod / staging（目前单环境即可，后续引入 flavors 再说）
- ❌ A/B 测试平台（没到阶段）
- ❌ 安卓渠道包（MVP 只发 Google Play 国际版 + TestFlight）

---

## File Structure

执行完本计划后新增/修改的路径：

```
demo-01/
├── mighty_rabbit/
│   ├── lib/
│   │   ├── core/
│   │   │   ├── analytics.dart                      # 新增：极简埋点单例
│   │   │   └── widgets/
│   │   │       ├── error_view.dart                 # 新增：统一错误态
│   │   │       └── empty_view.dart                 # 新增：统一空态
│   │   ├── features/
│   │   │   ├── auth/
│   │   │   │   ├── data/auth_repository.dart       # 修改：+ Apple/Google
│   │   │   │   └── presentation/login_page.dart    # 修改：+ OAuth 按钮
│   │   │   ├── moderation/
│   │   │   │   ├── data/report_repository.dart     # 新增
│   │   │   │   └── presentation/report_dialog.dart # 新增
│   │   │   ├── legal/
│   │   │   │   └── presentation/legal_page.dart    # 新增：隐私 / 条款
│   │   │   └── about/
│   │   │       └── presentation/about_page.dart    # 新增：关于页
│   │   └── main.dart                               # 修改：SentryFlutter.init 包裹
│   ├── assets/
│   │   ├── docs/
│   │   │   ├── privacy.md                          # 新增
│   │   │   └── terms.md                            # 新增
│   │   ├── icon/
│   │   │   └── icon.png                            # 新增占位（1024x1024）
│   │   └── splash/
│   │       └── logo.png                            # 新增占位
│   ├── ios/
│   │   ├── Runner/Runner.entitlements              # 修改：+ Sign in with Apple + Associated Domains
│   │   ├── Runner/Info.plist                       # 修改：+ Google URL scheme + deep link
│   │   └── fastlane/
│   │       ├── Fastfile                            # 新增
│   │       ├── Appfile                             # 新增
│   │       └── Matchfile                           # 新增
│   ├── android/
│   │   ├── app/src/main/AndroidManifest.xml        # 修改：+ intent filter deep link
│   │   └── fastlane/
│   │       ├── Fastfile                            # 新增
│   │       └── Appfile                             # 新增
│   └── pubspec.yaml                                # 修改：+ 上述依赖 + 资源声明
├── supabase/
│   └── migrations/
│       ├── 20260710000001_events.sql               # 新增
│       └── 20260710000002_reports.sql              # 新增
├── .github/
│   └── workflows/
│       └── release.yml                             # 新增：tag 触发双端发版
├── docs/
│   ├── ops/
│   │   └── moderation.md                           # 新增：管理员 SQL
│   ├── store/
│   │   ├── appstore-metadata.md                    # 新增
│   │   └── playstore-metadata.md                   # 新增
│   └── release-checklist.md                        # 新增
```

**新增文件责任：**
- `core/analytics.dart`：唯一 `Analytics` 单例，业务层只调 `Analytics.instance.track(...)`；内部写 `public.events`
- `core/widgets/error_view.dart` / `empty_view.dart`：全 App 空/错态唯一出口；业务层不得自定义错误 UI
- `features/moderation/`：举报表单 + repository；仅插入，不做审核 UI（管理员走 SQL）
- `features/legal/`：加载 `assets/docs/*.md`，用 `flutter_markdown` 渲染
- `features/about/`：读取 `package_info_plus` + 显示 LICENSE / 联系方式
- `ios/fastlane/Fastfile` + `android/fastlane/Fastfile`：两条 lane（`beta` / `release`），beta 分别到 TestFlight / Play Internal
- `.github/workflows/release.yml`：push tag `v*` 触发，iOS job 在 macos runner，Android 在 ubuntu

---

## Tasks

### Task 1: Apple Sign-In 集成

**Files:**
- Modify: `mighty_rabbit/pubspec.yaml`
- Modify: `mighty_rabbit/ios/Runner/Runner.entitlements`
- Modify: `mighty_rabbit/lib/features/auth/data/auth_repository.dart`
- Modify: `mighty_rabbit/lib/features/auth/presentation/login_page.dart`
- Create: `docs/ops/apple-signin-setup.md`

- [ ] **Step 1: 增加依赖**

在 `pubspec.yaml` 的 `dependencies` 段加入：

```yaml
dependencies:
  # ... 已有 ...
  sign_in_with_apple: ^6.1.0
  crypto: ^3.0.3
```

然后：

```bash
cd mighty_rabbit
flutter pub get
```

- [ ] **Step 2: 开启 iOS capability**

使用 Xcode 打开 `mighty_rabbit/ios/Runner.xcworkspace`：

1. 选中 `Runner` target → Signing & Capabilities
2. 点 `+ Capability` → 添加 `Sign in with Apple`

确认 `mighty_rabbit/ios/Runner/Runner.entitlements` 文件包含：

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.developer.applesignin</key>
    <array>
        <string>Default</string>
    </array>
</dict>
</plist>
```

- [ ] **Step 3: 在 Supabase Console 启用 Apple provider**

创建 `docs/ops/apple-signin-setup.md`：

````markdown
# Apple Sign-In 配置（运维 Step）

## Apple Developer Portal

1. Identifiers → 找到 `com.mightyrabbit.mightyRabbit` → 勾选 Sign In with Apple → Save
2. Keys → `+` 新增 Key → 勾选 Sign In with Apple → Configure → Primary App ID 选本 App → Save
3. 下载 `.p8` 文件（只能下一次），记录 `Key ID`
4. 记下 Team ID（右上角）

## Supabase Console

1. Authentication → Providers → Apple → Enabled
2. `Services ID`：填 `com.mightyrabbit.mightyRabbit`
3. `Team ID`：上面记录的
4. `Key ID`：上面记录的
5. `Secret Key`：把 `.p8` 全文粘贴
6. Save

## 验证

iOS 真机 run App → LoginPage 点 "Sign in with Apple" → 弹原生面板 → 授权后回到 App 进入 `/discover`。
````

- [ ] **Step 4: 扩展 AuthRepository**

在 `auth_repository.dart` 顶部增加 import：

```dart
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
```

在 `AuthRepository` class 内增加：

```dart
  /// Apple Sign-In：客户端拿 idToken + nonce，Supabase 用 signInWithIdToken 交换 session
  Future<AuthResponse> signInWithApple() async {
    final rawNonce = supabase.auth.generateRawNonce();
    final hashedNonce = sha256.convert(utf8.encode(rawNonce)).toString();

    final credential = await SignInWithApple.getAppleIDCredential(
      scopes: [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName],
      nonce: hashedNonce,
    );

    final idToken = credential.identityToken;
    if (idToken == null) {
      throw const AuthException('Apple 登录：缺少 idToken');
    }

    return supabase.auth.signInWithIdToken(
      provider: OAuthProvider.apple,
      idToken: idToken,
      nonce: rawNonce,
    );
  }
```

- [ ] **Step 5: LoginPage 增加按钮**

在 `login_page.dart` 的 `Column` 子元素里（"获取验证码" 按钮下方）插入：

```dart
              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 16),
              // 第三方登录
              SignInWithAppleButton(
                onPressed: () async {
                  try {
                    await ref.read(authRepositoryProvider).signInWithApple();
                    if (!mounted) return;
                    context.go('/discover');
                  } catch (e) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text('Apple 登录失败：$e')));
                  }
                },
              ),
```

并在文件顶部补充：

```dart
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:mighty_rabbit/features/auth/data/auth_repository.dart';
```

- [ ] **Step 6: 验证分析**

```bash
cd mighty_rabbit
flutter analyze
```

Expected: `No issues found!`

- [ ] **Step 7: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/pubspec.yaml mighty_rabbit/ios/Runner/Runner.entitlements \
  mighty_rabbit/lib/features/auth docs/ops/apple-signin-setup.md
git commit -m "feat(auth): add apple sign-in"
```

---

### Task 2: Google Sign-In 集成

**Files:**
- Modify: `mighty_rabbit/pubspec.yaml`
- Modify: `mighty_rabbit/ios/Runner/Info.plist`
- Modify: `mighty_rabbit/lib/features/auth/data/auth_repository.dart`
- Modify: `mighty_rabbit/lib/features/auth/presentation/login_page.dart`
- Modify: `mighty_rabbit/lib/config/env.dart`
- Create: `docs/ops/google-signin-setup.md`

- [ ] **Step 1: 增加依赖**

`pubspec.yaml` 增加：

```yaml
dependencies:
  google_sign_in: ^6.2.1
```

```bash
cd mighty_rabbit
flutter pub get
```

- [ ] **Step 2: 运维 Step：Firebase + Google Cloud Console**

创建 `docs/ops/google-signin-setup.md`：

````markdown
# Google Sign-In 配置（运维 Step）

## Android SHA-1

Debug：

    cd mighty_rabbit/android && ./gradlew signingReport

Release：拿出 keystore → `keytool -list -v -keystore mighty-rabbit.jks`。

把两条 SHA-1 都填到 Firebase Console → Project Settings → Your Apps → Android App → Add Fingerprint。

## google-services.json / GoogleService-Info.plist

下载最新版（SHA 更新后必须重新下）：
- Android: 放 `mighty_rabbit/android/app/google-services.json`
- iOS: 放 `mighty_rabbit/ios/Runner/GoogleService-Info.plist`

均已在 `.gitignore` 排除。

## OAuth Client IDs（Google Cloud Console）

1. APIs & Services → Credentials
2. 取到三个 Client ID：
   - iOS（bundle id = com.mightyrabbit.mightyRabbit）
   - Android（SHA-1 绑定）
   - Web（Supabase 需要这个给 id_token 做 audience 校验）
3. 记录 **Web Client ID**，后面 Supabase + Flutter 均用这个做 `serverClientId`

## Supabase Console

1. Authentication → Providers → Google → Enabled
2. Client IDs：填 Web Client ID（逗号分隔可多填）
3. Client Secret：Web Client Secret
4. Save

## 验证

Android / iOS 真机 → LoginPage 点 "使用 Google 登录" → 选账号 → 回到 `/discover`。
````

- [ ] **Step 3: iOS URL scheme**

编辑 `mighty_rabbit/ios/Runner/Info.plist`，在 `</dict>` 前新增（`REVERSED_CLIENT_ID` 从 `GoogleService-Info.plist` 里复制）：

```xml
<key>CFBundleURLTypes</key>
<array>
  <dict>
    <key>CFBundleTypeRole</key>
    <string>Editor</string>
    <key>CFBundleURLSchemes</key>
    <array>
      <string>com.googleusercontent.apps.REVERSED_CLIENT_ID</string>
    </array>
  </dict>
</array>
```

- [ ] **Step 4: Env 注入 + 扩展 AuthRepository**

在 `lib/config/env.dart` 类内追加：

```dart
  static const String googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
```

`auth_repository.dart` 顶部：

```dart
import 'package:google_sign_in/google_sign_in.dart';
import 'package:mighty_rabbit/config/env.dart';
```

类内追加：

```dart
  Future<AuthResponse> signInWithGoogle() async {
    final webClientId = Env.googleWebClientId;
    if (webClientId.isEmpty) {
      throw const AuthException('缺少 GOOGLE_WEB_CLIENT_ID');
    }

    final googleSignIn = GoogleSignIn(serverClientId: webClientId);
    final account = await googleSignIn.signIn();
    if (account == null) {
      throw const AuthException('用户取消了 Google 登录');
    }
    final auth = await account.authentication;
    final idToken = auth.idToken;
    final accessToken = auth.accessToken;
    if (idToken == null || accessToken == null) {
      throw const AuthException('Google 登录：缺少 token');
    }

    return supabase.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
      accessToken: accessToken,
    );
  }
```

- [ ] **Step 5: LoginPage 加按钮**

紧接 Apple 按钮下方：

```dart
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.g_mobiledata, size: 28),
                label: const Text('使用 Google 登录'),
                onPressed: () async {
                  try {
                    await ref.read(authRepositoryProvider).signInWithGoogle();
                    if (!mounted) return;
                    context.go('/discover');
                  } catch (e) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text('Google 登录失败：$e')));
                  }
                },
              ),
```

- [ ] **Step 6: 验证**

```bash
cd mighty_rabbit
flutter analyze
```

Expected: `No issues found!`

- [ ] **Step 7: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/pubspec.yaml mighty_rabbit/ios/Runner/Info.plist \
  mighty_rabbit/lib/features/auth mighty_rabbit/lib/config/env.dart \
  docs/ops/google-signin-setup.md
git commit -m "feat(auth): add google sign-in"
```

---

### Task 3: Deep links（/session/:id）

**Files:**
- Modify: `mighty_rabbit/ios/Runner/Runner.entitlements`
- Modify: `mighty_rabbit/ios/Runner/Info.plist`
- Modify: `mighty_rabbit/android/app/src/main/AndroidManifest.xml`
- Create: `docs/ops/deep-links-setup.md`

- [ ] **Step 1: 确定域名与 scheme**

产品使用：
- 自定义 scheme（兜底）：`mightyrabbit://session/<id>`
- 通用链接（iOS Universal Links / Android App Links）：`https://link.mightyrabbit.app/session/<id>`

- [ ] **Step 2: iOS Associated Domains + 自定义 scheme**

`Runner.entitlements` 增加：

```xml
<key>com.apple.developer.associated-domains</key>
<array>
  <string>applinks:link.mightyrabbit.app</string>
</array>
```

`Info.plist` 在已有 `CFBundleURLTypes`（Google）下再加一个 dict：

```xml
<dict>
  <key>CFBundleURLName</key>
  <string>app.mightyrabbit.deeplink</string>
  <key>CFBundleURLSchemes</key>
  <array><string>mightyrabbit</string></array>
</dict>
```

- [ ] **Step 3: Android intent filter**

在 `mighty_rabbit/android/app/src/main/AndroidManifest.xml` 的 `MainActivity` `<activity>` 段内增加：

```xml
<!-- App Links -->
<intent-filter android:autoVerify="true">
    <action android:name="android.intent.action.VIEW" />
    <category android:name="android.intent.category.DEFAULT" />
    <category android:name="android.intent.category.BROWSABLE" />
    <data android:scheme="https"
          android:host="link.mightyrabbit.app" />
</intent-filter>

<!-- 自定义 scheme（兜底） -->
<intent-filter>
    <action android:name="android.intent.action.VIEW" />
    <category android:name="android.intent.category.DEFAULT" />
    <category android:name="android.intent.category.BROWSABLE" />
    <data android:scheme="mightyrabbit" />
</intent-filter>
```

- [ ] **Step 4: 运维 Step：Supabase + well-known 文件**

创建 `docs/ops/deep-links-setup.md`：

````markdown
# Deep Links / Universal Links 配置

## Supabase Console

Authentication → URL Configuration → Redirect URLs 添加：

    mightyrabbit://auth-callback
    https://link.mightyrabbit.app/auth-callback

## apple-app-site-association

在 `link.mightyrabbit.app` 根部署 `/.well-known/apple-app-site-association`（无 `.json` 后缀，`Content-Type: application/json`）：

    {
      "applinks": {
        "apps": [],
        "details": [
          {
            "appID": "<TEAM_ID>.com.mightyrabbit.mightyRabbit",
            "paths": ["/session/*", "/host/*", "/auth-callback"]
          }
        ]
      }
    }

## assetlinks.json（Android）

部署 `/.well-known/assetlinks.json`：

    [{
      "relation": ["delegate_permission/common.handle_all_urls"],
      "target": {
        "namespace": "android_app",
        "package_name": "com.mightyrabbit.mighty_rabbit",
        "sha256_cert_fingerprints": ["<release sha256>"]
      }
    }]

## 验证命令

iOS：    xcrun simctl openurl booted "https://link.mightyrabbit.app/session/abc"
Android: adb shell am start -W -a android.intent.action.VIEW -d "https://link.mightyrabbit.app/session/abc"
````

- [ ] **Step 5: go_router 兼容性检查**

go_router 已通过 `MaterialApp.router` 自动消费 `didPushRouteInformation`，`/session/:id` 路由在 Plan 3 已加。确认 `app_router.dart` 的 `GoRoute(path: '/session/:id')` 存在；若不在 Shell 外则补一条与 Shell 平级的顶层路由，使深链能在未登录时直接展示。

- [ ] **Step 6: 手动验证冷启动深链**

```bash
xcrun simctl openurl booted "mightyrabbit://session/<真实 session id>"
adb shell am start -W -a android.intent.action.VIEW -d "mightyrabbit://session/<id>"
```

Expected：App 冷启动后直接停在该场次详情页。

- [ ] **Step 7: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/ios/Runner/Runner.entitlements mighty_rabbit/ios/Runner/Info.plist \
  mighty_rabbit/android/app/src/main/AndroidManifest.xml \
  docs/ops/deep-links-setup.md
git commit -m "feat: configure deep links and universal links"
```

---

### Task 4: App 图标

**Files:**
- Modify: `mighty_rabbit/pubspec.yaml`
- Create: `mighty_rabbit/assets/icon/icon.png`
- Create: `mighty_rabbit/assets/icon/icon_foreground.png`

- [ ] **Step 1: 放置占位图**

在 `mighty_rabbit/assets/icon/` 下放：
- `icon.png`：1024x1024，方角，不透明背景
- `icon_foreground.png`：1024x1024，中心 60% 可见，透明背景（Android adaptive）

> 正式设计稿未到之前用"白底紫色 M 字母"占位，上架前必须替换（已记入 release-checklist）。

- [ ] **Step 2: 增加依赖 + 配置**

`pubspec.yaml` dev_dependencies：

```yaml
dev_dependencies:
  flutter_launcher_icons: ^0.13.1
```

末尾追加：

```yaml
flutter_launcher_icons:
  android: "ic_launcher"
  ios: true
  image_path: "assets/icon/icon.png"
  adaptive_icon_background: "#FFFFFF"
  adaptive_icon_foreground: "assets/icon/icon_foreground.png"
  min_sdk_android: 23
  remove_alpha_ios: true
```

- [ ] **Step 3: 生成图标**

```bash
cd mighty_rabbit
flutter pub get
dart run flutter_launcher_icons
```

Expected：`android/app/src/main/res/mipmap-*`、`ios/Runner/Assets.xcassets/AppIcon.appiconset/` 被覆盖。

- [ ] **Step 4: 构建验证**

```bash
flutter build apk --debug
flutter build ios --debug --no-codesign
```

Expected：构建成功，模拟器打开看到新图标。

- [ ] **Step 5: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/pubspec.yaml mighty_rabbit/assets/icon \
  mighty_rabbit/android/app/src/main/res/mipmap* \
  mighty_rabbit/ios/Runner/Assets.xcassets/AppIcon.appiconset
git commit -m "feat: add launcher icons"
```

---

### Task 5: 启动页

**Files:**
- Modify: `mighty_rabbit/pubspec.yaml`
- Create: `mighty_rabbit/assets/splash/logo.png`

- [ ] **Step 1: 放置 logo**

`mighty_rabbit/assets/splash/logo.png`：512x512 透明底品牌 logo。

- [ ] **Step 2: 依赖 + 配置**

`pubspec.yaml` dev_dependencies：

```yaml
dev_dependencies:
  flutter_native_splash: ^2.4.0
```

末尾追加（品牌色 `#6B4FBB` 与 theme 一致）：

```yaml
flutter_native_splash:
  color: "#FFFFFF"
  image: assets/splash/logo.png
  color_dark: "#121212"
  image_dark: assets/splash/logo.png
  android_12:
    image: assets/splash/logo.png
    color: "#FFFFFF"
    image_dark: assets/splash/logo.png
    color_dark: "#121212"
  android: true
  ios: true
  web: false
```

- [ ] **Step 3: 生成**

```bash
cd mighty_rabbit
flutter pub get
dart run flutter_native_splash:create
```

Expected：Android `drawable*` 与 iOS `LaunchScreen.storyboard` 被更新。

- [ ] **Step 4: 验证**

```bash
flutter run
```

Expected：冷启动短暂显示白/深色底 + logo 后进入 App。

- [ ] **Step 5: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/pubspec.yaml mighty_rabbit/assets/splash \
  mighty_rabbit/android/app/src/main/res \
  mighty_rabbit/ios/Runner/Assets.xcassets \
  mighty_rabbit/ios/Runner/Base.lproj/LaunchScreen.storyboard \
  mighty_rabbit/ios/Runner/Info.plist
git commit -m "feat: add native splash screen"
```

---

### Task 6: 统一 ErrorView / EmptyView 并全局替换

**Files:**
- Create: `mighty_rabbit/lib/core/widgets/error_view.dart`
- Create: `mighty_rabbit/lib/core/widgets/empty_view.dart`
- Create: `mighty_rabbit/test/core/widgets/error_view_test.dart`
- Create: `mighty_rabbit/test/core/widgets/empty_view_test.dart`
- Modify: `mighty_rabbit/lib/features/discover/presentation/discover_page.dart`
- Modify: `mighty_rabbit/lib/features/search/presentation/search_page.dart`
- Modify: `mighty_rabbit/lib/features/profile/presentation/host_profile_page.dart`
- Modify: `mighty_rabbit/lib/features/profile/presentation/my_profile_page.dart`

- [ ] **Step 1: 写测试**

创建 `mighty_rabbit/test/core/widgets/empty_view_test.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/core/widgets/empty_view.dart';

void main() {
  testWidgets('EmptyView shows title and message', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: EmptyView(title: '空空如也', message: '暂无内容')),
    ));
    expect(find.text('空空如也'), findsOneWidget);
    expect(find.text('暂无内容'), findsOneWidget);
  });

  testWidgets('EmptyView action button triggers callback', (tester) async {
    var tapped = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: EmptyView(
          title: '还没场次',
          actionLabel: '去发布',
          onAction: () => tapped = true,
        ),
      ),
    ));
    await tester.tap(find.text('去发布'));
    expect(tapped, true);
  });
}
```

创建 `mighty_rabbit/test/core/widgets/error_view_test.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/core/widgets/error_view.dart';

void main() {
  testWidgets('ErrorView shows error and retry button', (tester) async {
    var retried = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ErrorView(
          error: Exception('网络抖动'),
          onRetry: () => retried = true,
        ),
      ),
    ));
    expect(find.textContaining('网络抖动'), findsOneWidget);
    await tester.tap(find.text('重试'));
    expect(retried, true);
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

```bash
cd mighty_rabbit
flutter test test/core/widgets/
```

Expected: 编译失败，`EmptyView` / `ErrorView` 未定义。

- [ ] **Step 3: 实现 EmptyView**

创建 `mighty_rabbit/lib/core/widgets/empty_view.dart`：

```dart
import 'package:flutter/material.dart';

/// 统一空态：图标 + 标题 + 副标题 + 可选按钮。
/// 业务层出现"空列表"时统一用本 widget，不要再写临时 Text。
class EmptyView extends StatelessWidget {
  const EmptyView({
    required this.title,
    this.message,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final String title;
  final String? message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: theme.colorScheme.outline),
            const SizedBox(height: 16),
            Text(title, style: theme.textTheme.titleMedium),
            if (message != null) ...[
              const SizedBox(height: 8),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 24),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 4: 实现 ErrorView**

创建 `mighty_rabbit/lib/core/widgets/error_view.dart`：

```dart
import 'package:flutter/material.dart';

/// 统一错误态：错误图标 + 可识别原因 + 重试按钮。
class ErrorView extends StatelessWidget {
  const ErrorView({
    required this.error,
    this.onRetry,
    this.title = '加载失败',
    super.key,
  });

  final Object error;
  final VoidCallback? onRetry;
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 64, color: theme.colorScheme.error),
            const SizedBox(height: 16),
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              '$error',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('重试'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 5: 跑测试通过**

```bash
flutter test test/core/widgets/
```

Expected: `All tests passed!`

- [ ] **Step 6: 替换 DiscoverPage 空/错态**

在 `lib/features/discover/presentation/discover_page.dart` 顶部 import：

```dart
import 'package:mighty_rabbit/core/widgets/error_view.dart';
import 'package:mighty_rabbit/core/widgets/empty_view.dart';
```

把原 `sessionsAsync.when(error: (e, _) => Text('加载失败：$e'), ...)` 改为：

```dart
error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(discoverSessionsProvider)),
```

空列表分支改为：

```dart
const EmptyView(
  title: '近 7 天暂无预告',
  message: '关注感兴趣的主讲人，新场次第一时间看到',
  icon: Icons.event_busy,
)
```

- [ ] **Step 7: 替换 SearchPage**

`search_page.dart` 中：
- 空关键词：`EmptyView(title: '搜你感兴趣的书', message: '书名 / 主讲人 / 标签', icon: Icons.search)`
- 无结果：`EmptyView(title: '没找到相关场次', message: '换个关键词试试')`
- 错误：`ErrorView(error: e, onRetry: ...)`

- [ ] **Step 8: 替换 HostProfilePage**

`host_profile_page.dart`：
- 加载失败 → `ErrorView`
- 历史场次为空 → `EmptyView(title: 'TA 还没开过场', icon: Icons.mic_off_outlined)`

- [ ] **Step 9: 替换 MyProfilePage**

`my_profile_page.dart` 的 profile 加载失败分支：

```dart
error: (e, _) => ErrorView(
  error: e,
  onRetry: () => ref.invalidate(profileByIdProvider(authUser.id)),
),
```

- [ ] **Step 10: 验证**

```bash
cd mighty_rabbit
flutter analyze
flutter test
```

Expected: 全绿。

- [ ] **Step 11: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib/core/widgets mighty_rabbit/test/core/widgets \
  mighty_rabbit/lib/features/discover mighty_rabbit/lib/features/search \
  mighty_rabbit/lib/features/profile
git commit -m "feat(ui): unify error and empty views across pages"
```

---

### Task 7: Accessibility pass

**Files:**
- Modify: `mighty_rabbit/lib/features/*/presentation/*.dart`（IconButton、网络图、avatar）
- Modify: `mighty_rabbit/lib/app.dart`
- Create: `mighty_rabbit/test/a11y/semantics_test.dart`

- [ ] **Step 1: IconButton semantic label 审计**

全项目搜索：

```bash
cd mighty_rabbit
grep -rn "IconButton(" lib/ | grep -v "tooltip"
```

对每一处 `IconButton`（返回、编辑、登出、设置等）补 `tooltip` 或 `Semantics` wrapper。例如 `my_profile_page.dart`：

```dart
IconButton(
  tooltip: '编辑资料',
  icon: const Icon(Icons.edit_outlined),
  onPressed: () => context.push('/me/edit'),
),
IconButton(
  tooltip: '登出',
  icon: const Icon(Icons.logout),
  onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
),
```

- [ ] **Step 2: 图片 semantic label**

对所有 `Image.network` / `CachedNetworkImage` / `CircleAvatar(backgroundImage:)` 包裹 `Semantics(label: ...)`；尤其场次卡片的书封面：

```dart
Semantics(
  label: '《${session.bookTitle}》封面',
  image: true,
  child: Image.network(session.bookCoverUrl, ...),
)
```

Avatar：

```dart
Semantics(
  label: '${user.nickname} 的头像',
  image: true,
  child: CircleAvatar(...),
)
```

- [ ] **Step 3: 字号支持 MediaQuery.textScaler**

在 `lib/app.dart` 的 `MaterialApp.router` 里加 `builder`，限制最大缩放避免布局爆炸：

```dart
return MaterialApp.router(
  // ... existing ...
  builder: (context, child) {
    final media = MediaQuery.of(context);
    final clamped = media.textScaler.clamp(
      minScaleFactor: 1.0,
      maxScaleFactor: 1.6,
    );
    return MediaQuery(
      data: media.copyWith(textScaler: clamped),
      child: child!,
    );
  },
);
```

- [ ] **Step 4: 对比度手测**

使用 Xcode Accessibility Inspector / Android Studio Layout Inspector 检查：
- 正文文字对背景对比度 ≥ 4.5:1
- 主按钮文字对按钮背景对比度 ≥ 3:1
- 次级灰文字（提示、时间戳）不低于 3:1

如发现低对比，去 `lib/config/theme.dart` 调整 `ColorScheme.fromSeed` 的 seedColor 或手动覆盖 `outline` / `onSurfaceVariant`。

- [ ] **Step 5: Semantics 回归测试**

创建 `mighty_rabbit/test/a11y/semantics_test.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('IconButton with tooltip exposes semantic label', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        appBar: AppBar(
          actions: [
            IconButton(
              tooltip: '编辑资料',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () {},
            ),
          ],
        ),
      ),
    ));

    final handle = tester.ensureSemantics();
    expect(find.bySemanticsLabel('编辑资料'), findsOneWidget);
    handle.dispose();
  });
}
```

- [ ] **Step 6: 跑分析 + 测试**

```bash
flutter analyze
flutter test test/a11y/
```

Expected: 全绿。

- [ ] **Step 7: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/lib mighty_rabbit/test/a11y
git commit -m "feat(a11y): add semantic labels and clamp text scaler"
```

---

### Task 8: Analytics（events 表 + 埋点）

**Files:**
- Create: `supabase/migrations/20260710000001_events.sql`
- Create: `mighty_rabbit/lib/core/analytics.dart`
- Create: `mighty_rabbit/test/core/analytics_test.dart`
- Modify: 各业务 controller / page 插入 `Analytics.instance.track(...)`

- [ ] **Step 1: 写 migration**

创建 `supabase/migrations/20260710000001_events.sql`：

```sql
-- ============================================================
-- 极简事件表：客户端直写，服务端不做聚合（MVP 阶段）
-- ============================================================
create table public.events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references public.users(id) on delete set null,
  kind text not null check (char_length(kind) between 1 and 64),
  data jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index events_user_id_idx on public.events (user_id);
create index events_kind_idx on public.events (kind);
create index events_created_at_idx on public.events (created_at desc);

alter table public.events enable row level security;

-- 只允许已登录用户往自己名下插入，不允许读（管理员走 service_role）
create policy "events_insert_self" on public.events for insert
  with check (auth.uid() = user_id);
```

- [ ] **Step 2: 应用 migration**

```bash
supabase migration up --local
supabase db execute --local --query "\d public.events"
```

Expected：events 表存在；`events_insert_self` policy 存在。

- [ ] **Step 3: 写 Analytics 测试（Fake client）**

创建 `mighty_rabbit/test/core/analytics_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mighty_rabbit/core/analytics.dart';

void main() {
  group('Analytics', () {
    test('track composes payload kind + data', () {
      final buf = <Map<String, dynamic>>[];
      final a = Analytics.forTest(sink: (row) => buf.add(row));
      a.track('session_view', {'session_id': 'abc'});
      expect(buf, hasLength(1));
      expect(buf.first['kind'], 'session_view');
      expect(buf.first['data'], {'session_id': 'abc'});
    });

    test('track swallows errors silently (fire-and-forget)', () async {
      final a = Analytics.forTest(sink: (_) => throw Exception('db down'));
      expect(() => a.track('x', const {}), returnsNormally);
    });
  });
}
```

- [ ] **Step 4: 实现 analytics.dart**

创建 `mighty_rabbit/lib/core/analytics.dart`：

```dart
import 'dart:async';
import 'package:mighty_rabbit/core/supabase_client.dart';

typedef AnalyticsSink = FutureOr<void> Function(Map<String, dynamic> row);

/// 极简埋点：客户端直接 insert 到 public.events。
/// Fire-and-forget：异常只记 log，不阻塞业务流。
class Analytics {
  Analytics._(this._sink);

  final AnalyticsSink _sink;

  static Analytics instance = Analytics._((row) async {
    await supabase.from('events').insert(row);
  });

  /// 单元测试注入 sink
  static Analytics forTest({required AnalyticsSink sink}) => Analytics._(sink);

  void track(String kind, Map<String, dynamic> data) {
    final userId = supabase.auth.currentUser?.id;
    final row = <String, dynamic>{
      'user_id': userId,
      'kind': kind,
      'data': data,
    };
    // fire-and-forget：任何异常都吞掉
    Future(() async {
      try {
        await _sink(row);
      } catch (_) {
        // ignore
      }
    });
  }
}
```

- [ ] **Step 5: 打点调用清单**

在以下位置添加 `Analytics.instance.track(...)`：

| 事件 kind | 触发位置 | 参数 |
|---|---|---|
| `session_view` | `SessionDetailPage.initState` | `{session_id}` |
| `rsvp_add` | `RsvpController.add` 成功后 | `{session_id}` |
| `rsvp_cancel` | `RsvpController.cancel` 成功后 | `{session_id}` |
| `session_publish` | `PublishController.create` 成功后 | `{session_id, category}` |
| `replay_upload` | `ReplayController.upload` 成功后 | `{session_id, type}` |
| `comment_add` | `CommentsController.post` 成功后 | `{session_id}` |
| `rating_submit` | `RatingsController.submit` 成功后 | `{session_id, score}` |

例如：

```dart
// session_detail_page.dart
@override
void initState() {
  super.initState();
  Analytics.instance.track('session_view', {'session_id': widget.sessionId});
}
```

- [ ] **Step 6: 验证**

```bash
cd mighty_rabbit
flutter analyze
flutter test test/core/analytics_test.dart
```

Expected: 全绿。

- [ ] **Step 7: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add supabase/migrations/20260710000001_events.sql \
  mighty_rabbit/lib/core/analytics.dart \
  mighty_rabbit/test/core/analytics_test.dart \
  mighty_rabbit/lib/features
git commit -m "feat(analytics): add events table and minimal tracking"
```

---

### Task 9: Sentry 崩溃上报

**Files:**
- Modify: `mighty_rabbit/pubspec.yaml`
- Modify: `mighty_rabbit/lib/config/env.dart`
- Modify: `mighty_rabbit/lib/main.dart`

- [ ] **Step 1: 依赖**

`pubspec.yaml` dependencies：

```yaml
dependencies:
  sentry_flutter: ^8.9.0
```

```bash
cd mighty_rabbit
flutter pub get
```

- [ ] **Step 2: Env 增加 DSN**

`lib/config/env.dart` 追加：

```dart
  static const String sentryDsn = String.fromEnvironment('SENTRY_DSN');
  static const String appEnv =
      String.fromEnvironment('APP_ENV', defaultValue: 'development');
```

- [ ] **Step 3: 包裹 main**

覆盖 `lib/main.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/app.dart';
import 'package:mighty_rabbit/config/env.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!Env.isConfigured) {
    throw StateError('Missing SUPABASE_URL / SUPABASE_ANON_KEY.');
  }
  await initSupabase(url: Env.supabaseUrl, anonKey: Env.supabaseAnonKey);

  await SentryFlutter.init(
    (options) {
      options.dsn = Env.sentryDsn;
      options.environment = Env.appEnv;
      options.tracesSampleRate = Env.appEnv == 'production' ? 0.1 : 1.0;
      options.enableAutoSessionTracking = true;
      // 隐私：禁止默认截取面包屑里的用户数据
      options.sendDefaultPii = false;
    },
    appRunner: () =>
        runApp(const ProviderScope(child: MightyRabbitApp())),
  );
}
```

当 `SENTRY_DSN` 为空时，Sentry 自动变 no-op，本地开发无副作用。

- [ ] **Step 4: 手动抛测试异常**

在任一页面临时加按钮：

```dart
FilledButton(
  onPressed: () { throw StateError('sentry-smoke'); },
  child: const Text('crash'),
)
```

`flutter run --dart-define=SENTRY_DSN=<dev dsn> --dart-define=APP_ENV=development ...`，点按钮后到 Sentry 项目看到事件。验证完回退。

- [ ] **Step 5: 验证分析**

```bash
flutter analyze
```

Expected: `No issues found!`

- [ ] **Step 6: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/pubspec.yaml mighty_rabbit/lib/config/env.dart mighty_rabbit/lib/main.dart
git commit -m "feat: integrate sentry crash reporting"
```

---

### Task 10: Content moderation MVP

**Files:**
- Create: `supabase/migrations/20260710000002_reports.sql`
- Create: `mighty_rabbit/lib/features/moderation/data/report_repository.dart`
- Create: `mighty_rabbit/lib/features/moderation/presentation/report_dialog.dart`
- Modify: `mighty_rabbit/lib/features/session/presentation/session_detail_page.dart`
- Modify: `mighty_rabbit/lib/features/session/presentation/widgets/comment_list.dart`
- Create: `docs/ops/moderation.md`

- [ ] **Step 1: 写 migration**

创建 `supabase/migrations/20260710000002_reports.sql`：

```sql
-- ============================================================
-- 举报表：仅支持用户插入 + 管理员用 service_role 查询
-- ============================================================
create type public.report_target_type as enum ('session', 'comment');
create type public.report_reason as enum (
  'harassment',  -- 骚扰
  'sexual',      -- 色情
  'violence',    -- 暴力
  'other'        -- 其他（必填 detail）
);

create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.users(id) on delete cascade,
  target_type public.report_target_type not null,
  target_id uuid not null,
  reason public.report_reason not null,
  detail text check (char_length(detail) <= 500),
  created_at timestamptz not null default now()
);

create index reports_target_idx on public.reports (target_type, target_id);
create index reports_created_at_idx on public.reports (created_at desc);

alter table public.reports enable row level security;

create policy "reports_insert_self" on public.reports for insert
  with check (auth.uid() = reporter_id);
-- 不暴露 select / update / delete，管理员走 service_role
```

- [ ] **Step 2: 应用 migration**

```bash
supabase migration up --local
supabase db execute --local --query "\d public.reports"
```

Expected: `reports` 表 + `reports_insert_self` policy。

- [ ] **Step 3: ReportRepository**

创建 `mighty_rabbit/lib/features/moderation/data/report_repository.dart`：

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/core/supabase_client.dart';

enum ReportTargetType { session, comment }

enum ReportReason { harassment, sexual, violence, other }

extension ReportReasonLabel on ReportReason {
  String get label => switch (this) {
        ReportReason.harassment => '骚扰 / 辱骂',
        ReportReason.sexual => '色情低俗',
        ReportReason.violence => '暴力血腥',
        ReportReason.other => '其他',
      };
  String get value => name;
}

class ReportRepository {
  const ReportRepository();

  Future<void> submit({
    required ReportTargetType targetType,
    required String targetId,
    required ReportReason reason,
    String? detail,
  }) async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) throw StateError('未登录');
    await supabase.from('reports').insert({
      'reporter_id': userId,
      'target_type': targetType.name,
      'target_id': targetId,
      'reason': reason.name,
      'detail': detail,
    });
  }
}

final reportRepositoryProvider =
    Provider<ReportRepository>((ref) => const ReportRepository());
```

- [ ] **Step 4: ReportDialog**

创建 `mighty_rabbit/lib/features/moderation/presentation/report_dialog.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mighty_rabbit/features/moderation/data/report_repository.dart';

class ReportDialog extends ConsumerStatefulWidget {
  const ReportDialog({
    required this.targetType,
    required this.targetId,
    super.key,
  });

  final ReportTargetType targetType;
  final String targetId;

  static Future<void> show({
    required BuildContext context,
    required ReportTargetType targetType,
    required String targetId,
  }) {
    return showDialog(
      context: context,
      builder: (_) => ReportDialog(targetType: targetType, targetId: targetId),
    );
  }

  @override
  ConsumerState<ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends ConsumerState<ReportDialog> {
  ReportReason _reason = ReportReason.harassment;
  final _detailCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _detailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_reason == ReportReason.other && _detailCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('选择"其他"时请填写详情')));
      return;
    }
    setState(() => _submitting = true);
    try {
      await ref.read(reportRepositoryProvider).submit(
            targetType: widget.targetType,
            targetId: widget.targetId,
            reason: _reason,
            detail: _detailCtrl.text.trim().isEmpty
                ? null
                : _detailCtrl.text.trim(),
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已收到举报，感谢反馈')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('举报失败：$e')));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('举报内容'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final r in ReportReason.values)
            RadioListTile<ReportReason>(
              value: r,
              groupValue: _reason,
              onChanged: (v) => setState(() => _reason = v!),
              title: Text(r.label),
              contentPadding: EdgeInsets.zero,
            ),
          const SizedBox(height: 8),
          TextField(
            controller: _detailCtrl,
            maxLength: 500,
            maxLines: 3,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              labelText: _reason == ReportReason.other ? '详情（必填）' : '详情（可选）',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('提交'),
        ),
      ],
    );
  }
}
```

- [ ] **Step 5: 接入 session detail 右上菜单**

`session_detail_page.dart` 的 AppBar `actions`：

```dart
PopupMenuButton<String>(
  onSelected: (v) {
    if (v == 'report') {
      ReportDialog.show(
        context: context,
        targetType: ReportTargetType.session,
        targetId: widget.sessionId,
      );
    }
  },
  itemBuilder: (_) => const [
    PopupMenuItem(value: 'report', child: Text('举报场次')),
  ],
),
```

- [ ] **Step 6: comment 长按菜单接入**

在 `widgets/comment_list.dart` 的 `ListTile` 外包 `GestureDetector(onLongPress: ...)`：

```dart
GestureDetector(
  onLongPress: () {
    showModalBottomSheet(
      context: context,
      builder: (_) => ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            leading: const Icon(Icons.flag_outlined),
            title: const Text('举报此评论'),
            onTap: () {
              Navigator.of(context).pop();
              ReportDialog.show(
                context: context,
                targetType: ReportTargetType.comment,
                targetId: comment.id,
              );
            },
          ),
        ],
      ),
    );
  },
  child: ListTile(...),  // 原有评论内容
)
```

- [ ] **Step 7: 管理员 SQL 脚本**

创建 `docs/ops/moderation.md`：

````markdown
# 内容审核手册（MVP）

MVP 阶段举报不做 App 内审核台，管理员使用 `service_role` key 直接查 Supabase SQL Editor。

## 近 7 天举报

    select r.created_at, r.target_type, r.target_id, r.reason, r.detail,
           u.nickname as reporter
    from public.reports r
    join public.users u on u.id = r.reporter_id
    where r.created_at > now() - interval '7 days'
    order by r.created_at desc;

## 高频被举报场次（阈值 3 次）

    select target_id, count(*) cnt
    from public.reports
    where target_type = 'session' and created_at > now() - interval '30 days'
    group by target_id
    having count(*) >= 3
    order by cnt desc;

## 处置动作

- **隐藏场次**：`update public.sessions set status = 'cancelled' where id = '<uuid>';`
- **删除评论**：`delete from public.comments where id = '<uuid>';`
- **封禁用户**（谨慎）：在 auth.users 禁用 → `update auth.users set banned_until = '2099-01-01' where id = '<uuid>';`

所有处置操作必须同时在飞书工单里留记录（字段：时间 / 操作者 / 目标 id / 原因 / 动作）。
````

- [ ] **Step 8: 验证分析**

```bash
cd mighty_rabbit
flutter analyze
```

Expected: `No issues found!`

- [ ] **Step 9: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add supabase/migrations/20260710000002_reports.sql \
  mighty_rabbit/lib/features/moderation \
  mighty_rabbit/lib/features/session \
  docs/ops/moderation.md
git commit -m "feat(moderation): add reports table, report dialog, and admin sql"
```

---

### Task 11: Privacy Policy + Terms of Service

**Files:**
- Create: `mighty_rabbit/assets/docs/privacy.md`
- Create: `mighty_rabbit/assets/docs/terms.md`
- Modify: `mighty_rabbit/pubspec.yaml`（添加 flutter_markdown + 资源声明）
- Create: `mighty_rabbit/lib/features/legal/presentation/legal_page.dart`
- Modify: `mighty_rabbit/lib/router/app_router.dart`
- Modify: `mighty_rabbit/lib/features/profile/presentation/my_profile_page.dart`

- [ ] **Step 1: 依赖 + 资源声明**

`pubspec.yaml` dependencies：

```yaml
dependencies:
  flutter_markdown: ^0.7.3
```

`flutter:` 段的 `assets:`：

```yaml
flutter:
  assets:
    - assets/icon/
    - assets/splash/
    - assets/docs/
```

- [ ] **Step 2: 写占位隐私 / 条款**

创建 `mighty_rabbit/assets/docs/privacy.md`：

```markdown
# 隐私政策

**最后更新：2026-05-08**

Mighty Rabbit（"我们"）尊重并保护每一位用户（"你"）的个人隐私。本政策说明我们如何收集、使用、存储和保护你的信息。

## 1. 收集的信息

- **账号信息**：手机号（用于 OTP 登录）、Apple ID / Google 账号（如使用第三方登录）、昵称、头像、简介
- **使用信息**：你预约、参与、评论、评分、关注的场次记录
- **设备信息**：崩溃日志（通过 Sentry，不含个人标识）、设备型号、系统版本
- **通知**：我们通过 FCM / APNs 向你推送预约提醒和关注动态

## 2. 使用方式

- 提供核心功能（登录、预约、推送）
- 改善体验（崩溃修复、性能监控）
- 不会出售你的个人信息给第三方

## 3. 存储与安全

- 数据托管在 Supabase（Amazon Web Services 新加坡区域）
- 敏感字段（手机号）仅以哈希形式在数据库，明文仅在 OTP 发送期间短暂存在
- 账号注销后 30 天内清除所有业务数据

## 4. 你的权利

- 查看 / 修改 / 删除你的资料（App 内"我的 → 编辑资料"）
- 注销账号（请发邮件至 privacy@mightyrabbit.app）
- 撤回通知授权（系统设置）

## 5. 联系我们

如对本政策有疑问，发邮件至 privacy@mightyrabbit.app。

---

> 注：本文为 MVP 占位版本，正式发版前须由法务审核。
```

创建 `mighty_rabbit/assets/docs/terms.md`：

```markdown
# 用户协议

**最后更新：2026-05-08**

欢迎使用 Mighty Rabbit。使用前请阅读并同意以下条款。

## 1. 账号

- 你需年满 14 周岁；未成年人须监护人同意
- 一人一号；禁止冒用、出售、转让账号

## 2. 内容规范

作为主讲人 / 听众，禁止在平台发布或传播：

- 侵犯第三方知识产权（含书籍整本朗读 / 完整章节复述）
- 色情、暴力、赌博、毒品、恐怖主义内容
- 人身攻击、歧视、骚扰
- 广告、传销、诈骗信息
- 法律法规禁止的其他内容

违反者我们有权立即下架场次 / 封禁账号，情节严重者移交司法机关。

## 3. 版权责任

**主讲人对其分享内容的版权承担全部责任。** 平台仅提供活动组织工具，不对主讲内容做事前审查。权利人发现侵权可通过 App 内"举报"或邮件 copyright@mightyrabbit.app 举证投诉。

## 4. 外部会议室

MVP 阶段场次在第三方会议室（腾讯会议 / Google Meet 等）进行，该第三方的服务条款同时适用。平台不对会议室内发生的事项承担直接责任。

## 5. 免责

- 不可抗力（自然灾害 / 政府要求 / 第三方服务中断）导致的服务中断
- 用户因使用服务产生的任何间接损失

## 6. 条款变更

我们可能修订条款，重大变更会以 App 内通知方式告知。继续使用视为接受新条款。

## 7. 联系

- 合规：legal@mightyrabbit.app
- 举报：report@mightyrabbit.app

---

> 注：本文为 MVP 占位版本，正式发版前须由法务审核。
```

- [ ] **Step 3: LegalPage**

创建 `mighty_rabbit/lib/features/legal/presentation/legal_page.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

class LegalPage extends StatelessWidget {
  const LegalPage({required this.kind, super.key});

  final LegalKind kind;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(kind.title)),
      body: FutureBuilder<String>(
        future: rootBundle.loadString(kind.assetPath),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return Markdown(
            data: snap.data!,
            padding: const EdgeInsets.all(24),
          );
        },
      ),
    );
  }
}

enum LegalKind {
  privacy('隐私政策', 'assets/docs/privacy.md'),
  terms('用户协议', 'assets/docs/terms.md');

  const LegalKind(this.title, this.assetPath);
  final String title;
  final String assetPath;
}
```

- [ ] **Step 4: 接入路由**

在 `lib/router/app_router.dart` 的 `AppRoutes` 类加：

```dart
  static const privacy = '/privacy';
  static const terms = '/terms';
```

与 Shell 平级加两条：

```dart
GoRoute(
  path: AppRoutes.privacy,
  builder: (_, __) => const LegalPage(kind: LegalKind.privacy),
),
GoRoute(
  path: AppRoutes.terms,
  builder: (_, __) => const LegalPage(kind: LegalKind.terms),
),
```

- [ ] **Step 5: MyProfilePage 底部入口**

`my_profile_page.dart` 在 `ListView` 最下方追加：

```dart
const Divider(height: 40),
ListTile(
  leading: const Icon(Icons.privacy_tip_outlined),
  title: const Text('隐私政策'),
  trailing: const Icon(Icons.chevron_right),
  onTap: () => context.push('/privacy'),
),
ListTile(
  leading: const Icon(Icons.description_outlined),
  title: const Text('用户协议'),
  trailing: const Icon(Icons.chevron_right),
  onTap: () => context.push('/terms'),
),
```

- [ ] **Step 6: 验证**

```bash
cd mighty_rabbit
flutter pub get
flutter analyze
```

Expected: `No issues found!`

- [ ] **Step 7: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/pubspec.yaml mighty_rabbit/assets/docs \
  mighty_rabbit/lib/features/legal mighty_rabbit/lib/router \
  mighty_rabbit/lib/features/profile
git commit -m "feat(legal): add privacy policy and terms of service"
```

---

### Task 12: 关于页

**Files:**
- Modify: `mighty_rabbit/pubspec.yaml`
- Create: `mighty_rabbit/lib/features/about/presentation/about_page.dart`
- Modify: `mighty_rabbit/lib/router/app_router.dart`
- Modify: `mighty_rabbit/lib/features/profile/presentation/my_profile_page.dart`

- [ ] **Step 1: 依赖**

`pubspec.yaml` dependencies：

```yaml
dependencies:
  package_info_plus: ^8.0.0
```

```bash
cd mighty_rabbit
flutter pub get
```

- [ ] **Step 2: AboutPage**

创建 `mighty_rabbit/lib/features/about/presentation/about_page.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('关于')),
      body: FutureBuilder<PackageInfo>(
        future: PackageInfo.fromPlatform(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final info = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 32),
              const Center(
                child: CircleAvatar(
                  radius: 40,
                  child: Icon(Icons.menu_book, size: 40),
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: Text('Mighty Rabbit',
                    style: Theme.of(context).textTheme.headlineSmall),
              ),
              const SizedBox(height: 4),
              Center(
                child: Text('版本 ${info.version} (${info.buildNumber})',
                    style: Theme.of(context).textTheme.bodySmall),
              ),
              const SizedBox(height: 40),
              const ListTile(
                leading: Icon(Icons.mail_outline),
                title: Text('联系我们'),
                subtitle: Text('hello@mightyrabbit.app'),
              ),
              ListTile(
                leading: const Icon(Icons.gavel_outlined),
                title: const Text('开源许可'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'Mighty Rabbit',
                  applicationVersion: '${info.version} (${info.buildNumber})',
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
```

- [ ] **Step 3: 路由**

`app_router.dart` 的 `AppRoutes` 追加：

```dart
  static const about = '/about';
```

与 Shell 平级加：

```dart
GoRoute(path: AppRoutes.about, builder: (_, __) => const AboutPage()),
```

- [ ] **Step 4: MyProfilePage 入口**

`my_profile_page.dart` 在条款下方追加：

```dart
ListTile(
  leading: const Icon(Icons.info_outline),
  title: const Text('关于 Mighty Rabbit'),
  trailing: const Icon(Icons.chevron_right),
  onTap: () => context.push('/about'),
),
```

- [ ] **Step 5: 验证**

```bash
cd mighty_rabbit
flutter analyze
```

Expected: `No issues found!`

- [ ] **Step 6: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/pubspec.yaml mighty_rabbit/lib/features/about \
  mighty_rabbit/lib/router mighty_rabbit/lib/features/profile
git commit -m "feat: add about page with version and licenses"
```

---

### Task 13: iOS Fastlane

**Files:**
- Create: `mighty_rabbit/ios/fastlane/Fastfile`
- Create: `mighty_rabbit/ios/fastlane/Appfile`
- Create: `mighty_rabbit/ios/fastlane/Matchfile`
- Create: `mighty_rabbit/ios/Gemfile`

- [ ] **Step 1: Gemfile**

创建 `mighty_rabbit/ios/Gemfile`：

```ruby
source "https://rubygems.org"

gem "fastlane", "~> 2.220"
gem "cocoapods"
```

本地：

```bash
cd mighty_rabbit/ios
bundle install
```

- [ ] **Step 2: Appfile**

创建 `mighty_rabbit/ios/fastlane/Appfile`：

```ruby
app_identifier("com.mightyrabbit.mightyRabbit")
apple_id(ENV["APPLE_ID"])
team_id(ENV["APPLE_TEAM_ID"])
itc_team_id(ENV["APPLE_ITC_TEAM_ID"])
```

- [ ] **Step 3: Matchfile**

创建 `mighty_rabbit/ios/fastlane/Matchfile`：

```ruby
git_url(ENV["MATCH_GIT_URL"])       # 私有仓库（如 git@github.com:mightyrabbit/certs.git）
storage_mode("git")
type("appstore")
app_identifier(["com.mightyrabbit.mightyRabbit"])
username(ENV["APPLE_ID"])
```

- [ ] **Step 4: Fastfile**

创建 `mighty_rabbit/ios/fastlane/Fastfile`：

```ruby
default_platform(:ios)

platform :ios do
  before_all do
    setup_ci if ENV["CI"]
  end

  desc "Build and upload to TestFlight"
  lane :beta do
    api_key = app_store_connect_api_key(
      key_id:      ENV["APP_STORE_CONNECT_KEY_ID"],
      issuer_id:   ENV["APP_STORE_CONNECT_ISSUER_ID"],
      key_content: ENV["APP_STORE_CONNECT_KEY_P8"],  # base64 of .p8 file
      is_key_content_base64: true,
      in_house: false,
    )

    match(type: "appstore", readonly: is_ci, api_key: api_key)

    version = ENV["APP_VERSION"] || get_version_number(xcodeproj: "Runner.xcodeproj")
    build_number = ENV["GITHUB_RUN_NUMBER"] || latest_testflight_build_number(api_key: api_key).to_i + 1

    increment_version_number(version_number: version, xcodeproj: "Runner.xcodeproj")
    increment_build_number(build_number: build_number, xcodeproj: "Runner.xcodeproj")

    # flutter build ipa 已在 CI 预先跑过；此处 gym 对产物再次签名
    gym(
      workspace: "Runner.xcworkspace",
      scheme: "Runner",
      configuration: "Release",
      export_method: "app-store",
      output_directory: "../build/ios/ipa",
      output_name: "mighty-rabbit.ipa",
      clean: true,
    )

    pilot(
      api_key: api_key,
      ipa: "../build/ios/ipa/mighty-rabbit.ipa",
      skip_waiting_for_build_processing: true,
      changelog: ENV["RELEASE_NOTES"] || "Internal build",
    )
  end

  desc "Submit current TestFlight build to App Store review"
  lane :release do
    api_key = app_store_connect_api_key(
      key_id:      ENV["APP_STORE_CONNECT_KEY_ID"],
      issuer_id:   ENV["APP_STORE_CONNECT_ISSUER_ID"],
      key_content: ENV["APP_STORE_CONNECT_KEY_P8"],
      is_key_content_base64: true,
    )
    deliver(
      api_key: api_key,
      submit_for_review: true,
      automatic_release: false,
      force: true,
      skip_screenshots: true,
      skip_metadata: false,
      precheck_include_in_app_purchases: false,
    )
  end
end
```

- [ ] **Step 5: 本地 dry-run**

```bash
cd mighty_rabbit/ios
bundle exec fastlane lanes
```

Expected：列出 `beta` / `release` 两条 lane。

- [ ] **Step 6: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/ios/fastlane mighty_rabbit/ios/Gemfile
git commit -m "build(ios): add fastlane beta and release lanes"
```

---

### Task 14: Android Fastlane

**Files:**
- Create: `mighty_rabbit/android/fastlane/Fastfile`
- Create: `mighty_rabbit/android/fastlane/Appfile`
- Create: `mighty_rabbit/android/Gemfile`

- [ ] **Step 1: Gemfile**

创建 `mighty_rabbit/android/Gemfile`：

```ruby
source "https://rubygems.org"

gem "fastlane", "~> 2.220"
```

```bash
cd mighty_rabbit/android
bundle install
```

- [ ] **Step 2: Appfile**

创建 `mighty_rabbit/android/fastlane/Appfile`：

```ruby
json_key_file(ENV["ANDROID_SERVICE_ACCOUNT_JSON_PATH"] || "./service-account.json")
package_name("com.mightyrabbit.mighty_rabbit")
```

> service account JSON 从 Google Cloud Console → IAM & Admin → Service Accounts 下载；在 Play Console → 设置 → API 访问 绑定此账号并授予 "发布管理员" 权限。CI 里通过 secret 写文件。

- [ ] **Step 3: Fastfile**

创建 `mighty_rabbit/android/fastlane/Fastfile`：

```ruby
default_platform(:android)

platform :android do
  desc "Upload AAB to Play internal track"
  lane :beta do
    # flutter build appbundle 已在外层 CI 跑过，产物：build/app/outputs/bundle/release/app-release.aab
    upload_to_play_store(
      track: "internal",
      release_status: "draft",
      aab: "../build/app/outputs/bundle/release/app-release.aab",
      json_key: ENV["ANDROID_SERVICE_ACCOUNT_JSON_PATH"],
      skip_upload_metadata: true,
      skip_upload_images: true,
      skip_upload_screenshots: true,
    )
  end

  desc "Promote internal build to production"
  lane :release do
    upload_to_play_store(
      track_promote_to: "production",
      track: "internal",
      rollout: "0.2",  # 20% 灰度
      json_key: ENV["ANDROID_SERVICE_ACCOUNT_JSON_PATH"],
      skip_upload_apk: true,
      skip_upload_aab: true,
      skip_upload_metadata: false,
    )
  end
end
```

- [ ] **Step 4: 本地验证**

```bash
cd mighty_rabbit/android
bundle exec fastlane lanes
```

Expected：列出 `beta` / `release`。

- [ ] **Step 5: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add mighty_rabbit/android/fastlane mighty_rabbit/android/Gemfile
git commit -m "build(android): add fastlane beta and release lanes"
```

---

### Task 15: GitHub Actions 发布 workflow

**Files:**
- Create: `.github/workflows/release.yml`
- Modify: `README.md`（新增 secrets 清单）

- [ ] **Step 1: 写 release.yml**

创建 `.github/workflows/release.yml`：

```yaml
name: Release

on:
  push:
    tags:
      - 'v*'   # e.g. v0.1.0

jobs:
  ios-beta:
    name: iOS TestFlight
    runs-on: macos-14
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

      - uses: ruby/setup-ruby@v1
        with:
          ruby-version: "3.2"
          bundler-cache: true
          working-directory: mighty_rabbit/ios

      - name: Write GoogleService-Info.plist
        run: echo "$GOOGLE_SERVICE_INFO_PLIST" | base64 -d > ios/Runner/GoogleService-Info.plist
        env:
          GOOGLE_SERVICE_INFO_PLIST: ${{ secrets.GOOGLE_SERVICE_INFO_PLIST }}

      - name: Flutter deps
        run: flutter pub get

      - name: Flutter build ipa (unsigned)
        run: |
          flutter build ios --release --no-codesign \
            --dart-define=SUPABASE_URL=${{ secrets.SUPABASE_URL }} \
            --dart-define=SUPABASE_ANON_KEY=${{ secrets.SUPABASE_ANON_KEY }} \
            --dart-define=SENTRY_DSN=${{ secrets.SENTRY_DSN }} \
            --dart-define=GOOGLE_WEB_CLIENT_ID=${{ secrets.GOOGLE_WEB_CLIENT_ID }} \
            --dart-define=APP_ENV=production

      - name: Fastlane beta
        working-directory: mighty_rabbit/ios
        env:
          APPLE_ID: ${{ secrets.APPLE_ID }}
          APPLE_TEAM_ID: ${{ secrets.APPLE_TEAM_ID }}
          APPLE_ITC_TEAM_ID: ${{ secrets.APPLE_ITC_TEAM_ID }}
          MATCH_GIT_URL: ${{ secrets.MATCH_GIT_URL }}
          MATCH_PASSWORD: ${{ secrets.MATCH_PASSWORD }}
          MATCH_GIT_BASIC_AUTHORIZATION: ${{ secrets.MATCH_GIT_BASIC_AUTHORIZATION }}
          APP_STORE_CONNECT_KEY_ID: ${{ secrets.APP_STORE_CONNECT_KEY_ID }}
          APP_STORE_CONNECT_ISSUER_ID: ${{ secrets.APP_STORE_CONNECT_ISSUER_ID }}
          APP_STORE_CONNECT_KEY_P8: ${{ secrets.APP_STORE_CONNECT_KEY_P8 }}
          APP_VERSION: ${{ github.ref_name }}
          RELEASE_NOTES: ${{ github.event.head_commit.message }}
        run: bundle exec fastlane beta

  android-beta:
    name: Android Play Internal
    runs-on: ubuntu-latest
    defaults:
      run:
        working-directory: mighty_rabbit
    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: "17"

      - uses: subosito/flutter-action@v2
        with:
          channel: stable
          flutter-version: "3.22.x"
          cache: true

      - uses: ruby/setup-ruby@v1
        with:
          ruby-version: "3.2"
          bundler-cache: true
          working-directory: mighty_rabbit/android

      - name: Write keystore
        run: echo "$ANDROID_KEYSTORE_BASE64" | base64 -d > android/app/release.jks
        env:
          ANDROID_KEYSTORE_BASE64: ${{ secrets.ANDROID_KEYSTORE_BASE64 }}

      - name: Write key.properties
        run: |
          cat > android/key.properties <<EOF
          storePassword=${{ secrets.ANDROID_KEYSTORE_PASSWORD }}
          keyPassword=${{ secrets.ANDROID_KEY_PASSWORD }}
          keyAlias=${{ secrets.ANDROID_KEY_ALIAS }}
          storeFile=release.jks
          EOF

      - name: Write google-services.json
        run: echo "$ANDROID_GOOGLE_SERVICES_JSON" | base64 -d > android/app/google-services.json
        env:
          ANDROID_GOOGLE_SERVICES_JSON: ${{ secrets.ANDROID_GOOGLE_SERVICES_JSON }}

      - name: Write service account
        run: echo "$ANDROID_SERVICE_ACCOUNT_JSON" | base64 -d > android/service-account.json
        env:
          ANDROID_SERVICE_ACCOUNT_JSON: ${{ secrets.ANDROID_SERVICE_ACCOUNT_JSON }}

      - name: Flutter deps
        run: flutter pub get

      - name: Build appbundle
        run: |
          flutter build appbundle --release \
            --dart-define=SUPABASE_URL=${{ secrets.SUPABASE_URL }} \
            --dart-define=SUPABASE_ANON_KEY=${{ secrets.SUPABASE_ANON_KEY }} \
            --dart-define=SENTRY_DSN=${{ secrets.SENTRY_DSN }} \
            --dart-define=GOOGLE_WEB_CLIENT_ID=${{ secrets.GOOGLE_WEB_CLIENT_ID }} \
            --dart-define=APP_ENV=production

      - name: Fastlane beta
        working-directory: mighty_rabbit/android
        env:
          ANDROID_SERVICE_ACCOUNT_JSON_PATH: ./service-account.json
        run: bundle exec fastlane beta
```

- [ ] **Step 2: GitHub Secrets 清单**

在 `README.md` 末尾追加一节：

````markdown
## 发布所需 GitHub Secrets

| Secret | 说明 |
|---|---|
| `SUPABASE_URL` / `SUPABASE_ANON_KEY` | 生产 Supabase |
| `SENTRY_DSN` | Sentry 项目 DSN |
| `GOOGLE_WEB_CLIENT_ID` | Google Sign-In Web Client ID |
| `APPLE_ID` | 开发者邮箱 |
| `APPLE_TEAM_ID` / `APPLE_ITC_TEAM_ID` | Apple Developer + iTunes Connect Team ID |
| `APP_STORE_CONNECT_KEY_ID` | App Store Connect API Key ID |
| `APP_STORE_CONNECT_ISSUER_ID` | 同上，Issuer ID |
| `APP_STORE_CONNECT_KEY_P8` | .p8 文件 base64 |
| `MATCH_GIT_URL` | match 证书仓库 URL |
| `MATCH_PASSWORD` | match 加密口令 |
| `MATCH_GIT_BASIC_AUTHORIZATION` | 访问 match 仓库的 basic auth（base64） |
| `GOOGLE_SERVICE_INFO_PLIST` | iOS Firebase 配置 base64 |
| `ANDROID_KEYSTORE_BASE64` | release keystore base64 |
| `ANDROID_KEYSTORE_PASSWORD` / `ANDROID_KEY_PASSWORD` / `ANDROID_KEY_ALIAS` | keystore 凭证 |
| `ANDROID_GOOGLE_SERVICES_JSON` | Android Firebase 配置 base64 |
| `ANDROID_SERVICE_ACCOUNT_JSON` | Play Console service account base64 |

本地生成 base64：`base64 -i <file> | pbcopy`（macOS）。
````

- [ ] **Step 3: 本地验证 YAML**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
python3 -c "import yaml; yaml.safe_load(open('.github/workflows/release.yml'))"
```

Expected：无输出。

- [ ] **Step 4: Commit**

```bash
git add .github/workflows/release.yml README.md
git commit -m "ci: add release workflow for ios/android beta"
```

- [ ] **Step 5: 首次 dry-run**

```bash
git tag v0.0.1-dry
git push origin v0.0.1-dry
```

到 GitHub Actions 看 `Release` workflow，预期先在 ios-beta 构建环节跑起来；如 secrets 配置齐全则应最终推到 TestFlight 内部测试。若失败查日志逐项补 secret。

验证完删 tag：

```bash
git push --delete origin v0.0.1-dry
git tag -d v0.0.1-dry
```

---

### Task 16: App Store Connect 元数据模板

**Files:**
- Create: `docs/store/appstore-metadata.md`

- [ ] **Step 1: 写模板**

创建 `docs/store/appstore-metadata.md`：

````markdown
# App Store Connect 元数据（简体中文主区）

## 名称（30 字）

Mighty Rabbit：读书活动

## 副标题（30 字）

和书友一起线上共读

## 关键词（100 字符，逗号分隔）

读书,共读,书友,读书会,阅读,讲书,领读,读书活动,书籍,分享,文学,社科,商业

## 描述（4000 字）

Mighty Rabbit 是一个由用户自发组织、以"主讲人在特定时间讲某本书"为核心内容的读书活动平台。

你可以：
- 发现 —— 每天推送近 7 天的读书直播预告，按书籍分类浏览
- 预约 —— 一键加入系统日历，开场前 15 分钟智能提醒
- 参与 —— 开场准点跳转主讲人指定的会议室（腾讯会议 / Google Meet 等）
- 沉淀 —— 场次结束后给主讲人打分、评论，查看文字 / 音频 / 视频回放
- 关注 —— 关注喜欢的主讲人，新场次第一时间知道

本 App 不包含图书内容，不替代任何电子书阅读器，主讲人对其分享内容的版权独立负责。

## 新功能（What's New，每次更新）

1.0.0
- 首次发布：场次发现 / 预约 / 评分 / 回放 / 关注

## 支持 URL

https://mightyrabbit.app/support

## 隐私政策 URL

https://mightyrabbit.app/privacy

## 营销 URL（可选）

https://mightyrabbit.app

## 分级

17+（开放 UGC，可能涉及不定期用户自发内容）

## 类别

主类：图书（Books）
次类：社交（Social Networking）

## 截图清单（必须上传）

### iPhone 6.7"（1290 x 2796，iPhone 15 Pro Max）

1. 发现页 —— 展示近 7 天读书预告时间线
2. 场次详情 —— 预约按钮 + 主讲人卡片 + 书籍信息
3. 主讲人主页 —— 历史场次 + 平均评分 + 关注按钮
4. 我的页 —— 已预约 / 已参加 / 已关注的汇总

### iPhone 6.1"（1179 x 2556，iPhone 15 Pro）

同上 4 张，按比例适配。

> 所有截图必须真机/模拟器实拍，禁止 3D 渲染 / 设计稿；文字标注使用 `fastlane frameit` 加边框。

## App Privacy 隐私合规问卷答案草稿

| 数据类型 | 收集？ | 用途 | 与身份关联？ | 用于追踪？ |
|---|---|---|---|---|
| 联系方式 - 电话号码 | 是 | App 功能（OTP 登录） | 是 | 否 |
| 联系方式 - 邮箱 | 是（OAuth 取得时） | App 功能 | 是 | 否 |
| 用户内容 - 照片 | 是 | App 功能（头像） | 是 | 否 |
| 用户内容 - 其他用户生成内容 | 是 | App 功能（评论、评分） | 是 | 否 |
| 标识符 - 用户 ID | 是 | App 功能 | 是 | 否 |
| 使用数据 - 产品互动 | 是 | 分析 | 是 | 否 |
| 诊断 - 崩溃数据 | 是 | App 功能 | 否 | 否 |

- 是否用于追踪广告：**否**
- 是否使用 IDFA：**否**
- 是否接入 ATT 框架：**否**（MVP 无需）

## 审核附言（App Review Notes）

- 登录方式：手机号 OTP（测试手机号 +8613812345678 / 验证码 123456），或 Apple Sign-In
- 外部会议：本 App 场次由主讲人自行在第三方会议平台（腾讯会议 / Google Meet）开设，链接由主讲人填写，我们不托管音视频
- 版权声明：主讲人对其分享内容的版权承担全部责任，平台提供举报入口（场次右上菜单 → 举报）
````

- [ ] **Step 2: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add docs/store/appstore-metadata.md
git commit -m "docs: add app store connect metadata template"
```

---

### Task 17: Play Console 元数据模板

**Files:**
- Create: `docs/store/playstore-metadata.md`

- [ ] **Step 1: 写模板**

创建 `docs/store/playstore-metadata.md`：

````markdown
# Google Play Console 元数据（zh-CN）

## 应用名称（30 字）

Mighty Rabbit：读书活动

## 简短描述（80 字）

发现读书直播，预约加日历，开场准点入会；给主讲人打分、看回放、追内容。

## 完整描述（4000 字）

Mighty Rabbit 是以"主讲人在特定时间讲某本书"为核心的线上读书活动平台。

【核心能力】
- 发现：每天的读书直播预告，按小说 / 社科 / 商业 / 技术 / 人文 / 诗歌 / 科普 / 其他 8 大分类
- 预约：一键加入日历，开场前 15 分钟推送提醒，准点跳转会议室
- 沉淀：场次后给主讲人打分，留 50 字内短评；主讲人可上传文字总结 / 音频 / 视频回放
- 关注：关注喜欢的主讲人，Ta 开新场第一时间推送

【适合谁】
- 想找共同话题读书搭子的读者
- 想把自己读过的书讲给更多人听的主讲人
- 喜欢听讲书但来不及看完原书的上班族

【关于版权】
本 App 不托管任何图书内容，不替代阅读器。主讲人对其分享内容的版权承担全部责任，如有侵权可在 App 内举报或邮件 copyright@mightyrabbit.app。

## 图形资产

- 应用图标 512x512（透明背景或色块）
- 特色图像 1024x500
- 手机截图 2~8 张（比例 16:9 / 9:16 均可，短边 ≥ 320px）
- 7 英寸平板截图（可选）
- 10 英寸平板截图（可选）

## 截图清单

1. 发现页时间线
2. 场次详情 + 预约按钮
3. 主讲人主页 + 历史评分
4. 个人中心 + 已预约汇总

## 应用类别

主类：图书与参考资料（Books & Reference）
次类：社交（Social）
内容分级：青少年（Teen）

## 数据安全表单（Play Data Safety）

### 数据收集声明

| 数据类别 | 数据类型 | 收集？ | 目的 | 是否加密传输 | 是否可删除 |
|---|---|---|---|---|---|
| 个人信息 | 姓名 | 否 | — | — | — |
| 个人信息 | 邮箱 | 是（OAuth） | 账号管理 | 是（HTTPS） | 是 |
| 个人信息 | 电话号码 | 是 | 账号管理 | 是 | 是 |
| 个人信息 | 用户 ID | 是 | 账号管理、分析 | 是 | 是 |
| 照片和视频 | 照片 | 是 | 头像（可选） | 是 | 是 |
| 照片和视频 | 视频 | 是 | 回放上传（主讲人） | 是 | 是 |
| 音频文件 | 录音 | 是 | 回放上传 | 是 | 是 |
| 应用活动 | 应用内操作 | 是 | 分析 | 是 | 是 |
| 应用活动 | 其他用户生成的内容 | 是 | App 功能（评论） | 是 | 是 |
| 应用信息和性能 | 崩溃日志 | 是 | 应用崩溃分析（Sentry） | 是 | 否 |
| 应用信息和性能 | 诊断 | 是 | 性能 | 是 | 否 |
| 设备或其他 ID | 设备 ID | 否 | — | — | — |

- 是否共享给第三方：Supabase（后端托管）、Sentry（崩溃上报）、Firebase（推送）
- 是否出于广告用途使用任何数据：**否**

## 定位广告 / Families / COPPA

- 不是 Families 目标受众（14+）
- 不涉及 COPPA
- 不涉及赌博、医疗、金融等限制类目

## 新版本说明

    1.0.0
    - 首次发布

## 联系方式

- 邮箱：hello@mightyrabbit.app
- 网址：https://mightyrabbit.app
- 隐私政策：https://mightyrabbit.app/privacy
````

- [ ] **Step 2: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add docs/store/playstore-metadata.md
git commit -m "docs: add play console metadata template"
```

---

### Task 18: Release checklist

**Files:**
- Create: `docs/release-checklist.md`

- [ ] **Step 1: 写清单**

创建 `docs/release-checklist.md`：

````markdown
# Mighty Rabbit 发版检查清单

每次发版前，按顺序逐项打勾。新手操作至少 2 人交叉 review。

## 1. 版本 & 产物

- [ ] `mighty_rabbit/pubspec.yaml` 的 `version:` +1（语义化：`MAJOR.MINOR.PATCH+BUILD`）
- [ ] 更新 `docs/store/appstore-metadata.md` 的 "What's New" 段
- [ ] 更新 `docs/store/playstore-metadata.md` 的 "新版本说明" 段
- [ ] 仓库根 `CHANGELOG.md` 追加本版条目（如无则新建）

## 2. 代码侧

- [ ] `flutter analyze` 无警告
- [ ] `flutter test` 全绿
- [ ] 所有 `flutter test integration_test/*.dart` 关键场景通过
- [ ] 上一个 build 在 TestFlight / Play Internal 试用满 3 天无 P0 bug
- [ ] `git status` 干净
- [ ] 本地 `flutter build ios --release --no-codesign` 成功
- [ ] 本地 `flutter build appbundle --release` 成功

## 3. 资源侧

- [ ] App 图标是正式设计稿（非占位 M）
- [ ] 启动页 logo 是正式品牌稿
- [ ] 截图 4 张（iPhone 6.7" + 6.1"）是最新 UI
- [ ] 隐私政策 / 用户协议正文已由法务 sign-off（至少 PM review）

## 4. 后端侧

- [ ] Supabase 生产项目的 `migrations` 已 apply 到最新
- [ ] RLS 策略在生产已验证（`select rowsecurity from pg_tables where schemaname='public'` 全 `t`）
- [ ] Auth Providers：Phone / Apple / Google 均 Enabled
- [ ] Redirect URLs 包含 `mightyrabbit://auth-callback` 与 `https://link.mightyrabbit.app/auth-callback`
- [ ] Edge Functions（推送）部署最新版 + 环境变量 OK
- [ ] `link.mightyrabbit.app` 的 `apple-app-site-association` / `assetlinks.json` 可访问且内容正确

## 5. 发布流水线

- [ ] GitHub Actions 上次 `CI` workflow 绿
- [ ] GitHub Secrets 完整（对照 README 表）
- [ ] 本地 `git tag v<新版本> && git push origin v<新版本>` 触发 `Release` workflow
- [ ] Actions 两个 job（ios-beta / android-beta）全绿

## 6. TestFlight / Play Internal 验收（3 天）

- [ ] iOS 真机装最新 TestFlight 构建，过黄金路径（发现 → 预约 → 加日历 → 入会 → 打分 → 看回放 → 关注 → 收推送）
- [ ] Android 真机装最新 Play Internal 构建，同上
- [ ] Apple / Google 登录均成功
- [ ] 深链 `https://link.mightyrabbit.app/session/<id>` 直接打开 App 到对应页
- [ ] 推送到达率抽样 ≥ 80%（内部 5 人各触发 5 次）
- [ ] Sentry 无 P0 崩溃
- [ ] Analytics `events` 表有对应打点流入

## 7. 正式提审

- [ ] App Store Connect 提交版本（`fastlane release` 或手动）
- [ ] Play Console 将 internal 构建 promote 到 production，初始 rollout 20%
- [ ] 提审附言（Review Notes）包含测试手机号 + 外部会议的说明（见 appstore-metadata.md）
- [ ] 应用完整性（App Integrity / Play Integrity）已配置

## 8. 上线后 72h 巡检

- [ ] Sentry：每 6 小时扫一次 crash-free-session rate，跌破 99% 立刻定位
- [ ] Analytics：每日导出 `select kind, count(*) from events where created_at > now()-interval '1 day' group by kind`，异常为 0 的 kind 要排查 UI
- [ ] Play Console 用户评论 / App Store Review：24h 内人工回复
- [ ] 举报队列：`select count(*) from reports where created_at > now()-interval '1 day'`；高风险 target_id 人工处置（见 docs/ops/moderation.md）
- [ ] 灰度到 100%：Play 初始 20% → 24h → 50% → 48h → 100%；Apple 无灰度，一次性全量

## 9. 回滚预案

- iOS：在 App Store Connect 把版本状态改为 "Remove from Sale"；同时提交 hotfix 版本
- Android：在 Play Console 停止 rollout + 提交 hotfix 到 internal track
- 数据库 migration 不回滚：所有 migration 必须 forward-compatible（这是 Plan 1 立下的规矩，上线前再确认一次）
````

- [ ] **Step 2: Commit**

```bash
cd /Users/neil/Documents/projects/personal/demo-01
git add docs/release-checklist.md
git commit -m "docs: add release checklist"
```

---

## Verification（计划 8 总验收）

### 功能性

- [ ] `flutter analyze` 在 `mighty_rabbit/` 下无任何警告或错误
- [ ] `flutter test` 全绿，含 Task 6 / Task 7 / Task 8 新增测试
- [ ] 真机 iOS：Apple Sign-In 走通 → 回到 `/discover`
- [ ] 真机 Android：Google Sign-In 走通 → 回到 `/discover`
- [ ] `xcrun simctl openurl booted "mightyrabbit://session/<id>"` 冷启后停在场次页
- [ ] `adb shell am start -a VIEW -d "mightyrabbit://session/<id>"` 同上
- [ ] 新图标 + 启动页在 iOS / Android 真机均生效
- [ ] Discover / Search / HostProfile / MyProfile 的空态/错态均由 `EmptyView` / `ErrorView` 渲染
- [ ] 关闭动态字号后 UI 布局不崩（`MediaQuery.textScaler` 被 clamp 到 1.6）
- [ ] Sentry 生产 DSN 配置下，手动触发异常 → Sentry Dashboard 可见事件
- [ ] `public.events` 有数据流入，kind 至少出现过 `session_view` / `rsvp_add` / `rating_submit`
- [ ] 举报弹窗在场次详情 / 评论长按均可触发，提交后 `public.reports` 有行
- [ ] MyProfilePage 底部"隐私政策" / "用户协议" / "关于"三个入口均可进入
- [ ] `flutter build ios --release --no-codesign` 本地成功
- [ ] `flutter build appbundle --release` 本地成功
- [ ] push 一条 `v0.0.1-dry` tag 后 `Release` workflow 两个 job 全绿（至少一次 dry run）

### 结构性

- [ ] `Analytics.instance.track` 只在 controller / page 调用，不直接 `supabase.from('events')`
- [ ] 任何新增的空/错态文本都走 `EmptyView` / `ErrorView`，grep 不到新的临时 `Text('加载失败...')`
- [ ] `SentryFlutter.init` 只出现一次（`main.dart`）
- [ ] `sign_in_with_apple` / `google_sign_in` 只在 `auth_repository.dart` 被 import
- [ ] `flutter_markdown` 只在 `legal_page.dart` 被 import
- [ ] `package_info_plus` 只在 `about_page.dart` 被 import
- [ ] 所有运维 Step（Supabase Console / Apple Developer / Firebase / Play Console）均有独立 `.md` 文档：`docs/ops/apple-signin-setup.md` / `google-signin-setup.md` / `deep-links-setup.md` / `moderation.md`
- [ ] `docs/store/` 含 appstore + playstore 两份元数据
- [ ] `docs/release-checklist.md` 存在并被 README 链接

### 数据侧

- [ ] `public.events` 表存在，RLS 开启，只有 insert_self policy
- [ ] `public.reports` 表存在，RLS 开启，只有 insert_self policy
- [ ] 两张表的 `select rowsecurity` 均为 `t`

### 手测清单

1. 冷启动（iOS + Android）→ 启动页闪现 → 停在 `/discover`（有新图标）
2. 登出 → 进入 `/me` → 点"登录 / 注册"→ 看到"获取验证码"+ "Sign in with Apple" + "使用 Google 登录"三个入口
3. 用 Apple 登录（iOS 真机）→ 回到 `/discover` → 再进 `/me` 看到用户信息
4. 切到发现页下拉刷新；断网再刷新 → 看到 `ErrorView` 的图标 + "重试" 按钮；恢复网络点重试 → 恢复
5. 切到搜索页，不输入 → 看到 `EmptyView` 引导文案；输"不存在的关键词" → 看到"没找到相关场次"
6. 进入任一场次详情 → 右上菜单 → "举报场次" → 选理由 → 提交 → Snackbar "已收到举报"；SQL 查 `select * from reports order by created_at desc limit 1` 看到记录
7. 长按任一评论 → 弹底部菜单 → "举报此评论" → 提交 → 同上
8. 点 `/me/隐私政策` → Markdown 正文渲染正常，链接可点
9. 点 `/me/关于 Mighty Rabbit` → 版本号显示正确（来自 `pubspec.yaml`）
10. 系统字号拉到最大 → 所有页面无裁切 / 不可见区域
11. 设置端点切到生产 + Sentry DSN 正确 → 制造一次崩溃 → Sentry Dashboard 30s 内可见

---

## 本计划明确不做

- ❌ 付费 / 订阅 / 打赏（需单独计划处理税务、退款、IAP 合规）
- ❌ 原生直播（MVP 后产品侧议题）
- ❌ 私信 / 群聊 UI（表已预留，MVP 不上 UI）
- ❌ 国际化 / 多语言（中文先行，后续 Plan 9 再做）
- ❌ 多环境（prod / staging）分离 + flavors（当前单环境 OK）
- ❌ A/B 测试平台 / 远程配置
- ❌ 中国大陆 Android 渠道包（华为 / 小米 / OPPO / vivo / 应用宝）
- ❌ App 内审核台（MVP 阶段管理员走 SQL，见 `docs/ops/moderation.md`）
- ❌ Web 端 / 小程序入口
- ❌ 自动化 UI 截图流水线（`fastlane snapshot`；首次发版人工截图）
