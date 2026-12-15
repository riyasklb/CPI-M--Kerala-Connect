-- Houses linked to party branches (Electoral plan, flow 2).
--
-- A booth and a branch do not share the same border, so each house is linked
-- to a branch. Links are kept as rules and hand picks beside the roll, never
-- on it, so a newer roll keeps them and new voters follow their house.
--
--   1. hand pick (by voter ID, for the whole family)
--   2. house numbers from-to, optionally only numbers with one first part
--      (12 in 12/400; the roll often prints the ward before the slash)
--   3. every house with that first part
--   4. the booth's main branch
--
-- voters.branch_id holds the worked-out answer for fast lists and counts.

-- 1. Tables ------------------------------------------------------------------

create table public.house_branch_rules (
  id uuid primary key default gen_random_uuid(),
  ac_part_id uuid not null references public.ac_polling_parts (id) on delete cascade,
  branch_id text not null references public.units (id) on delete cascade,
  house_prefix int check (house_prefix between 1 and 999),
  house_from int check (house_from > 0),
  house_to int,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  constraint house_branch_rules_range check (
    (house_from is null and house_to is null) or (house_from is not null and house_to >= house_from))
);
create index house_branch_rules_branch on public.house_branch_rules (branch_id);
create index house_branch_rules_part on public.house_branch_rules (ac_part_id);
-- One main branch per booth; one branch per first part.
create unique index house_branch_rules_main on public.house_branch_rules (ac_part_id)
  where house_from is null and house_prefix is null;
create unique index house_branch_rules_prefix on public.house_branch_rules (ac_part_id, house_prefix)
  where house_from is null and house_prefix is not null;

create table public.house_branch_pins (
  ac_part_id uuid not null references public.ac_polling_parts (id) on delete cascade,
  epic text not null,
  branch_id text not null references public.units (id) on delete cascade,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  primary key (ac_part_id, epic)
);
create index house_branch_pins_branch on public.house_branch_pins (branch_id);

-- Read and written only through the functions below.
alter table public.house_branch_rules enable row level security;
alter table public.house_branch_pins enable row level security;
revoke all on public.house_branch_rules, public.house_branch_pins from anon, authenticated;

create trigger house_branch_rules_audit after insert or update or delete on public.house_branch_rules
  for each row execute function private.geo_audit();

alter table public.voters
  add column branch_id text references public.units (id) on delete set null,
  add column branch_source text check (branch_source in ('hand', 'numbers', 'prefix', 'booth'));
create index voters_branch on public.voters (branch_id) where branch_id is not null;

-- 2. Who may link ------------------------------------------------------------

insert into public.access_permissions (code, label, area)
values ('houses.link', 'Link houses to party branches', 'voters') on conflict (code) do nothing;
insert into public.access_role_permissions (role_code, permission_code)
values ('voter_lead', 'houses.link'), ('voter_coordinator', 'houses.link') on conflict do nothing;

create function private.house_link_part_ids() returns uuid[]
language sql stable security definer set search_path to '' as $$
  select coalesce(array_agg(p.id), '{}')
  from public.ac_polling_parts p
  join public.assembly_constituencies a on a.id = p.ac_id
  where (select private.is_state_office())
     or exists (
       select 1 from private.my_grants_with('houses.link') g
       where g.place_type = 'state'
          or (g.place_type = 'district' and g.district_id = a.district_id)
          or (g.place_type = 'assembly_constituency' and g.ac_id = p.ac_id)
          or (g.place_type = 'local_body' and g.local_body_id = p.local_body_id))
$$;

create function private.require_house_link(p_part uuid) returns void
language plpgsql stable security definer set search_path to '' as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if p_part is null or not (p_part = any (private.house_link_part_ids())) then
    raise exception 'You cannot link houses to branches in this booth.' using errcode = '42501';
  end if;
end $$;

-- Branches under the district this booth is in.
create function private.branch_fits_part(p_branch text, p_part uuid) returns boolean
language sql stable security definer set search_path to '' as $$
  select exists (
    select 1
    from public.ac_polling_parts p
    join public.assembly_constituencies a on a.id = p.ac_id
    join public.districts d on d.id = a.district_id
    join public.units du on du.level = 'district' and lower(coalesce(du.place, du.name)) = lower(d.name)
    join public.units b on b.level = 'branch' and du.id = any (b.ancestors)
    where p.id = p_part and b.id = p_branch)
$$;

-- 3. House numbers -----------------------------------------------------------

