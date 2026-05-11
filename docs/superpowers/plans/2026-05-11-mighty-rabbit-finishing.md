# 同席 (TongXi) — 收尾计划（Plan 5 剩余 + Plan 8 剩余）

> 汇总剩下的工作。原始细节看各自计划：
>
> - `docs/superpowers/plans/2026-05-08-mighty-rabbit-rsvp-calendar-notify.md`（Plan 5）
> - `docs/superpowers/plans/2026-05-08-mighty-rabbit-polish-release.md`（Plan 8）

## 当前进度

已完成：Plan 1–7 全量 + Plan 5 的 1–7/14（RSVP + 日历 + 入场）+ Plan 8 的 Task 4（App 图标）+ Task 6（ErrorView/EmptyView）。

## 推进顺序建议（23 任务）

### 阶段 A：纯代码完善（无外部依赖，最容易推）

1. **Plan 8 Task 5 — 启动页**
   `flutter_native_splash` 生成 iOS + Android splash。`assets/splash/logo.png` 可先复用 `assets/icon/icon.png`。

2. **Plan 8 Task 7 — Accessibility pass**
   给 IconButton / InkWell / Image 补 Semantics label；点击区 ≥ 48x48。

3. **Plan 8 Task 8 — Analytics（events 表 + 埋点）**
   `events` migration（session_id/user_id/event_type/props jsonb/created_at + RLS 仅 insert_self）+ `lib/core/analytics.dart` 单例 + 在入场 / 预约 / 评分 / 评论写入等关键节点 `Analytics.instance.track(...)`。

4. **Plan 8 Task 10 — Content moderation**
   `reports` migration（target_type enum session/comment/user、target_id、reason、reporter_id + RLS）；`ReportRepository`；`ReportDialog` 通过长按触发；`docs/ops/moderation.md` 说明管理员 SQL 流程。

5. **Plan 8 Task 11 — Privacy Policy + Terms**
   `assets/docs/privacy.md` 与 `terms.md` 写模板文案；`LegalPage` 用 `flutter_markdown` 渲染；pubspec 声明 assets。

6. **Plan 8 Task 12 — 关于页**
   `package_info_plus` 显示版本 + 构建号；`flutter_oss_licenses` 生成依赖清单入口；链入隐私/条款/联系邮箱。

### 阶段 B：外部配置 stub（先落代码骨架，密钥/证书后补）

7. **Plan 8 Task 1 — Apple Sign-In (stub)**
   `sign_in_with_apple` dep；`AuthRepository.signInWithApple` 占位（throw UnimplementedError 或调 `supabase.auth.signInWithIdToken` 但 nonce 验证待真机测试）；`Runner.entitlements` 加 `com.apple.developer.applesignin` 但 Services ID 留空；`LoginPage` 加按钮（仅 iOS 显示）。

8. **Plan 8 Task 2 — Google Sign-In (stub)**
   `google_sign_in` dep；`AuthRepository.signInWithGoogle` 占位；`Info.plist` 加 `GIDClientID` / URL scheme 占位；`LoginPage` 加按钮（两端都显示）。

9. **Plan 8 Task 3 — Deep links**
   iOS `Runner.entitlements` 的 Associated Domains + `apple-app-site-association` 模板；Android `AndroidManifest.xml` 加 `intent-filter` + `assetlinks.json` 模板；域名用 `tongxi.app` 占位。

10. **Plan 8 Task 9 — Sentry crash reporting (stub)**
    `sentry_flutter` dep；`main.dart` 外层 `SentryFlutter.init`；DSN 从 `--dart-define=SENTRY_DSN` 读，空则跳过 init（开发期不干扰）。

### 阶段 C：推送链路（Plan 5 剩余）

Firebase 未配好前这部分代码不能真跑，但可以先把 Dart 一侧骨架、Edge Function 代码与 migration 写好；真实连通等用户配 Firebase。

11. **Plan 5 Task 8 — Firebase 手动配置文档**
    `docs/push-setup.md`：Firebase Console → add iOS/Android → `GoogleService-Info.plist` / `google-services.json` → APNs key 上传 → `flutterfire configure` 生成 `firebase_options.dart`。

