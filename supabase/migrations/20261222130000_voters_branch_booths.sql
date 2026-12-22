-- Voters step 4: each branch picks its booths.
--
-- * A branch secretary (for a branch with no secretary, its local secretary)
--   picks the booths the branch works in: the whole booth, or only some of its
--   roll sections (the streets printed on the roll).
-- * A booth picked by one branch is that branch's. Picked by two or more it is
--   shared: a section only one branch asked for goes to that branch; a section
--   several asked for is "to settle" and stays with the branch that picked the
--   booth first until the booth secretary gives it to one of them.
-- * The booth secretary also has the finer tools that already existed: house
--   number ranges and single houses. Local, area and district secretaries no
--   longer link houses (they look only).
-- * Order that decides a voter's branch: single house (hand) > house numbers >
--   section > the booth's first branch. A section nobody asked for has no
--   branch yet.
-- * The booth's "main branch" row in house_branch_rules is kept, as the first
--   branch that picked it, so the tree and older lists keep working.

-- 1. Tables -----------------------------------------------------------------

create table public.branch_booths (
  id uuid primary key default gen_random_uuid(),
  branch_id text not null references public.units(id) on delete cascade,
  ac_part_id uuid not null references public.ac_polling_parts(id) on delete cascade,
  sections integer[],               -- null: the whole booth
  picked_by uuid references public.members(id),
  picked_at timestamptz not null default now(),
  ended_at timestamptz,
  ended_by uuid references public.members(id)
);
create unique index branch_booths_active on public.branch_booths (branch_id, ac_part_id) where ended_at is null;
create index branch_booths_part on public.branch_booths (ac_part_id) where ended_at is null;
alter table public.branch_booths enable row level security;
comment on table public.branch_booths is 'Booths a branch works in (whole booth or some roll sections). Read and changed only through functions.';

create table public.booth_section_owners (
  ac_part_id uuid not null references public.ac_polling_parts(id) on delete cascade,
  section_number integer not null,
  branch_id text not null references public.units(id) on delete cascade,
  set_by uuid references public.members(id),
  set_at timestamptz not null default now(),
  primary key (ac_part_id, section_number)
);
alter table public.booth_section_owners enable row level security;
comment on table public.booth_section_owners is 'The booth secretary''s choice for a roll section several branches asked for.';

-- Today's booth-wide links become picks, so nothing moves.
insert into public.branch_booths (branch_id, ac_part_id, sections, picked_at)
select r.branch_id, r.ac_part_id, null, r.created_at
from public.house_branch_rules r
where r.house_from is null and r.house_prefix is null
on conflict do nothing;

-- 2. Helpers ----------------------------------------------------------------

-- Sections of a booth that have voters, with their printed name.
create or replace function private.booth_section_list(p_part uuid)
returns table (section_number integer, name text, voters bigint, houses bigint)
language sql stable security definer set search_path = ''
as $$
  select v.section_number, coalesce(nullif(s.section_name_en, ''), s.section_name_ml),
         count(*), count(distinct v.household_id)
  from public.voters v
  left join public.ac_part_sections s on s.part_id = v.ac_part_id and s.section_number = v.section_number
  where v.ac_part_id = p_part
  group by v.section_number, s.section_name_en, s.section_name_ml
$$;

-- Who has each section of the booths given (booths that branches picked).
-- claims: branches that asked for it, first picker first.
create or replace function private.booth_section_map(p_parts uuid[])
returns table (part_id uuid, section_number integer, claims text[], owner text, decided boolean, settle boolean)
language sql stable security definer set search_path = ''
as $$
  with secs as (
    select distinct v.ac_part_id, v.section_number from public.voters v
    where v.ac_part_id = any (p_parts)
      and exists (select 1 from public.branch_booths c where c.ac_part_id = v.ac_part_id and c.ended_at is null)
  ), cl as (
    select s.ac_part_id, s.section_number,
           array_agg(c.branch_id order by c.picked_at, c.branch_id) filter (where c.id is not null) as claims
    from secs s
    left join public.branch_booths c on c.ac_part_id = s.ac_part_id and c.ended_at is null
      and (c.sections is null or s.section_number = any (c.sections))
    group by s.ac_part_id, s.section_number
  )
  select cl.ac_part_id, cl.section_number, coalesce(cl.claims, '{}'),
         coalesce(o.branch_id, cl.claims[1]),
         o.branch_id is not null,
         o.branch_id is null and cardinality(coalesce(cl.claims, '{}')) > 1
  from cl
  left join public.booth_section_owners o on o.ac_part_id = cl.ac_part_id and o.section_number = cl.section_number
    and o.branch_id = any (coalesce(cl.claims, '{}'))
