-- Owner, 23 December 2026: this evening's walk, with the houses shared out
-- among the people who may update them; nobody home is remembered; what is
-- holding back someone we can win. Who may see and change stays as it is.

alter table public.voter_field_notes add column if not exists hold text
  check (hold in ('local', 'upset', 'family', 'thinking', 'silent'));

-- Someone went to a house and noted nothing new, or nobody was home.
create table if not exists public.voter_house_visits (
  id bigint generated always as identity primary key,
  household_id uuid not null references public.households (id) on delete cascade,
  member_id uuid references public.members (id) on delete set null,
  home boolean not null,
  at timestamptz not null default now()
);
create index if not exists voter_house_visits_house on public.voter_house_visits (household_id, at desc);
alter table public.voter_house_visits enable row level security;
revoke all on public.voter_house_visits from anon, authenticated;

-- How many houses of a branch in a booth each person walks. No rows: equal parts.
create table if not exists public.voter_walk_shares (
  branch_id text not null references public.units (id) on delete cascade,
  ac_part_id uuid not null references public.ac_polling_parts (id) on delete cascade,
  member_id uuid not null references public.members (id) on delete cascade,
  houses int not null check (houses >= 0),
  set_by uuid references public.members (id) on delete set null,
  set_at timestamptz not null default now(),
  primary key (branch_id, ac_part_id, member_id)
);
alter table public.voter_walk_shares enable row level security;
revoke all on public.voter_walk_shares from anon, authenticated;

-- The branch secretary and the booth secretary, each with a voter admin.
-- Someone with two of these jobs is listed once.
create or replace function private.walk_team(p_branch text, p_part uuid)
 returns table (member_id uuid, member_name text, role text, ord int)
 language sql stable security definer set search_path to ''
as $function$
  select distinct on (x.id) x.id, m.full_name, x.role, x.ord
  from (
    select s.member_id as id, 'Branch secretary' as role, 1 as ord from public.seats s
      where s.unit_id = p_branch and s.role = 'secretary'
    union all
    select a.member_id, 'Branch voter admin', 2 from public.branch_voter_admins a
      where a.branch_id = p_branch and a.revoked_at is null and (a.ends_at is null or a.ends_at > now())
    union all
    select b.member_id, 'Booth secretary', 3 from public.booth_secretaries b
      where b.ac_part_id = p_part and b.revoked_at is null
    union all
    select a.member_id, 'Booth voter admin', 4 from public.booth_voter_admins a
      join public.booth_secretaries b on b.ac_part_id = a.ac_part_id and b.revoked_at is null and b.member_id = a.granted_by
      where a.ac_part_id = p_part and a.revoked_at is null
  ) x join public.members m on m.id = x.id and m.status = 'active'
  order by x.id, x.ord
$function$;

-- Every house of a branch or booth in roll order, with who lives there and what
-- was noted, and the teams. The same voters as voter_list shows by name.
create or replace function public.voter_walk(p_branch_id text default null, p_part_id uuid default null)
 returns jsonb language plpgsql security definer set search_path to '' set plan_cache_mode to 'force_custom_plan'
