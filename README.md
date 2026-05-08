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