$$;

-- Keep the booth's main branch row = the first branch that picked it.
create or replace function private.sync_booth_main(p_part uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare v_first text;
begin
  select c.branch_id into v_first from public.branch_booths c
  where c.ac_part_id = p_part and c.ended_at is null order by c.picked_at, c.branch_id limit 1;
  if v_first is null then
    delete from public.house_branch_rules r where r.ac_part_id = p_part and r.house_from is null and r.house_prefix is null;
  elsif not exists (select 1 from public.house_branch_rules r where r.ac_part_id = p_part
                    and r.house_from is null and r.house_prefix is null and r.branch_id = v_first) then
    delete from public.house_branch_rules r where r.ac_part_id = p_part and r.house_from is null and r.house_prefix is null;
    insert into public.house_branch_rules (ac_part_id, branch_id) values (p_part, v_first);
  end if;
  -- Choices for branches that no longer ask for the section are dropped.
  delete from public.booth_section_owners o
  where o.ac_part_id = p_part and not exists (
    select 1 from public.branch_booths c where c.ac_part_id = p_part and c.ended_at is null
      and c.branch_id = o.branch_id and (c.sections is null or o.section_number = any (c.sections)));
end $$;

-- Branches whose booths this person may pick: their own branch as secretary,
-- and for a local secretary, branches below with no secretary.
create or replace function private.my_pick_branch_ids()
returns text[]
language sql stable security definer set search_path = ''
as $$
  select coalesce(array_agg(distinct b.id), '{}')
  from public.units b
  where b.level = 'branch'
    and (b.id = any (array(select unnest(private.my_secretary_unit_ids())))
      or b.parent_id = any (private.my_local_secretary_ids()))
    and private.can_choose_voter_admin(b.id)
$$;

create or replace function private.require_pick_branch(p_branch text)
returns void
language plpgsql stable security definer set search_path = ''
as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if not private.can_choose_voter_admin(p_branch) then
    raise exception 'Only the branch secretary can pick this branch''s booths.' using errcode = '42501';
  end if;
end $$;

-- 3. Assigning voters to branches -------------------------------------------

create or replace function private.assign_branches(p_parts uuid[])
returns integer
language plpgsql security definer set search_path = ''
as $$
declare n int;
begin
  with f as materialized (
    select x.*, v.section_number from private.house_facts(p_parts) x join public.voters v on v.id = x.voter_id
  ), fam_pin as (
    select f.family_id, mode() within group (order by pin.branch_id) as branch_id
    from f join public.house_branch_pins pin on pin.ac_part_id = f.part_id and pin.epic = f.epic
    where f.family_id is not null group by f.family_id
  ), sec as materialized (
    select * from private.booth_section_map(p_parts)
  ), res as (
    select f.voter_id,
           case when coalesce(pin.branch_id, fp.branch_id) is not null then coalesce(pin.branch_id, fp.branch_id)
                when r.source in ('numbers', 'prefix') then r.branch_id
                when s.part_id is not null then s.owner
                else r.branch_id end as branch_id,
           case when coalesce(pin.branch_id, fp.branch_id) is not null then 'hand'
                when r.source in ('numbers', 'prefix') then r.source
                when s.part_id is not null then case when s.owner is null then null else 'booth' end
                else r.source end as source
    from f
    left join public.house_branch_pins pin on pin.ac_part_id = f.part_id and pin.epic = f.epic
    left join fam_pin fp on fp.family_id = f.family_id
    left join sec s on s.part_id = f.part_id and s.section_number = f.section_number
    left join lateral (
      select x.branch_id,
             case when x.house_from is not null then 'numbers'
                  when x.house_prefix is not null then 'prefix' else 'booth' end as source
      from public.house_branch_rules x
      where x.ac_part_id = f.part_id
        and (x.house_from is null or f.num between x.house_from and x.house_to)
        and (x.house_prefix is null or x.house_prefix = f.prefix)
      order by (x.house_from is not null) desc, (x.house_prefix is not null) desc, x.created_at desc
      limit 1
    ) r on true
  )
  update public.voters v set branch_id = res.branch_id, branch_source = res.source
  from res
  where v.id = res.voter_id
    and (v.branch_id is distinct from res.branch_id or v.branch_source is distinct from res.source);
  get diagnostics n = row_count;
  return n;
end $$;

-- 4. Who links houses: the booth secretary (plus the State office and
--    electoral admins as before). Local, area and district secretaries look.

create or replace function private.house_link_part_ids()
returns uuid[]
language sql stable security definer set search_path = ''
as $$
  select coalesce(array_agg(p.id), '{}')
  from public.ac_polling_parts p
  join public.assembly_constituencies a on a.id = p.ac_id
  where (select private.is_state_office())
     or p.id = any (private.my_booth_part_ids())
     or exists (
       select 1 from private.my_grants_with('houses.link') g
       where g.place_type = 'state'
          or (g.place_type = 'district' and g.district_id = a.district_id)
          or (g.place_type = 'assembly_constituency' and g.ac_id = p.ac_id)
          or (g.place_type = 'local_body' and g.local_body_id = p.local_body_id))
$$;

create or replace function private.require_house_pick(p_part uuid, p_families uuid[])
returns void
language plpgsql stable security definer set search_path = ''
as $$
begin
  perform private.require_house_link(p_part);
end $$;

-- Committees see the "no branch yet" houses of booths their branches picked.
create or replace function private.voter_open_part_ids()
returns uuid[]
language sql stable security definer set search_path = ''
as $$
  select coalesce(array_agg(distinct x.id), '{}') from (
    select r.ac_part_id as id from public.house_branch_rules r
    where r.branch_id = any (array(select unnest(private.voter_branch_ids('{local,area,district}'))))
    union
    select c.ac_part_id from public.branch_booths c
    where c.ended_at is null
      and c.branch_id = any (array(select unnest(private.voter_branch_ids('{local,area,district}'))))
    union
    select p.id
    from public.roll_import_jobs j
    join public.assembly_constituencies a on a.ac_number = j.ac_number
    join public.ac_polling_parts p on p.ac_id = a.id and p.part_number = j.part_number
    where j.created_by = (select auth.uid()) and j.status = 'done'
      and not exists (select 1 from public.house_branch_rules r where r.ac_part_id = p.id)
      and exists (select 1 from public.units u where u.id = any (array(select unnest(private.my_secretary_unit_ids())))
                  and u.level <> 'branch')
  ) x
$$;

create or replace function private.local_booth_part_ids(p_local text)
returns uuid[]
language sql stable security definer set search_path = ''
as $$
  select coalesce(array_agg(distinct x.id), '{}') from (
    select v.ac_part_id as id from public.voters v
    join public.units b on b.id = v.branch_id
    where p_local = any (b.ancestors)
    union
    select r.ac_part_id from public.house_branch_rules r
    join public.units b on b.id = r.branch_id
    where p_local = any (b.ancestors)
    union
    select c.ac_part_id from public.branch_booths c
    join public.units b on b.id = c.branch_id
    where c.ended_at is null and p_local = any (b.ancestors)
  ) x
$$;

-- The old "main branch" button now picks the booth for that branch.
create or replace function public.voter_branch_rule_set(p_part_id uuid, p_branch_id text, p_prefix integer default null,
                                                        p_from integer default null, p_to integer default null)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  perform private.require_house_link(p_part_id);
  if not private.branch_fits_part(p_branch_id, p_part_id) then
    raise exception 'Choose a branch in this district.' using errcode = '22023';
  end if;
  if (p_from is null) <> (p_to is null) or p_from < 1 or p_to < p_from then
    raise exception 'Check the house numbers.' using errcode = '22023';
  end if;
  if p_prefix is null and p_from is null then
    insert into public.branch_booths (branch_id, ac_part_id, picked_by)
    values (p_branch_id, p_part_id, private.my_member_id())
    on conflict (branch_id, ac_part_id) where ended_at is null do update set sections = null;
    perform private.sync_booth_main(p_part_id);
  else
    delete from public.house_branch_rules r
    where r.ac_part_id = p_part_id and r.house_prefix is not distinct from p_prefix
      and r.house_from is not distinct from p_from and r.house_to is not distinct from p_to;
    insert into public.house_branch_rules (ac_part_id, branch_id, house_prefix, house_from, house_to)
    values (p_part_id, p_branch_id, p_prefix, p_from, p_to);
  end if;
  perform private.assign_branches(array[p_part_id]);
end $$;

create or replace function public.voter_branch_rule_remove(p_rule_id uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare v_part uuid; v_main boolean;
begin
  select r.ac_part_id, r.house_from is null and r.house_prefix is null into v_part, v_main
  from public.house_branch_rules r where r.id = p_rule_id;
  perform private.require_house_link(v_part);
  if v_main then
    raise exception 'The booth''s branches are picked by the branches themselves.' using errcode = '22023';
  end if;
  delete from public.house_branch_rules r where r.id = p_rule_id;
  perform private.assign_branches(array[v_part]);
end $$;

-- 5. Branch: pick booths ----------------------------------------------------

-- Booths a branch can pick: its own picks, booths near it (where branches of
-- the same local committee work), and with a search, any booth in its district.
create or replace function public.branch_booth_choices(p_branch text, p_search text default null)
returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_local text;
  q text := nullif(lower(trim(p_search)), '');
  v_out jsonb;
begin
  perform private.require_pick_branch(p_branch);
  select b.parent_id into v_local from public.units b where b.id = p_branch;
  with district_parts as (
    select p.id from public.ac_polling_parts p
    join public.assembly_constituencies a on a.id = p.ac_id
    join public.districts d on d.id = a.district_id
    join public.units du on du.level = 'district' and lower(coalesce(du.place, du.name)) = lower(d.name)
    join public.units b on b.id = p_branch and du.id = any (b.ancestors)
  ), near_bodies as (
    select distinct p.local_body_id from public.ac_polling_parts p
    where p.id = any (private.local_booth_part_ids(v_local))
       or p.id in (select c.ac_part_id from public.branch_booths c where c.branch_id = p_branch and c.ended_at is null)
  ), cand as (
    select p.id, p.part_number, a.ac_number, p.local_body_id,
           coalesce(nullif(p.polling_station_name_en, ''), p.polling_station_name_ml, '') as station,
           exists (select 1 from public.branch_booths c where c.ac_part_id = p.id and c.branch_id = p_branch and c.ended_at is null) as mine
    from public.ac_polling_parts p
    join public.assembly_constituencies a on a.id = p.ac_id
    where p.id in (select id from district_parts)
      and exists (select 1 from public.voters v where v.ac_part_id = p.id)
      and (exists (select 1 from public.branch_booths c where c.ac_part_id = p.id and c.branch_id = p_branch and c.ended_at is null)
        or (q is null and p.local_body_id in (select local_body_id from near_bodies))
        or (q is not null and (p.part_number::text = q
              or lower(coalesce(p.polling_station_name_en, '')) like '%' || q || '%'
              or coalesce(p.polling_station_name_ml, '') like '%' || trim(p_search) || '%')))
    order by mine desc, a.ac_number, p.part_number
    limit 120
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'part_id', c.id, 'part_number', c.part_number, 'ac_number', c.ac_number, 'station', c.station,
    'local_body_id', c.local_body_id, 'local_body', coalesce(lb.name, lb.name_ml),
    'mine', c.mine,
    'my_sections', (select to_jsonb(x.sections) from public.branch_booths x
                    where x.ac_part_id = c.id and x.branch_id = p_branch and x.ended_at is null),
    'voters', (select count(*) from public.voters v where v.ac_part_id = c.id),
    'houses', (select count(distinct v.household_id) from public.voters v where v.ac_part_id = c.id),
    'sections', (select coalesce(jsonb_agg(jsonb_build_object('number', s.section_number, 'name', s.name,
                        'voters', s.voters, 'houses', s.houses) order by s.section_number), '[]')
                 from private.booth_section_list(c.id) s),
    'others', (select coalesce(jsonb_agg(jsonb_build_object('id', x.branch_id, 'name', u.name, 'sections', to_jsonb(x.sections))
                        order by x.picked_at), '[]')
               from public.branch_booths x join public.units u on u.id = x.branch_id
               where x.ac_part_id = c.id and x.ended_at is null and x.branch_id <> p_branch),
    'to_settle', (select count(*) from private.booth_section_map(array[c.id]) m where m.settle),
    'has_secretary', exists (select 1 from public.booth_secretaries s where s.ac_part_id = c.id and s.revoked_at is null))
    order by c.mine desc, c.ac_number, c.part_number), '[]')
  into v_out
  from cand c left join public.local_bodies lb on lb.id = c.local_body_id;
  return v_out;
