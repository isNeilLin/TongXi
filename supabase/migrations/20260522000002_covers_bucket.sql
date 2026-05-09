-- ============================================================
-- covers bucket — 书封面图；路径约定 {host_id}/{session_id}.jpg
-- 公开读；只有 host 能写自己 folder
-- ============================================================
insert into storage.buckets (id, name, public)
values ('covers', 'covers', true)
on conflict (id) do nothing;

create policy "covers_read_all"
  on storage.objects for select
  using (bucket_id = 'covers');

create policy "covers_insert_self"
  on storage.objects for insert
  with check (
    bucket_id = 'covers'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

create policy "covers_update_self"
  on storage.objects for update
  using (
    bucket_id = 'covers'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

create policy "covers_delete_self"
  on storage.objects for delete
  using (
    bucket_id = 'covers'
    and auth.uid()::text = (storage.foldername(name))[1]
  );
