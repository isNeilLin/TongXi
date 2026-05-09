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
