-- ============================================================
-- 主讲人聚合评分：近 10 场的加权平均
-- 权重 = 11 - rn，最近一场权重 10，第 10 场权重 1
-- 无评分返回 null
-- ============================================================
create or replace function public.get_host_rating(p_host uuid)
returns numeric
language sql
stable
as $$
  with recent as (
    select r.score, row_number() over (order by s.start_at desc) as rn
    from public.ratings r
    join public.sessions s on s.id = r.session_id
    where s.host_id = p_host and s.status = 'ended'
  )
  select round(
    (avg(score * (11 - rn))::numeric) / nullif(avg((11 - rn))::numeric, 0),
    2
  )
  from recent
  where rn <= 10;
$$;

comment on function public.get_host_rating(uuid)
  is 'Weighted average rating over the 10 most recent ended sessions of a host. Returns null if no ratings.';

grant execute on function public.get_host_rating(uuid) to anon, authenticated;
