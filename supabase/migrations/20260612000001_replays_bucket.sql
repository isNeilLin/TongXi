-- ============================================================
-- replays Storage bucket
-- 公开读；写/更新/删由场次 host 执行。
-- 文件路径约定：{session_id}/replay.{ext}
-- ============================================================
insert into storage.buckets (id, name, public, file_size_limit)
values ('replays', 'replays', true, 524288000)
on conflict (id) do nothing;

create policy "replays_read_all"
  on storage.objects for select
  using (bucket_id = 'replays');

create policy "replays_insert_session_host"
  on storage.objects for insert
  with check (
    bucket_id = 'replays'
    and exists (
      select 1 from public.sessions s
      where s.id::text = (storage.foldername(name))[1]
        and s.host_id = auth.uid()
    )
  );

create policy "replays_update_session_host"
  on storage.objects for update
  using (
    bucket_id = 'replays'
    and exists (
      select 1 from public.sessions s
      where s.id::text = (storage.foldername(name))[1]
        and s.host_id = auth.uid()
    )
  );

create policy "replays_delete_session_host"
  on storage.objects for delete
  using (
    bucket_id = 'replays'
    and exists (
      select 1 from public.sessions s
      where s.id::text = (storage.foldername(name))[1]
        and s.host_id = auth.uid()
    )
  );
