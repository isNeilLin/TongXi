-- ============================================================
-- Plan 5: device_tokens 表 + rsvps.reminded_at
-- 注：推送链路（pg_net/pg_cron + Edge Functions）推迟到 Firebase 配好后再加
--      下一个 migration，届时新增 trigger + cron 即可。
-- ============================================================

-- device_tokens：FCM 设备 token 注册表（预留，等 NotificationService 上线后使用）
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

-- rsvps 新增 reminded_at 列（null 表示未通知；当前无 cron 写此列）
alter table public.rsvps
  add column reminded_at timestamptz;

create index rsvps_reminded_at_idx
  on public.rsvps (reminded_at)
  where reminded_at is null;
