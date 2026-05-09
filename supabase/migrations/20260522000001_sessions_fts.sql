-- ============================================================
-- sessions 全文搜索：tsvector + GIN 索引 + trigger 自动维护
-- ============================================================

alter table public.sessions
  add column if not exists search_tsv tsvector;

create or replace function public.sessions_search_refresh()
returns trigger language plpgsql as $$
begin
  new.search_tsv :=
    to_tsvector('simple', coalesce(new.book_title, '')) ||
    to_tsvector('simple', coalesce(new.topic, '')) ||
    to_tsvector('simple', coalesce(new.description, ''));
  return new;
end;
$$;

drop trigger if exists sessions_search_tsv_trg on public.sessions;
create trigger sessions_search_tsv_trg
  before insert or update of book_title, topic, description
  on public.sessions
  for each row execute function public.sessions_search_refresh();

-- 回填已有数据
update public.sessions
  set search_tsv =
    to_tsvector('simple', coalesce(book_title, '')) ||
    to_tsvector('simple', coalesce(topic, '')) ||
    to_tsvector('simple', coalesce(description, ''));

create index if not exists sessions_search_tsv_idx
  on public.sessions using gin (search_tsv);
