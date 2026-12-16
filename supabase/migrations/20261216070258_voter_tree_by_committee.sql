-- The voters by party committee, one level at a time: a committee and the
-- committees right under it, with numbers only (no names). For the State,
-- district, area and local secretaries: which committee works, which is quiet,
-- where we are strong, and what is still to be linked or checked.

create function public.voter_tree(p_unit_id text default null)
returns jsonb
language plpgsql stable security definer set search_path to ''
as $$
declare
  office boolean := private.is_state_office();
  mine text[] := private.my_secretary_unit_ids();
  root text := p_unit_id;
  week timestamptz := now() - interval '7 days';
  out jsonb;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if root is null then
    select u.id into root from public.units u
    where case when office then u.parent_id is null else u.id = any (mine) end
    order by cardinality(u.ancestors), u.id limit 1;
    if root is null then return null; end if;
  elsif not office and not exists (select 1 from public.units u where u.id = root and u.ancestors && mine) then
    raise exception 'This committee is not in your area.' using errcode = '42501';
  end if;

  with nodes as materialized (
    select u.id, u.name, u.level::text as level, u.place, u.ancestors
    from public.units u where u.id = root or u.parent_id = root
  ), under as materialized (
    -- Every branch below, with each shown committee it belongs to.
    select b.id as branch, n.id as node
    from public.units b join nodes n on n.id = any (b.ancestors)
    where b.level = 'branch' and b.ancestors @> array[root]
  ), per_branch as materialized (
    select v.branch_id as branch, count(*) as voters, count(distinct v.household_id) as families, count(f.voter_id) as updated,
           count(*) filter (where f.leaning in ('supporter', 'leaning_us')) as with_us,
           count(*) filter (where f.leaning = 'undecided') as undecided,
           count(*) filter (where f.leaning in ('leaning_away', 'opposed')) as against,
           count(*) filter (where v.age <= 21) as first_time, count(*) filter (where v.age >= 60) as seniors,
           count(*) filter (where f.status in ('abroad', 'away')) as away,
           count(*) filter (where f.status in ('shifted', 'married', 'died', 'duplicate')) as gone,
           count(*) filter (where 'transport' = any (f.needs)) as transport,
           count(*) filter (where 'home_vote' = any (f.needs)) as home_vote,
           count(*) filter (where 'follow_up' = any (f.needs)) as follow_up,
           count(*) filter (where f.updated_at >= week) as week, max(f.updated_at) as last_update
    from public.voters v left join public.voter_field_notes f on f.voter_id = v.id
    where v.branch_id in (select branch from under)
    group by v.branch_id
  ), totals as (
    select u.node, count(*) as branches, count(p.branch) as started, count(*) filter (where p.week > 0) as active,
           sum(p.voters) as voters, sum(p.families) as families, sum(p.updated) as updated, sum(p.with_us) as with_us,
           sum(p.undecided) as undecided, sum(p.against) as against, sum(p.first_time) as first_time,
           sum(p.seniors) as seniors, sum(p.away) as away, sum(p.gone) as gone, sum(p.transport) as transport,
           sum(p.home_vote) as home_vote, sum(p.follow_up) as follow_up, sum(p.week) as week, max(p.last_update) as last_update
    from under u left join per_branch p on p.branch = u.branch
    group by u.node
  ), part_nodes as materialized (
    -- Whose booth it is while houses have no branch yet: the committee whose
    -- branches are on the booth, the one whose secretary uploaded the roll,
    -- the district it lies in, and the State.
    select r.ac_part_id as part, n.id as node
    from public.house_branch_rules r join public.units b on b.id = r.branch_id join nodes n on n.id = any (b.ancestors)
    union
    select p.id, n.id
    from public.roll_import_jobs j
    join public.assembly_constituencies a on a.ac_number = j.ac_number
    join public.ac_polling_parts p on p.ac_id = a.id and p.part_number = j.part_number
    join public.members m on m.user_id = j.created_by
    join public.seats s on s.member_id = m.id and s.role = 'secretary'
    join public.units su on su.id = s.unit_id and su.level not in ('state', 'branch')
    join nodes n on n.id = any (su.ancestors)
    where j.status = 'done' and not exists (select 1 from public.house_branch_rules r where r.ac_part_id = p.id)
    union
    select p.id, n.id
    from nodes n
    join public.districts d on lower(d.name) = lower(coalesce(nullif(n.place, ''), n.name))
    join public.assembly_constituencies a on a.district_id = d.id
    join public.ac_polling_parts p on p.ac_id = a.id
    where n.level = 'district'
    union
    select p.id, n.id from nodes n cross join public.ac_polling_parts p where n.level = 'state'
  ), unlinked as (
    select pn.node, sum(c.n) as n
    from part_nodes pn
    join (select v.ac_part_id as part, count(*) as n from public.voters v
          where v.branch_id is null and v.ac_part_id in (select part from part_nodes) group by 1) c using (part)
    group by pn.node
  ), dups as (
    select x.node, count(distinct (x.k, x.why)) as n
    from (
      select d.k, d.why, coalesce(u.node, pn.node) as node
      from private.open_duplicates() d
      join public.voters v on v.id = any (d.voter_ids)
      left join under u on u.branch = v.branch_id
      left join part_nodes pn on v.branch_id is null and pn.part = v.ac_part_id
    ) x where x.node is not null group by x.node
  ), flags as (
    select x.node, count(distinct x.id) as n
    from (
      select f.id, coalesce(u.node, pn.node) as node
      from public.voter_flags f
      left join lateral (select v.branch_id from public.voters v where v.ac_part_id = f.ac_part_id and v.epic = f.epic limit 1) v on true
      left join under u on u.branch = coalesce(v.branch_id, f.branch_id)
      left join part_nodes pn on coalesce(v.branch_id, f.branch_id) is null and pn.part = f.ac_part_id
      where f.stage in ('suspected', 'checked', 'filed') and private.flag_visible(f.id)
    ) x where x.node is not null group by x.node
  ), cards as (
    select n.id, n.name, jsonb_build_object(
      'id', n.id, 'name', n.name, 'level', n.level,
      'branches', coalesce(t.branches, 0), 'started', coalesce(t.started, 0), 'active', coalesce(t.active, 0),
      'voters', coalesce(t.voters, 0), 'families', coalesce(t.families, 0), 'updated', coalesce(t.updated, 0),
      'with_us', coalesce(t.with_us, 0), 'undecided', coalesce(t.undecided, 0), 'against', coalesce(t.against, 0),
      'first_time', coalesce(t.first_time, 0), 'seniors', coalesce(t.seniors, 0),
      'away', coalesce(t.away, 0), 'gone', coalesce(t.gone, 0),
      'transport', coalesce(t.transport, 0), 'home_vote', coalesce(t.home_vote, 0), 'follow_up', coalesce(t.follow_up, 0),
      'week', coalesce(t.week, 0), 'last_update', t.last_update,
      'no_branch', coalesce(l.n, 0), 'dups', coalesce(d.n, 0), 'flags', coalesce(g.n, 0)) as j
    from nodes n
    left join totals t on t.node = n.id
    left join unlinked l on l.node = n.id
    left join dups d on d.node = n.id
    left join flags g on g.node = n.id
  )
  select jsonb_build_object(
    'unit', (select c.j from cards c where c.id = root),
    'children', coalesce((select jsonb_agg(c.j order by c.name) from cards c where c.id <> root), '[]'::jsonb))
  into out;
  return out;
end $$;

revoke all on function public.voter_tree(text) from public, anon;
grant execute on function public.voter_tree(text) to authenticated, service_role;