-- The first part of a number like 12/400 (or the second in 444/12): the ward
-- printed on the roll. 0 means the roll does not say.
create function private.house_prefix(t text) returns int
language sql immutable parallel safe set search_path to '' as $$
  with x as (
    select substring(t from '(\d{1,6})[^/0-9]*/')::int as a, substring(t from '/\s*(\d{1,6})')::int as b)
  select nullif(case
    when t is null or t not like '%/%' then null
    when a is not null and a <= 25 then a
    when a is not null and b is not null and b <= 25 then b
  end, 0)
  from x
$$;

-- Number and first part for every voter; a voter printed without a number
-- takes the one of their family.
create function private.house_facts(p_parts uuid[])
returns table (voter_id uuid, part_id uuid, family_id uuid, epic text, num int, prefix int)
language sql stable security definer set search_path to '' as $$
  with k as (
    select v.id, v.ac_part_id, v.household_id, v.epic,
           private.house_num(v.house_no)::int as num, private.house_prefix(v.house_no) as prefix
    from public.voters v where v.ac_part_id = any (p_parts)
  ), fam as (
    select k.household_id, mode() within group (order by k.num) as num,
           mode() within group (order by k.prefix) as prefix
    from k where k.household_id is not null group by k.household_id
  )
  select k.id, k.ac_part_id, k.household_id, k.epic,
         coalesce(k.num, fam.num), coalesce(k.prefix, fam.prefix)
  from k left join fam on fam.household_id = k.household_id
$$;