12. **Plan 5 Task 9 — NotificationService 单例**
    `lib/core/notifications.dart`：`firebase_messaging` dep；`FirebaseMessaging.onMessage` + `onMessageOpenedApp` 路由到 `/session/:id`；前后台 token 写入 `device_tokens`（Plan 5 Task 2 已建表）；未登录/无 DSN 时安静跳过。

13. **Plan 5 Task 10 — 登录/登出 hook**
    登录成功后 `NotificationService.instance.register(userId)`，登出时 `unregister(userId)`（清 device_tokens 当前设备行）。

14. **Plan 5 Task 11 — Edge Function `notify_followers_on_new_session`**
    `supabase/functions/notify_followers_on_new_session/index.ts` + `deno.json`；读 `FCM_SERVICE_ACCOUNT_JSON` base64 → Google OAuth → FCM HTTP v1 向该 host 的全部 followers 的 device_tokens 群发。

15. **Plan 5 Task 12 — Edge Function `remind_rsvp_15min`**
    `supabase/functions/remind_rsvp_15min/index.ts` + `deno.json`；扫 `rsvps` 中 `start_at between now()+14min and +16min` 且 `reminded_at is null` 的行；发 FCM；成功后打 `reminded_at = now()`。

16. **Plan 5 Task 13 — 部署 Edge Functions + 配置 GUC**
    `supabase functions deploy notify_followers_on_new_session` / `remind_rsvp_15min`；`alter database postgres set app.edge_base_url = '<url>'`；`alter database set app.service_role_key = '<key>'`；`pg_cron` 每分钟调 `remind_rsvp_15min`；sessions AFTER INSERT trigger 已在 Plan 5 Task 2 备好。

17. **Plan 5 Task 15 — 推送链路手工验收**
    - A 登录 → B 发新场次 → A 收到"XX 发布了新场次：YY"通知
    - A 预约某场次 → 开场前 ~15min → A 收到"XX 即将开始"通知
    - 点通知 → 跳 `/session/:id`

### 阶段 D：发布流水线（Plan 8 剩余）

18. **Plan 8 Task 13 — iOS Fastlane (stub)**
    `tongxi/ios/fastlane/{Fastfile,Appfile,Matchfile}`；lane `beta` → TestFlight；`release` → App Store；`match` 管证书；密钥通过环境变量读。

19. **Plan 8 Task 14 — Android Fastlane (stub)**
    `tongxi/android/fastlane/{Fastfile,Appfile}`；lane `beta` → Play Internal；`release` → Play Production；`service_account.json` 路径从 env。

20. **Plan 8 Task 15 — GitHub Actions release workflow**
    `.github/workflows/release.yml`：`push tag v*` 触发；iOS job 跑 macos-latest + match + fastlane beta；Android job 跑 ubuntu-latest + fastlane beta；密钥用 repo secrets。

21. **Plan 8 Task 16 — App Store Connect 元数据模板**
    `docs/store/appstore-metadata.md`：副标题 / 描述 / 关键词 / 隐私营养标签 / 截屏清单（6.5"/6.7"/12.9"）。

22. **Plan 8 Task 17 — Play Console 元数据模板**
    `docs/store/playstore-metadata.md`：short(80) + full(4000) description / 联系方式 / 数据安全表 / 分级问卷。

23. **Plan 8 Task 18 — Release checklist**
    `docs/release-checklist.md`：上线前 30 条核对（CI 绿、隐私政策线上、APNs key 未过期、crash-free > 99%、分级已填、截屏已上、版本号 bump 等）。

---

## 执行策略

- 阶段 A 是纯代码，没有阻塞，可连续下子代理批量推
- 阶段 B 落代码骨架，即便密钥没配也不影响编译；登录 UI 上 OAuth 按钮点不动但不会崩
- 阶段 C 要等用户配好 Firebase（APNs key 必须有 Apple Developer 账号）才能端到端验证，可先把 Dart + Edge Function 代码写好
- 阶段 D 必须有 Apple Dev + Google Play 账号、App Store Connect API Key、Match 仓库才能跑通，代码作为模板落盘即可

## 停止条件

用户中途可要求跳过某阶段（比如"不做阶段 C"或"只做到 Task 10"）。每完成一个任务就 commit，方便随时回到某个状态。
