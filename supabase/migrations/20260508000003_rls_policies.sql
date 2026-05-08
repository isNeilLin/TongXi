-- ============================================================
-- RLS Policies — MVP 基础策略
-- 原则：读宽松（场次/主讲人/评分/评论/回放公开）；写收紧（本人操作）
-- ============================================================

alter table public.users enable row level security;
alter table public.sessions enable row level security;
alter table public.rsvps enable row level security;
alter table public.attendances enable row level security;
alter table public.ratings enable row level security;
alter table public.comments enable row level security;
alter table public.follows enable row level security;
alter table public.replays enable row level security;

alter table public.conversations enable row level security;
alter table public.conversation_members enable row level security;
alter table public.messages enable row level security;

-- users
create policy "users_read_all" on public.users for select using (true);
create policy "users_insert_self" on public.users for insert with check (auth.uid() = id);
create policy "users_update_self" on public.users for update using (auth.uid() = id);

-- sessions
create policy "sessions_read_all" on public.sessions for select using (true);
create policy "sessions_insert_self" on public.sessions for insert
  with check (auth.uid() = host_id);
create policy "sessions_update_host" on public.sessions for update
  using (auth.uid() = host_id);
create policy "sessions_delete_host" on public.sessions for delete
  using (auth.uid() = host_id);

-- rsvps / attendances
create policy "rsvps_read_all" on public.rsvps for select using (true);
create policy "rsvps_insert_self" on public.rsvps for insert
  with check (auth.uid() = user_id);
create policy "rsvps_delete_self" on public.rsvps for delete
  using (auth.uid() = user_id);

create policy "attendances_read_all" on public.attendances for select using (true);
create policy "attendances_insert_self" on public.attendances for insert
  with check (auth.uid() = user_id);

-- ratings
create policy "ratings_read_all" on public.ratings for select using (true);
create policy "ratings_insert_self" on public.ratings for insert
  with check (auth.uid() = user_id);
create policy "ratings_update_self" on public.ratings for update
  using (auth.uid() = user_id);

-- comments
create policy "comments_read_all" on public.comments for select using (true);
create policy "comments_insert_self" on public.comments for insert
  with check (auth.uid() = user_id);
create policy "comments_delete_self" on public.comments for delete
  using (auth.uid() = user_id);

-- follows
create policy "follows_read_all" on public.follows for select using (true);
create policy "follows_insert_self" on public.follows for insert
  with check (auth.uid() = follower_id);
create policy "follows_delete_self" on public.follows for delete
  using (auth.uid() = follower_id);

-- replays
create policy "replays_read_all" on public.replays for select using (true);
create policy "replays_insert_host" on public.replays for insert
  with check (
    exists (
      select 1 from public.sessions s
      where s.id = session_id and s.host_id = auth.uid()
    )
  );
create policy "replays_update_host" on public.replays for update
  using (
    exists (
      select 1 from public.sessions s
      where s.id = session_id and s.host_id = auth.uid()
    )
  );