end $$;

create or replace function public.branch_booth_pick(p_branch text, p_part uuid, p_sections integer[] default null)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.my_member_id();
  v_all integer[];
  v_secs integer[];
  v_before int;
  v_after int;
  v_label text;
  v_branch text;
begin
  perform private.require_pick_branch(p_branch);
  if not private.branch_fits_part(p_branch, p_part) then
    raise exception 'Choose a booth in your district.' using errcode = '22023';
  end if;
  select array_agg(s.section_number order by s.section_number) into v_all from private.booth_section_list(p_part) s;
  if v_all is null then raise exception 'This booth has no voters loaded yet.' using errcode = '22023'; end if;
  if p_sections is not null then
    select array_agg(distinct x order by x) into v_secs from unnest(p_sections) x where x = any (v_all);
    if v_secs is null then raise exception 'Choose at least one street.' using errcode = '22023'; end if;
    if v_secs = v_all then v_secs := null; end if;
  end if;
  select count(*) into v_before from private.booth_section_map(array[p_part]) m where m.settle;

  insert into public.branch_booths (branch_id, ac_part_id, sections, picked_by)
  values (p_branch, p_part, v_secs, me)
  on conflict (branch_id, ac_part_id) where ended_at is null do update set sections = excluded.sections;

  perform private.sync_booth_main(p_part);
  perform private.assign_branches(array[p_part]);
  select count(*) into v_after from private.booth_section_map(array[p_part]) m where m.settle;

  -- Tell the booth secretary when there is something new to settle.
  if v_after > v_before then
    select 'Booth ' || p.part_number into v_label from public.ac_polling_parts p where p.id = p_part;
    select u.name into v_branch from public.units u where u.id = p_branch;
    perform private.notify_push(jsonb_build_object(
      'type', 'direct',
      'member_ids', (select coalesce(jsonb_agg(s.member_id), '[]') from public.booth_secretaries s
                     where s.ac_part_id = p_part and s.revoked_at is null),
      'title', coalesce(v_label, 'A booth') || ' is shared',
      'body', coalesce(v_branch, 'Another branch') || ' also picked it. Give each street to one branch.',
      'data', jsonb_build_object('type', 'voter_admin')));
  end if;
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values ('booth_pick', p_part, jsonb_build_object('branch', p_branch, 'sections', to_jsonb(v_secs)), 1);
  return jsonb_build_object('to_settle', v_after, 'shared',
    (select count(*) from public.branch_booths c where c.ac_part_id = p_part and c.ended_at is null) > 1);
