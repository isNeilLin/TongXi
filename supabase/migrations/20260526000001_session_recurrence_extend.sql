-- ============================================================
-- 扩展场次重复规则：增加工作日 / 双周 / 每月；新增截止日期
-- ============================================================

alter table public.sessions
  drop constraint if exists sessions_recurrence_check;

alter table public.sessions
  add constraint sessions_recurrence_check
  check (recurrence in ('none', 'daily', 'weekdays', 'weekly', 'biweekly', 'monthly'));

alter table public.sessions
  add column if not exists recurrence_end date;

-- Defensive: if someone sets an end date but recurrence is 'none', ignore.
alter table public.sessions
  drop constraint if exists sessions_recurrence_end_check;

alter table public.sessions
  add constraint sessions_recurrence_end_check
  check (
    recurrence_end is null
    or recurrence <> 'none'
  );
