# 同席 (TongXi)

读书活动发现 + 预告 + 沉淀 移动端 App（iOS + Android）。
用户既能围观主讲人发布的线上读书会，也能自己做主讲；场次结束后可回放、可评分、可讨论。

## 功能现状

| 模块 | 状态 | 说明 |
|---|---|---|
| 账号 | ✅ | 手机号 OTP 登录（本地用 dev SMS hook），资料编辑、头像上传 |
| 场次核心 | ✅ | 发布 / 编辑 / 取消、重复周期、封面、分类、Postgres 全文搜索 |
| 发现 + 搜索 | ✅ | 今天 / 明天 / 本月 分组；分类浏览；输入搜索；书籍来源：豆瓣 |
| 主讲人主页 | ✅ | 头像、昵称、bio、粉丝/关注/场次/评分四项统计，粉丝列表（仅本人可见）、关注列表 |
| 关注系统 | ✅ | 一键关注 / 取关；发现页"关注的主讲人即将开场"section |
| 预约 + 日历 + 入场 | ✅ | 预约弹"加入系统日历"；入场前 15min 按钮激活；点击写 attendances 并拉起外部会议链接 |
| 评分 + 评论 | ✅ | 结束场次可给 1–5 星 + 50 字短评；讨论区支持单层回复 + 长按删除 |
| 回放上传 | ✅ | 视频（chewie）/ 音频（just_audio）/ 文字总结（Markdown）三选一，500MB 上限 |
| 消息 Tab | ✅ | 别人在我场次里的留言 / 回复我的留言；有新消息时底栏角标 |
| 推送 | ⏳ | Edge Function + FCM 代码待写（Firebase 未配） |
| Apple / Google 登录 | ⏳ | 待接入 |
| 上架 | ⏳ | Fastlane / CI / 商店元数据待写 |

完整路线图见 [`docs/superpowers/plans/2026-05-11-mighty-rabbit-finishing.md`](docs/superpowers/plans/2026-05-11-mighty-rabbit-finishing.md)。

## 技术栈

- **客户端**：Flutter 3.22+ · Dart 3.4+ · Riverpod · go_router · supabase_flutter
- **后端**：Supabase（PostgreSQL 15 + Auth + Storage + Edge Functions + RLS）
- **CI**：GitHub Actions（Flutter 测试 + 本地 Supabase migration）

## 目录结构

```
.
├── tongxi/              Flutter 工程（package: tong_xi）
│   ├── lib/features/    按 feature 切分（auth / session / follow / rsvp / rating / comment / replay / messages / host / profile）
│   │   └── <feat>/      data (repo + model) | application (provider + controller) | presentation (page + widget)
│   ├── integration_test/ 7 个端到端测试（auth / session 发布 / 关注流 / RSVP / 评分评论 / 回放 / 冷启动）
│   └── test/            单元 + widget 测试
├── supabase/
│   ├── migrations/      10 份 SQL（表、索引、RLS、RPC、Storage bucket、dev SMS hook）
│   └── functions/       Supabase Edge Functions（Plan 5 剩余）
└── docs/
    ├── superpowers/plans/ 8 份实现计划 + 1 份收尾计划
    ├── prd/              产品需求文档
    └── ui/               设计稿
```

## 本地开发

### 前置工具

```bash
flutter --version       # 3.22+
supabase --version      # latest
docker --version        # Docker Desktop 已启动
```

macOS iOS 开发还需要：`xcode-select -p` 指向 Xcode 26+；CocoaPods 可用。

### 启动 Supabase

```bash
supabase start
supabase status  # 记下 API URL 与 anon key
```

本地 anon key 在 dev 环境已过期保护设置到 2033 年，放心用：

```
http://127.0.0.1:54321
eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZS1kZW1vIiwicm9sZSI6ImFub24iLCJleHAiOjE5ODM4MTI5OTZ9.CRXP1A7WOeoJeXxjNni43kdQwgnWNReilDMblYTn_I0
```

### 跑 App

```bash
cd tongxi
flutter pub get
flutter run \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=SUPABASE_ANON_KEY=<anon key>
```

### OTP 登录（本地）

本地 Supabase 带 dev SMS hook，任意 `+86` 手机号都能"收"验证码——直接在 Studio http://127.0.0.1:54323 查 `dev_otp_log` 表拿 6 位码，或者跑 `psql` 查：

```bash
psql postgresql://postgres:postgres@127.0.0.1:54322/postgres \
  -c "select phone, code from dev_otp_log order by created_at desc limit 5"
```

### 跑测试

```bash
cd tongxi

# 单元 + widget（需要 dart-define 让 env_test.dart 过）
flutter test \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=SUPABASE_ANON_KEY=<anon key>

# Integration test（需要模拟器运行）
flutter test integration_test/ -d <simulator-id> \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=SUPABASE_ANON_KEY=<anon key>
```

## 管理员 SQL

本地调试常用片段：

```sql
-- 看有多少 session / rsvp / attendance / comment / rating
select count(*) from sessions;
select count(*) from rsvps;
select count(*) from attendances;
select count(*) from comments;
select count(*) from ratings;

-- 强制结束某场次（触发评分入口）
update sessions set status = 'ended' where id = '<uuid>';

-- 查某主讲人的加权平均评分
select public.get_host_rating('<host-uuid>'::uuid);
```

## 已知限制 / 下一步

- 推送链路（Plan 5 Task 8-13、15）未完成：需要 Apple Developer 账号 + Firebase 项目
- Apple / Google 登录按钮未实装
- 发布流水线（Fastlane + CI 发布）待写
- 详情见 `docs/superpowers/plans/2026-05-11-mighty-rabbit-finishing.md`

## Agent 上下文

本项目由 Claude Code 使用 `superpowers:subagent-driven-development` 技能分 8 份实现计划执行，现有代码结构严格按 plan 约定。新会话接手时，先读：

1. `~/.claude/projects/-Users-neil-Documents-projects-personal-demo-01/memory/project_tongxi_resume.md` — 当前进度 + 下一步
2. `docs/superpowers/plans/2026-05-11-mighty-rabbit-finishing.md` — 收尾任务清单