as $function$
declare
  parts uuid[] := private.voter_part_ids();
  full_parts uuid[] := private.voter_full_part_ids();
  my_branches text[] := private.voter_name_branch_ids();
  open_parts uuid[] := private.voter_name_open_part_ids();
  own text[] := private.my_own_branch_ids();
  r jsonb;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if p_branch_id is null and p_part_id is null then
    raise exception 'Choose a branch or a booth.' using errcode = '22023';
  end if;
  with vv as materialized (
    -- A voter in no family yet is a house of one, under their own id.
    select v.id, coalesce(v.household_id, v.id) as house, v.household_id, v.ac_part_id, v.branch_id, v.serial_no,
           v.name_ml, v.house_raw, f.voter_id as noted, f.side, f.status, f.needs, f.hold, f.updated_at, f.updated_by
    from public.voters v left join public.voter_field_notes f on f.voter_id = v.id
    where v.ac_part_id = any (parts)
      and (v.ac_part_id = any (full_parts) or v.branch_id = any (my_branches)
        or (v.branch_id is null and v.ac_part_id = any (open_parts)))
      and (p_part_id is null or v.ac_part_id = p_part_id)
      and (p_branch_id is null or v.branch_id = p_branch_id)
  ), h as (
    select vv.house, vv.household_id, vv.ac_part_id, min(vv.branch_id) as branch_id, min(vv.serial_no) as sn,
           (array_agg(vv.house_raw order by vv.serial_no))[1] as raw, max(vv.updated_at) as noted_at,
           (array_agg(vv.updated_by order by vv.updated_at desc nulls last))[1] as noted_by,
           jsonb_agg(jsonb_build_object('id', vv.id, 'name', vv.name_ml, 'side', vv.side, 'status', vv.status,
             'visited', vv.noted is not null, 'needs', coalesce(to_jsonb(vv.needs), '[]'::jsonb), 'hold', vv.hold)
             order by vv.serial_no) as people
    from vv group by 1, 2, 3
  ), went as (
    select h.house, g.at as met_at, g.member_id as met_by, greatest(h.noted_at, g.at) as last_at
    from h left join lateral (
      select x.at, x.member_id from public.voter_house_visits x
      where x.household_id = h.household_id and x.home order by x.at desc limit 1) g on true
  )
  select jsonb_build_object(
    'houses', coalesce((select jsonb_agg(jsonb_build_object(
        'id', h.house, 'label', coalesce(nullif(o.label_ml, ''), nullif(h.raw, ''), '–'),
        'part_id', h.ac_part_id, 'part_number', p.part_number, 'branch_id', h.branch_id,
        'tries', t.n, 'last_try', t.at, 'last_at', w.last_at,
        'last_by', case when w.met_at is not null and w.met_at >= coalesce(h.noted_at, w.met_at)
                        then (select m.full_name from public.members m where m.id = w.met_by)
                        else (select m.full_name from public.members m where m.user_id = h.noted_by limit 1) end,
        'people', h.people) order by p.part_number, h.sn)
      from h
      join went w on w.house = h.house
      join public.ac_polling_parts p on p.id = h.ac_part_id
      left join public.households o on o.id = h.household_id
      left join lateral (
        select count(*) as n, max(x.at) as at from public.voter_house_visits x
        where x.household_id = h.household_id and not x.home and (w.last_at is null or x.at > w.last_at)) t on true), '[]'::jsonb),
    'teams', coalesce((select jsonb_agg(jsonb_build_object(
        'branch_id', k.branch_id, 'branch_name', u.name, 'part_id', k.ac_part_id, 'part_number', p.part_number,
        'can_share', k.branch_id = any (own),
        'members', coalesce((select jsonb_agg(jsonb_build_object('id', m.member_id, 'name', m.member_name, 'role', m.role,
                     'weight', s.houses) order by m.ord)
                   from private.walk_team(k.branch_id, k.ac_part_id) m
                   left join public.voter_walk_shares s on s.branch_id = k.branch_id and s.ac_part_id = k.ac_part_id
                        and s.member_id = m.member_id), '[]'::jsonb)) order by p.part_number, u.name)
      from (select distinct h.branch_id, h.ac_part_id from h where h.branch_id is not null) k
      join public.units u on u.id = k.branch_id
      join public.ac_polling_parts p on p.id = k.ac_part_id), '[]'::jsonb))
  into r;
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values ('walk', p_part_id, jsonb_strip_nulls(jsonb_build_object('branch', p_branch_id)), jsonb_array_length(r -> 'houses'));
  return r;
end $function$;

create or replace function public.voter_house_went(p_household_id uuid, p_home boolean)
 returns void language plpgsql security definer set search_path to ''