-- Works out every voter's branch in these booths.
create function private.assign_branches(p_parts uuid[]) returns int
language plpgsql security definer set search_path to '' as $$
declare n int;
begin
  with f as materialized (
    select * from private.house_facts(p_parts)
  ), fam_pin as (
    select f.family_id, mode() within group (order by pin.branch_id) as branch_id
    from f join public.house_branch_pins pin on pin.ac_part_id = f.part_id and pin.epic = f.epic
    where f.family_id is not null group by f.family_id
  ), res as (
    select f.voter_id,
           coalesce(pin.branch_id, fp.branch_id, r.branch_id) as branch_id,
           case when coalesce(pin.branch_id, fp.branch_id) is not null then 'hand' else r.source end as source
    from f
    left join public.house_branch_pins pin on pin.ac_part_id = f.part_id and pin.epic = f.epic
    left join fam_pin fp on fp.family_id = f.family_id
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

-- A newly loaded roll: link its voters straight away.
create function private.assign_branches_after_import() returns trigger
language plpgsql security definer set search_path to '' as $$
declare v_part uuid;
begin
  select p.id into v_part from public.ac_polling_parts p
  join public.assembly_constituencies a on a.id = p.ac_id
  where a.ac_number = new.ac_number and p.part_number = new.part_number;
  if v_part is not null then perform private.assign_branches(array[v_part]); end if;
  return null;
end $$;
create trigger roll_import_jobs_assign_branches after update of status on public.roll_import_jobs
  for each row when (new.status = 'done' and old.status is distinct from 'done')
  execute function private.assign_branches_after_import();

-- 4. Functions the app calls -------------------------------------------------

-- Branches to choose from for this panchayat; ones already used come first.
create function public.voter_branch_options(p_local_body_id uuid)
returns table (id text, name text, local_id text, local_name text, voters bigint)
language plpgsql stable security definer set search_path to '' as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  with parts as (
    select p.id from public.ac_polling_parts p
    where p.local_body_id = p_local_body_id and p.id = any (private.voter_part_ids())
  ), used as (
    select v.branch_id, count(*) as n from public.voters v
    where v.ac_part_id in (select parts.id from parts) and v.branch_id is not null group by v.branch_id
  )
  select b.id, b.name, l.id, l.name, coalesce(used.n, 0)
  from public.local_bodies lb
  join public.districts d on d.id = lb.district_id
  join public.units du on du.level = 'district' and lower(coalesce(du.place, du.name)) = lower(d.name)
  join public.units b on b.level = 'branch' and du.id = any (b.ancestors)
  left join public.units l on l.id = b.parent_id
  left join used on used.branch_id = b.id
  where lb.id = p_local_body_id and exists (select 1 from parts)
  order by (used.n is null), l.name, b.name;
end $$;

-- Counts for each booth and branch in a panchayat. branch_id null: not linked yet.
create function public.voter_branch_overview(p_local_body_id uuid)
returns table (part_id uuid, part_number int, station_name text, can_link boolean, branch_id text, branch_name text,
  voters bigint, families bigint, updated bigint, with_us bigint, undecided bigint, against bigint)
language plpgsql stable security definer set search_path to '' as $$
declare
  seen uuid[] := private.voter_part_ids();
  link uuid[] := private.house_link_part_ids();
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  select p.id, p.part_number, coalesce(p.polling_station_name_en, p.polling_station_name_ml), p.id = any (link),
         v.branch_id, b.name, count(*), count(distinct v.household_id), count(f.voter_id),
         count(*) filter (where f.leaning in ('supporter', 'leaning_us')),
         count(*) filter (where f.leaning = 'undecided'),
         count(*) filter (where f.leaning in ('leaning_away', 'opposed'))
  from public.voters v
  join public.ac_polling_parts p on p.id = v.ac_part_id
  left join public.units b on b.id = v.branch_id
  left join public.voter_field_notes f on f.voter_id = v.id
  where p.local_body_id = p_local_body_id and p.id = any (seen)
  group by p.id, v.branch_id, b.name
  order by p.part_number, count(*) desc;
end $$;

-- One booth: its rules, the first parts its numbers use, and what is left to check.
create function public.voter_branch_booth(p_part_id uuid) returns jsonb
language plpgsql stable security definer set search_path to '' as $$
declare
  v_split boolean;
  v_out jsonb;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if not (p_part_id = any (private.voter_part_ids())) then
    raise exception 'You can only open booths in your own area.' using errcode = '42501';
  end if;
  v_split := exists (select 1 from public.house_branch_rules r where r.ac_part_id = p_part_id
                     and (r.house_from is not null or r.house_prefix is not null));
  with f as materialized (select * from private.house_facts(array[p_part_id])),
  fam as (
    select f.family_id, bool_or(f.num is not null) as numbered,
           bool_or(v.branch_id is null) as unlinked, bool_and(v.branch_source = 'hand') as hand
    from f join public.voters v on v.id = f.voter_id group by f.family_id
  )
  select jsonb_build_object(
    'can_link', p_part_id = any (private.house_link_part_ids()),
    'split', v_split,
    'voters', (select count(*) from f),
    'families', (select count(*) from fam),
    'no_number', (select count(*) from fam where not fam.numbered),
    'none', (select count(*) from fam where fam.unlinked),
    -- Without a number a family simply gets the main branch. Worth a look
    -- only when the booth is shared between branches.
    'check', case when v_split then (select count(*) from fam where not fam.numbered and fam.hand is not true) else 0 end,
    'prefixes', coalesce((select jsonb_agg(jsonb_build_object('prefix', x.prefix, 'families', x.n, 'min', x.lo, 'max', x.hi)
                                           order by x.n desc)
                          from (select f.prefix, count(distinct f.family_id) n, min(f.num) lo, max(f.num) hi
                                from f where f.prefix is not null group by f.prefix having count(*) >= 5) x), '[]'),
    'rules', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'branch_id', r.branch_id, 'branch_name', b.name,
                                  'prefix', r.house_prefix, 'from', r.house_from, 'to', r.house_to)
                                  order by (r.house_from is null and r.house_prefix is null) desc, r.created_at)
                       from public.house_branch_rules r join public.units b on b.id = r.branch_id
                       where r.ac_part_id = p_part_id), '[]'),
    'branches', coalesce((select jsonb_agg(jsonb_build_object('id', x.branch_id, 'name', x.name, 'voters', x.n,
                                     'families', x.fams) order by x.n desc)
                          from (select v.branch_id, b.name, count(*) n, count(distinct v.household_id) fams
                                from public.voters v join public.units b on b.id = v.branch_id
                                where v.ac_part_id = p_part_id group by v.branch_id, b.name) x), '[]'))
  into v_out;
  return v_out;
end $$;

-- How many houses a range would cover, before saving it.
create function public.voter_branch_preview(p_part_id uuid, p_prefix int default null, p_from int default null, p_to int default null)
returns table (families bigint, voters bigint)
language plpgsql stable security definer set search_path to '' as $$
begin
  perform private.require_house_link(p_part_id);
  return query
  select count(distinct f.family_id), count(*)
  from private.house_facts(array[p_part_id]) f
  where (p_from is null or f.num between p_from and coalesce(p_to, p_from))
    and (p_prefix is null or f.prefix = p_prefix);
end $$;

-- Adds a rule: no numbers and no first part = the booth's main branch.
create function public.voter_branch_rule_set(p_part_id uuid, p_branch_id text,
  p_prefix int default null, p_from int default null, p_to int default null)