end $$;

create or replace function public.branch_booth_drop(p_branch text, p_part uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  perform private.require_pick_branch(p_branch);
  update public.branch_booths set ended_at = now(), ended_by = private.my_member_id()
   where branch_id = p_branch and ac_part_id = p_part and ended_at is null;
  perform private.sync_booth_main(p_part);
  perform private.assign_branches(array[p_part]);
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values ('booth_drop', p_part, jsonb_build_object('branch', p_branch), 1);
end $$;

-- 6. Booth: who has which street -------------------------------------------

create or replace function public.booth_split(p_part uuid)
returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_settle boolean := private.is_state_office() or p_part = any (private.my_booth_part_ids());
  v_pick text[] := private.my_pick_branch_ids();
  v_out jsonb;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if not (v_settle or p_part = any (private.voter_part_ids())
          or exists (select 1 from public.branch_booths c where c.ac_part_id = p_part and c.ended_at is null
                     and c.branch_id = any (v_pick))) then
    raise exception 'You can only open booths in your own area.' using errcode = '42501';
  end if;
  select jsonb_build_object(
    'part_id', p.id, 'part_number', p.part_number, 'ac_number', a.ac_number,
    'station', coalesce(nullif(p.polling_station_name_en, ''), p.polling_station_name_ml, ''),
    'local_body', coalesce(lb.name, lb.name_ml),
    'can_settle', v_settle,
    'can_link', p.id = any (private.house_link_part_ids()),
    'secretary', (select m.full_name from public.booth_secretaries s join public.members m on m.id = s.member_id
                  where s.ac_part_id = p.id and s.revoked_at is null limit 1),
    'voters', (select count(*) from public.voters v where v.ac_part_id = p.id),
    'houses', (select count(distinct v.household_id) from public.voters v where v.ac_part_id = p.id),
    'no_branch', (select count(distinct v.household_id) from public.voters v where v.ac_part_id = p.id and v.branch_id is null),
    'no_branch_voters', (select count(*) from public.voters v where v.ac_part_id = p.id and v.branch_id is null),
    'by_hand', (select count(distinct v.household_id) from public.voters v where v.ac_part_id = p.id and v.branch_source in ('hand', 'numbers', 'prefix')),
    'branches', (select coalesce(jsonb_agg(jsonb_build_object(
                    'id', c.branch_id, 'name', u.name, 'sections', to_jsonb(c.sections),
                    'can_pick', c.branch_id = any (v_pick),
                    'voters', (select count(*) from public.voters v where v.ac_part_id = p.id and v.branch_id = c.branch_id),
                    'houses', (select count(distinct v.household_id) from public.voters v where v.ac_part_id = p.id and v.branch_id = c.branch_id))
                  order by c.picked_at), '[]')
                 from public.branch_booths c join public.units u on u.id = c.branch_id
                 where c.ac_part_id = p.id and c.ended_at is null),
    'sections', (select coalesce(jsonb_agg(jsonb_build_object(
                    'number', s.section_number, 'name', s.name, 'voters', s.voters, 'houses', s.houses,
                    'claims', (select coalesce(jsonb_agg(jsonb_build_object('id', t.x, 'name', u.name) order by t.o), '[]')
                               from unnest(m.claims) with ordinality t(x, o) join public.units u on u.id = t.x),
                    'owner_id', m.owner, 'owner_name', (select u.name from public.units u where u.id = m.owner),
                    'decided', coalesce(m.decided, false), 'settle', coalesce(m.settle, false))
                  order by s.section_number), '[]')
                 from private.booth_section_list(p.id) s
                 left join private.booth_section_map(array[p.id]) m on m.section_number = s.section_number))
  into v_out
  from public.ac_polling_parts p
  join public.assembly_constituencies a on a.id = p.ac_id
  left join public.local_bodies lb on lb.id = p.local_body_id
  where p.id = p_part;
  return v_out;
end $$;

create or replace function public.booth_section_set(p_part uuid, p_section integer, p_branch text)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if not (private.is_state_office() or p_part = any (private.my_booth_part_ids())) then
    raise exception 'Only the booth secretary can settle a shared street.' using errcode = '42501';
  end if;
  if not exists (select 1 from private.booth_section_map(array[p_part]) m
                 where m.section_number = p_section and p_branch = any (m.claims)) then
    raise exception 'Give the street to one of the branches that asked for it.' using errcode = '22023';
  end if;
  insert into public.booth_section_owners (ac_part_id, section_number, branch_id, set_by)
  values (p_part, p_section, p_branch, private.my_member_id())
  on conflict (ac_part_id, section_number) do update
    set branch_id = excluded.branch_id, set_by = excluded.set_by, set_at = now();
  perform private.assign_branches(array[p_part]);
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values ('booth_settle', p_part, jsonb_build_object('section', p_section, 'branch', p_branch), 1);
end $$;

-- 7. Access: which branches I pick booths for ------------------------------

create or replace function public.voter_my_access()
returns jsonb
language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object(
    'secretary', u.id is not null,
    'unit_id', u.id, 'unit_name', u.name, 'level', u.level,
    'can_link', coalesce(u.level <> 'branch', false),
    'can_update', private.voter_branch_ids('{branch}') <> '{}' or private.my_booth_part_ids() <> '{}',
    'booth_lead', private.my_local_secretary_ids() <> '{}',
    'upload_acs', to_jsonb(private.roll_upload_ac_numbers()),
    'pick_branches', coalesce((
      select jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name) order by b.name)
      from public.units b where b.id = any (private.my_pick_branch_ids())), '[]'::jsonb),
    'admin_branches', coalesce((
      select jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'given_by', g.full_name, 'given_at', a.created_at) order by b.name)
      from public.branch_voter_admins a
      join public.units b on b.id = a.branch_id
      left join public.members g on g.id = a.granted_by
      where a.member_id = private.my_member_id() and a.revoked_at is null
        and a.branch_id = any (private.my_voter_admin_branch_ids())), '[]'::jsonb),
    'booths', coalesce((
      select jsonb_agg(jsonb_build_object('id', p.id, 'part_number', p.part_number, 'ac_number', c.ac_number,
               'station', coalesce(nullif(p.polling_station_name_en, ''), p.polling_station_name_ml, ''),
               'local_body_id', p.local_body_id, 'given_by', g.full_name,
               'shared', (select count(*) from public.branch_booths x where x.ac_part_id = p.id and x.ended_at is null) > 1,
               'to_settle', (select count(*) from private.booth_section_map(array[p.id]) m where m.settle))
             order by c.ac_number, p.part_number)
      from public.booth_secretaries s
      join public.members me on me.id = s.member_id and me.user_id = (select auth.uid()) and me.status = 'active'
      join public.ac_polling_parts p on p.id = s.ac_part_id
      join public.assembly_constituencies c on c.id = p.ac_id
      left join public.members g on g.id = s.granted_by
      where s.revoked_at is null), '[]'::jsonb))
  from (select 1) one
  left join lateral (
    select s.id, s.name, s.level from public.units s
    where s.id = any (array(select unnest(private.my_secretary_unit_ids())))
    order by cardinality(s.ancestors) limit 1) u on true
$$;

-- 8. Grants -------------------------------------------------------------------

revoke all on function private.booth_section_list(uuid), private.booth_section_map(uuid[]), private.sync_booth_main(uuid),
  private.my_pick_branch_ids(), private.require_pick_branch(text) from public, anon, authenticated;
revoke all on function public.branch_booth_choices(text, text), public.branch_booth_pick(text, uuid, integer[]),
  public.branch_booth_drop(text, uuid), public.booth_split(uuid), public.booth_section_set(uuid, integer, text) from public, anon;
grant execute on function public.branch_booth_choices(text, text), public.branch_booth_pick(text, uuid, integer[]),
  public.branch_booth_drop(text, uuid), public.booth_split(uuid), public.booth_section_set(uuid, integer, text) to authenticated;
