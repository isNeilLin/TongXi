-- ============================================================
-- Local-development SMS auth hook
-- ------------------------------------------------------------
-- Supabase's [auth.sms.test_otp] only matches exact phone strings,
-- so real dev-account separation per phone number requires either
-- hard-coding hundreds of numbers or intercepting the send itself.
--
-- This migration intercepts Supabase's `send_sms` auth hook and
-- writes each generated OTP into a local table (`dev_otp_log`) so
-- the Flutter app can auto-fill the OTP on the verification screen.
-- Every phone gets its own Supabase auth user. OTP is random per
-- request, but the dev never has to type it.
--
-- IMPORTANT: Do NOT apply this migration to production. It is
-- deliberately scoped to local dev convenience.
-- ============================================================

create table if not exists public.dev_otp_log (
  id         bigserial primary key,
  phone      text        not null,
  code       text        not null,
  created_at timestamptz not null default now()
);

create index if not exists dev_otp_log_phone_created_at_idx
  on public.dev_otp_log (phone, created_at desc);

alter table public.dev_otp_log enable row level security;

-- Permissive on purpose: local dev only.
drop policy if exists "dev_otp_log_select_all" on public.dev_otp_log;
create policy "dev_otp_log_select_all"
  on public.dev_otp_log for select
  using (true);

-- ============================================================
-- Hook function
-- Receives payload:
--   { "user": { "phone": "+86..." }, "sms": { "otp": "123456", "sms_type": "..." } }
-- Must return jsonb (empty `{}` = success).
-- ============================================================
create or replace function public.handle_send_sms(event jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.dev_otp_log(phone, code)
  values (
    coalesce(event->'user'->>'phone', ''),
    coalesce(event->'sms'->>'otp', '')
  );
  return '{}'::jsonb;
end;
$$;

-- The `supabase_auth_admin` role is the one GoTrue uses to invoke hooks.
grant usage on schema public to supabase_auth_admin;
grant execute on function public.handle_send_sms(jsonb) to supabase_auth_admin;
grant insert on table public.dev_otp_log to supabase_auth_admin;
grant usage, select on sequence public.dev_otp_log_id_seq to supabase_auth_admin;
