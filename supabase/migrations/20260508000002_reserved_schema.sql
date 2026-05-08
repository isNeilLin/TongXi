-- ============================================================
-- Reserved schema — 架构预留，MVP 不写业务逻辑
-- ============================================================

create type public.conversation_type as enum ('direct', 'group', 'session_group');

create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  type public.conversation_type not null,
  session_id uuid references public.sessions(id) on delete cascade,
  title text,
  created_at timestamptz not null default now()
);

create table public.conversation_members (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  role text not null default 'member',
  joined_at timestamptz not null default now(),
  unique (conversation_id, user_id)
);

create index conversation_members_user_id_idx on public.conversation_members (user_id);

create type public.message_kind as enum ('text', 'image', 'system');

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.users(id) on delete cascade,
  kind public.message_kind not null default 'text',
  content text not null,
  created_at timestamptz not null default now()
);

create index messages_conversation_id_idx on public.messages (conversation_id, created_at desc);

-- 注：MVP 不写任何 RLS policy，不暴露 API，不建客户端接入；
-- 仅保证未来实现私信/群聊时无需重建表结构。
