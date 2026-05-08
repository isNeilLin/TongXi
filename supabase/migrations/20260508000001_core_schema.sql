-- ============================================================
-- Mighty Rabbit — Core Schema (MVP tables)
-- ============================================================

-- users: 扩展 auth.users 的业务资料
create table public.users (
  id uuid primary key references auth.users(id) on delete cascade,
  nickname text not null,
  avatar_url text,
  bio text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- sessions: 读书场次（核心对象）
create type public.session_status as enum ('scheduled', 'live', 'ended', 'cancelled');
create type public.session_type as enum ('external', 'native');

create table public.sessions (
  id uuid primary key default gen_random_uuid(),
  host_id uuid not null references public.users(id) on delete cascade,
  book_title text not null,
  book_cover_url text,
  topic text not null,
  description text,
  start_at timestamptz not null,
  duration_min int not null check (duration_min > 0 and duration_min <= 600),
  external_url text,
  category text not null,
  status public.session_status not null default 'scheduled',
  session_type public.session_type not null default 'external',
  price numeric(10, 2) not null default 0 check (price >= 0),
  currency text not null default 'CNY',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint sessions_external_url_required
    check (session_type <> 'external' or external_url is not null)
);

create index sessions_start_at_idx on public.sessions (start_at);
create index sessions_host_id_idx on public.sessions (host_id);
create index sessions_category_idx on public.sessions (category);
create index sessions_status_idx on public.sessions (status);

-- rsvps: 用户预约场次
create table public.rsvps (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.sessions(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (session_id, user_id)
);

create index rsvps_user_id_idx on public.rsvps (user_id);
create index rsvps_session_id_idx on public.rsvps (session_id);

-- attendances: 用户实际点击入场（代理指标）
create table public.attendances (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.sessions(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  joined_at timestamptz not null default now(),
  unique (session_id, user_id)
);

create index attendances_session_id_idx on public.attendances (session_id);

-- ratings: 场次打分
create table public.ratings (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.sessions(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  score int not null check (score between 1 and 5),
  comment text check (char_length(comment) <= 50),
  created_at timestamptz not null default now(),
  unique (session_id, user_id)
);

create index ratings_session_id_idx on public.ratings (session_id);

-- comments: 场次讨论
create table public.comments (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.sessions(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  parent_id uuid references public.comments(id) on delete cascade,
  content text not null check (char_length(content) between 1 and 1000),
  created_at timestamptz not null default now()
);

create index comments_session_id_idx on public.comments (session_id);
create index comments_parent_id_idx on public.comments (parent_id);

-- follows: 用户关注主讲人
create table public.follows (
  id uuid primary key default gen_random_uuid(),
  follower_id uuid not null references public.users(id) on delete cascade,
  host_id uuid not null references public.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (follower_id, host_id),
  check (follower_id <> host_id)
);

create index follows_host_id_idx on public.follows (host_id);
create index follows_follower_id_idx on public.follows (follower_id);

-- replays: 回放内容（视频/音频/文字三选一）
create type public.replay_type as enum ('video', 'audio', 'text');

create table public.replays (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.sessions(id) on delete cascade,
  type public.replay_type not null,
  url_or_content text not null,
  created_at timestamptz not null default now(),
  unique (session_id)
);

-- ============================================================
-- Trigger: auto-update updated_at
-- ============================================================
create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger users_set_updated_at
  before update on public.users
  for each row execute function public.set_updated_at();

create trigger sessions_set_updated_at
  before update on public.sessions
  for each row execute function public.set_updated_at();
