-- ============================================================
-- 场次重复规则：单次 / 每天 / 每周
-- MVP 简化：只存一次行，不展开占位。UI 按规则展示下一场时间。
-- ============================================================

alter table public.sessions
  add column if not exists recurrence text not null default 'none';

alter table public.sessions
  drop constraint if exists sessions_recurrence_check;

alter table public.sessions
  add constraint sessions_recurrence_check
  check (recurrence in ('none', 'daily', 'weekly'));