as $function$
declare
  ids uuid[] := array(select v.id from public.voters v where v.household_id = p_household_id);
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if cardinality(ids) = 0 or not private.voter_visible(ids[1]) then
    raise exception 'You can only change records in your own area.' using errcode = '42501';
  end if;
  perform private.require_visit_change(ids);
  insert into public.voter_house_visits (household_id, member_id, home)
  values (p_household_id, private.my_member_id(), coalesce(p_home, false));
end $function$;

create or replace function public.voter_set_hold(p_voter_id uuid, p_hold text default null)
 returns void language plpgsql security definer set search_path to ''
as $function$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if not private.voter_visible(p_voter_id) then
    raise exception 'You can only change records in your own area.' using errcode = '42501';
  end if;
  perform private.require_visit_change(array[p_voter_id]);
  update public.voter_field_notes set hold = nullif(p_hold, ''), updated_by = auth.uid(), updated_at = now()
   where voter_id = p_voter_id;
end $function$;

-- Only the branch's own secretary; null goes back to equal parts.
create or replace function public.voter_walk_share(p_branch_id text, p_part_id uuid, p_shares jsonb default null)
 returns void language plpgsql security definer set search_path to ''
as $function$
begin
  if auth.uid() is null or not coalesce(p_branch_id = any (private.my_own_branch_ids()), false) then
    raise exception 'Only the branch secretary shares out the houses.' using errcode = '42501';
  end if;
  if not exists (select 1 from public.voters v where v.ac_part_id = p_part_id and v.branch_id = p_branch_id) then
    raise exception 'Your branch has no voters in this booth.' using errcode = 'P0001';
  end if;
  delete from public.voter_walk_shares where branch_id = p_branch_id and ac_part_id = p_part_id;
  if p_shares is null or jsonb_typeof(p_shares) <> 'object' then return; end if;
  if exists (select 1 from jsonb_each_text(p_shares) x
             where x.key not in (select t.member_id::text from private.walk_team(p_branch_id, p_part_id) t)) then
    raise exception 'The team has changed. Please open this page again.' using errcode = 'P0001';
  end if;
  if coalesce((select sum(x.value::int) from jsonb_each_text(p_shares) x), 0) <= 0 then
    raise exception 'Someone has to walk these houses.' using errcode = '22023';
  end if;
  insert into public.voter_walk_shares (branch_id, ac_part_id, member_id, houses, set_by)
  select p_branch_id, p_part_id, x.key::uuid, x.value::int, private.my_member_id() from jsonb_each_text(p_shares) x;
end $function$;

revoke all on function private.walk_team(text, uuid) from public;
revoke all on function public.voter_walk(text, uuid), public.voter_house_went(uuid, boolean),
  public.voter_set_hold(uuid, text), public.voter_walk_share(text, uuid, jsonb) from public, anon;
grant execute on function public.voter_walk(text, uuid), public.voter_house_went(uuid, boolean),
  public.voter_set_hold(uuid, text), public.voter_walk_share(text, uuid, jsonb) to authenticated, service_role;

-- Loading a newer roll kept the notes but not the side and community added on
-- 22 December: both were lost. They are carried over now, with the reason.
do $do$
declare
  d text := pg_get_functiondef('public.import_roll'::regproc);
  x record;
begin
  for x in select * from (values
    ('n.status_on, n.status_place, n.vote_plan, n.born_on, n.wedding_on', 'n.status_on, n.status_place, n.vote_plan, n.born_on, n.wedding_on, n.side, n.community, n.hold'),
    ('    status_on, status_place, vote_plan, born_on, wedding_on)', '    status_on, status_place, vote_plan, born_on, wedding_on, side, community, hold)'),
    ('o.status_on, o.status_place, o.vote_plan, o.born_on, o.wedding_on', 'o.status_on, o.status_place, o.vote_plan, o.born_on, o.wedding_on, o.side, o.community, o.hold')
  ) v(was, now) loop
    if (length(d) - length(replace(d, x.was, ''))) / length(x.was) <> 1 then
      raise exception 'import_roll has changed: %', left(x.was, 50);
    end if;
    d := replace(d, x.was, x.now);
  end loop;
  execute d;
end $do$;
notify pgrst, 'reload schema';