returns void language plpgsql security definer set search_path to '' as $$
begin
  perform private.require_house_link(p_part_id);
  if not private.branch_fits_part(p_branch_id, p_part_id) then
    raise exception 'Choose a branch in this district.' using errcode = '22023';
  end if;
  if (p_from is null) <> (p_to is null) or p_from < 1 or p_to < p_from then
    raise exception 'Check the house numbers.' using errcode = '22023';
  end if;
  delete from public.house_branch_rules r
  where r.ac_part_id = p_part_id and r.house_prefix is not distinct from p_prefix
    and r.house_from is not distinct from p_from and r.house_to is not distinct from p_to;
  insert into public.house_branch_rules (ac_part_id, branch_id, house_prefix, house_from, house_to)
  values (p_part_id, p_branch_id, p_prefix, p_from, p_to);
  perform private.assign_branches(array[p_part_id]);
end $$;

create function public.voter_branch_rule_remove(p_rule_id uuid)
returns void language plpgsql security definer set search_path to '' as $$
declare v_part uuid;
begin
  select r.ac_part_id into v_part from public.house_branch_rules r where r.id = p_rule_id;
  perform private.require_house_link(v_part);
  delete from public.house_branch_rules r where r.id = p_rule_id;
  perform private.assign_branches(array[v_part]);
end $$;

-- Families of a booth with their branch. p_show: 'check' (no house number and
-- not picked by hand), 'none' (no branch yet), or null for all.
create function public.voter_branch_houses(p_part_id uuid, p_show text default null, p_search text default null,
  p_limit int default 100, p_offset int default 0)
returns table (family_id uuid, label_ml text, member_names text, members bigint, numbered boolean,
  branch_id text, branch_name text, source text, mixed boolean, total_count bigint)
language plpgsql security definer set search_path to '' as $$
declare
  q text := nullif(private.ml_norm(p_search), '');
  lq text := case when p_search ~ '[A-Za-z]' then nullif(private.lat_key(p_search), '') end;
  n int;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if not (p_part_id = any (private.voter_part_ids())) then
    raise exception 'You can only open booths in your own area.' using errcode = '42501';
  end if;
  return query
  with f as materialized (select * from private.house_facts(array[p_part_id])),
  fam as (
    select h.id as fid, h.label_ml as label, min(v.serial_no) as first_serial,
           array_to_string((array_agg(v.name_ml order by v.age desc nulls last, v.serial_no))[1:3], ', ') as names,
           count(*) as cnt, bool_or(f.num is not null) as has_num,
           mode() within group (order by v.branch_id) as bid,
           mode() within group (order by v.branch_source) as src,
           bool_and(v.branch_source = 'hand') as hand,
           bool_or(v.branch_id is null) as unlinked,
           count(distinct coalesce(v.branch_id, '-')) > 1 as mix,
           bool_or(q is null or private.ml_norm(v.name_ml) like '%' || q || '%'
                   or private.ml_norm(v.house_raw) like '%' || q || '%' or v.serial_no::text = q
                   or (lq is not null and (v.name_key like '%' || lq || '%' or v.other_key like '%' || lq || '%'))) as hit
    from f join public.voters v on v.id = f.voter_id
    join public.households h on h.id = v.household_id
    group by h.id, h.label_ml
  )
  select fam.fid, fam.label, fam.names, fam.cnt, fam.has_num, fam.bid, b.name, fam.src, fam.mix, count(*) over ()
  from fam left join public.units b on b.id = fam.bid
  where fam.hit
    and (p_show is null or (p_show = 'none' and fam.unlinked)
         or (p_show = 'check' and not fam.has_num and fam.hand is not true))
  order by fam.first_serial
  limit least(greatest(coalesce(p_limit, 100), 1), 200) offset greatest(coalesce(p_offset, 0), 0);
  get diagnostics n = row_count;
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values ('branch_houses', p_part_id, jsonb_strip_nulls(jsonb_build_object('show', p_show, 'search', p_search, 'offset', p_offset)), n);
end $$;

-- Picks a branch for these families by hand. Null branch: undo the hand pick.
create function public.voter_branch_set_houses(p_family_ids uuid[], p_branch_id text default null)
returns int language plpgsql security definer set search_path to '' as $$
declare
  v_parts uuid[];
  v_part uuid;
  n int;
begin
  if coalesce(cardinality(p_family_ids), 0) = 0 then return 0; end if;
  if cardinality(p_family_ids) > 300 then
    raise exception 'Choose up to 300 houses at a time.' using errcode = '22023';
  end if;
  select array_agg(distinct h.ac_part_id) into v_parts from public.households h where h.id = any (p_family_ids);
  if v_parts is null then raise exception 'These houses are no longer on the list.' using errcode = '22023'; end if;
  foreach v_part in array v_parts loop
    perform private.require_house_link(v_part);
    if p_branch_id is not null and not private.branch_fits_part(p_branch_id, v_part) then
      raise exception 'Choose a branch in this district.' using errcode = '22023';
    end if;
  end loop;
  if p_branch_id is null then
    delete from public.house_branch_pins pin using public.voters v
    where v.household_id = any (p_family_ids) and pin.ac_part_id = v.ac_part_id and pin.epic = v.epic;
  else
    insert into public.house_branch_pins (ac_part_id, epic, branch_id)
    select distinct on (v.ac_part_id, v.epic) v.ac_part_id, v.epic, p_branch_id
    from public.voters v where v.household_id = any (p_family_ids) and v.epic is not null
    on conflict (ac_part_id, epic) do update
      set branch_id = excluded.branch_id, created_by = excluded.created_by, created_at = now();
  end if;
  get diagnostics n = row_count;
  perform private.assign_branches(v_parts);
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values ('branch_hand_pick', v_parts[1], jsonb_build_object('families', to_jsonb(p_family_ids), 'branch', p_branch_id), n);
  return n;
end $$;

-- 5. Voter lists can be opened by branch ('none' = not linked yet) -------------

do $mig$
declare
  d text;
  cond constant text := E'\n    and (p_branch_id is null or v.branch_id = p_branch_id or (p_branch_id = ''none'' and v.branch_id is null))';
  changed constant text := 'A voter function changed; update this migration.';
begin
  select pg_get_functiondef('public.voter_list'::regproc) into strict d;
  if d not like '%p_offset integer DEFAULT 0)%' or d not like '%total_count bigint)%'
     or d not like '%m.full_name, count(*) over ()%' or d not like '%on m.user_id = f.updated_by%'
     or d not like '%and (p_ward_id is null or v.ward_id = p_ward_id)%' or d not like '%''offset'', p_offset)%' then
    raise exception '%', changed;
  end if;
  d := replace(d, 'p_offset integer DEFAULT 0)', 'p_offset integer DEFAULT 0, p_branch_id text DEFAULT NULL::text)');
  d := replace(d, 'total_count bigint)', 'total_count bigint, branch_id text, branch_name text)');
  d := replace(d, 'm.full_name, count(*) over ()', 'm.full_name, count(*) over (), v.branch_id, bu.name');
  d := replace(d, 'on m.user_id = f.updated_by', E'on m.user_id = f.updated_by\n  left join public.units bu on bu.id = v.branch_id');
  d := replace(d, 'and (p_ward_id is null or v.ward_id = p_ward_id)', 'and (p_ward_id is null or v.ward_id = p_ward_id)' || cond);
  d := replace(d, '''offset'', p_offset)', '''offset'', p_offset, ''branch'', p_branch_id)');
  drop function public.voter_list;
  execute d;

  select pg_get_functiondef('public.voter_summary'::regproc) into strict d;
  if d not like '%p_ward_id uuid DEFAULT NULL::uuid)%' or d not like '%and (p_ward_id is null or v.ward_id = p_ward_id)%' then
    raise exception '%', changed;
  end if;
  d := replace(d, 'p_ward_id uuid DEFAULT NULL::uuid)', 'p_ward_id uuid DEFAULT NULL::uuid, p_branch_id text DEFAULT NULL::text)');
  d := replace(d, 'and (p_ward_id is null or v.ward_id = p_ward_id)', 'and (p_ward_id is null or v.ward_id = p_ward_id)' || cond);
  drop function public.voter_summary;
  execute d;

  select pg_get_functiondef('public.voter_households'::regproc) into strict d;
  if d not like '%p_search text DEFAULT NULL::text)%'
     or d not like '%and (p_local_body_id is null or p.local_body_id = p_local_body_id)%' then
    raise exception '%', changed;
  end if;
  d := replace(d, 'p_search text DEFAULT NULL::text)', 'p_search text DEFAULT NULL::text, p_branch_id text DEFAULT NULL::text)');
  d := replace(d, 'and (p_local_body_id is null or p.local_body_id = p_local_body_id)',
               'and (p_local_body_id is null or p.local_body_id = p_local_body_id)' || cond);
  drop function public.voter_households;
  execute d;
end $mig$;

-- 6. Only signed-in people may call these --------------------------------------

do $grant$
declare f regprocedure;
begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and (p.proname like 'voter\_branch\_%' or p.proname in ('voter_list', 'voter_summary', 'voter_households'))
  loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated, service_role', f);
  end loop;
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private' and p.proname in ('house_link_part_ids', 'require_house_link', 'branch_fits_part',
      'house_prefix', 'house_facts', 'assign_branches', 'assign_branches_after_import')
  loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $grant$;

notify pgrst, 'reload schema';
