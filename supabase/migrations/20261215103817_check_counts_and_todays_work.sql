-- Duplicates are found once, when a roll is loaded, and kept as pairs; the
-- lists and the counts at every level only read them. Plus "Today's work":
-- what is left to do for someone who updates voters.

-- 1. Duplicate pairs ---------------------------------------------------------

-- Same name, relative and gender, however typed.
alter table public.voters add column dup_key text;

create function private.voter_dup_key(p_name text, p_relative text, p_gender text)
returns text
language sql immutable set search_path to ''
as $$
  select case when private.ml_norm(p_name) <> '' and private.ml_norm(p_relative) <> ''
    then md5(private.ml_norm(p_name) || '|' || private.ml_norm(p_relative) || '|' || coalesce(p_gender, '')) end
$$;

create or replace function private.voter_search_keys()
returns trigger
language plpgsql set search_path to ''
as $$
declare
  other text := private.lat_key(private.ml_latin(concat_ws(' ', new.relation_name_ml, new.house_name_ml, new.house_raw)));
begin
  new.name_en := private.ml_english(new.name_ml);
  new.name_key := private.lat_key(private.ml_latin(new.name_ml));
  new.name_skel := private.lat_skel(new.name_key);
  new.other_key := other;
  new.other_skel := private.lat_skel(other);
  new.dup_key := private.voter_dup_key(new.name_ml, new.relation_name_ml, new.gender);
  return new;
end $$;

update public.voters set dup_key = private.voter_dup_key(name_ml, relation_name_ml, gender) where dup_key is null;
create index voters_dup_key_idx on public.voters (dup_key) where dup_key is not null;

create table private.duplicate_pairs (
  a_id uuid not null references public.voters (id) on delete cascade,
  b_id uuid not null references public.voters (id) on delete cascade,
  why text not null check (why in ('epic', 'name')),
  k text not null,
  primary key (a_id, b_id, why)
);
create index duplicate_pairs_b_idx on private.duplicate_pairs (b_id);
alter table private.duplicate_pairs enable row level security;
revoke all on private.duplicate_pairs from public, anon, authenticated;

-- The voters of one booth against everyone loaded.
create function private.find_duplicates(p_part uuid)
returns void
language sql security definer set search_path to ''
as $$
  insert into private.duplicate_pairs (a_id, b_id, why, k)
  select least(x.id, y.id), greatest(x.id, y.id), 'epic', 'e:' || x.epic
  from public.voters x join public.voters y on y.epic = x.epic and y.id <> x.id
  where x.ac_part_id = p_part
  union
  select least(x.id, y.id), greatest(x.id, y.id), 'name', 'n:' || x.dup_key
  from public.voters x join public.voters y on y.dup_key = x.dup_key and y.id <> x.id
    and abs(coalesce(x.age, 0) - coalesce(y.age, 0)) <= 1
    and (x.epic is null or y.epic is null or x.epic <> y.epic)
  where x.ac_part_id = p_part and x.dup_key is not null
  on conflict do nothing
$$;

create function private.duplicates_after_import()
returns trigger
language plpgsql security definer set search_path to ''
as $$
begin
  perform private.find_duplicates(p.id)
  from public.ac_polling_parts p join public.assembly_constituencies a on a.id = p.ac_id
  where a.ac_number = new.ac_number and p.part_number = new.part_number;
  return new;
end $$;
create trigger roll_import_jobs_duplicates after update of status on public.roll_import_jobs
  for each row when (new.status = 'done' and old.status is distinct from 'done') execute function private.duplicates_after_import();

select private.find_duplicates(p.id) from public.ac_polling_parts p
where exists (select 1 from public.voters v where v.ac_part_id = p.id);

-- The groups a person may see: every entry shown is in their own area. For a
-- local body, the groups with at least one entry in it, so someone who is also
-- on the roll of the next panchayat is not missed.
create function private.visible_duplicates(p_local_body_id uuid default null)
returns table (k text, why text, one_house boolean, first_pos bigint, voter_id uuid)
language sql stable security definer set search_path to ''
as $$
  with scope as materialized (
    select private.voter_full_part_ids() as full_parts, private.voter_branch_ids() as branches, private.voter_open_part_ids() as open_parts
  ), ok as materialized (
    select v.id, v.ac_part_id, v.serial_no, v.house_no
    from public.voters v, scope s
    where v.id in (select a_id from private.duplicate_pairs union select b_id from private.duplicate_pairs)
      and (v.ac_part_id = any (s.full_parts) or v.branch_id = any (s.branches)
        or (v.branch_id is null and v.ac_part_id = any (s.open_parts)))
  ), pairs as (
    select d.* from private.duplicate_pairs d
    where exists (select 1 from ok where ok.id = d.a_id) and exists (select 1 from ok where ok.id = d.b_id)
  ), members as (
    select pairs.k, pairs.why, pairs.a_id as vid from pairs
    union
    select pairs.k, pairs.why, pairs.b_id from pairs
  ), m as (
    select members.*, ok.house_no, p.local_body_id, p.part_number::bigint * 100000 + ok.serial_no as pos
    from members join ok on ok.id = members.vid join public.ac_polling_parts p on p.id = ok.ac_part_id
  ), g as (
    select m.k, m.why,
           count(distinct nullif(coalesce(m.house_no, ''), '')) = 1 and count(*) = count(nullif(coalesce(m.house_no, ''), '')) as one_house,
           min(m.pos) as first_pos
    from m group by m.k, m.why
    having p_local_body_id is null or bool_or(m.local_body_id = p_local_body_id)
  )
  select g.k, g.why, g.one_house, g.first_pos, m.vid from g join m using (k, why)
$$;

create or replace function public.voter_duplicates(p_local_body_id uuid default null::uuid)
returns table (group_no integer, reason text, same_house boolean, id uuid, ac_part_id uuid, part_number integer, serial_no integer,
               epic text, name_ml text, name_en text, relation_type text, relation_name_ml text, house_raw text, age integer, gender text)
language plpgsql security definer set search_path to ''
as $$
declare n int;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  select dense_rank() over (order by case d.why when 'epic' then 0 else 1 end, d.one_house desc, d.first_pos, d.k)::int,
         d.why, d.one_house, v.id, v.ac_part_id, p.part_number, v.serial_no, v.epic, v.name_ml, v.name_en,
         v.relation_type, v.relation_name_ml, v.house_raw, v.age, v.gender
  from private.visible_duplicates(p_local_body_id) d
  join public.voters v on v.id = d.voter_id
  join public.ac_polling_parts p on p.id = v.ac_part_id
  order by 1, p.part_number, v.serial_no;
  get diagnostics n = row_count;
  insert into public.voter_access_log (action, local_body_id, filters, row_count)
  values ('duplicates', p_local_body_id, '{}'::jsonb, n);
end $$;

-- 2. Counts for every level ---------------------------------------------------

-- Groups nobody has decided on yet.
create function private.open_duplicates()
returns table (k text, why text, voter_ids uuid[], parts uuid[], branches text[])
language sql stable security definer set search_path to ''
as $$
  with g as (
    select d.k, d.why, array_agg(v.id) as ids, array_agg(distinct v.ac_part_id) as parts,
           coalesce(array_agg(distinct v.branch_id) filter (where v.branch_id is not null), '{}') as branches,
           array_agg(private.voter_key(v.ac_part_id, v.epic, v.serial_no)) as keys
    from private.visible_duplicates() d join public.voters v on v.id = d.voter_id
    group by d.k, d.why
  )
  select g.k, g.why, g.ids, g.parts, g.branches from g
  where not exists (select 1 from public.voter_duplicate_checks c where c.undone_at is null and c.keys @> g.keys)
$$;

-- Numbers only. p: booths, b: branches, n: how many. A group over two booths
-- is one line with both, so it is counted once in the area above them.
create function public.voter_check_counts()
returns jsonb
language plpgsql stable security definer set search_path to ''
as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return jsonb_build_object(
    'dups', (select coalesce(jsonb_agg(jsonb_build_object('p', x.parts, 'b', x.branches, 'n', x.n)), '[]'::jsonb)
             from (select d.parts, d.branches, count(*) as n from private.open_duplicates() d group by d.parts, d.branches) x),
    'flags', (select coalesce(jsonb_agg(jsonb_build_object('p', array[x.ac_part_id], 'b', array_remove(array[x.branch], null), 'n', x.n)), '[]'::jsonb)
              from (
                select f.ac_part_id, coalesce(v.branch_id, f.branch_id) as branch, count(*) as n
                from public.voter_flags f
                left join lateral (select v.branch_id from public.voters v where v.ac_part_id = f.ac_part_id and v.epic = f.epic limit 1) v on true
                where f.stage in ('suspected', 'checked', 'filed') and private.flag_visible(f.id)
                group by 1, 2) x));
end $$;

-- 3. Today's work ---------------------------------------------------------------

create function public.voter_today()
returns jsonb
language plpgsql security definer set search_path to ''
as $$
declare
  full_parts uuid[] := private.voter_full_part_ids();
  mine text[] := private.voter_branch_ids('{branch,local}');
  v_today date := (now() at time zone 'Asia/Kolkata')::date;
  out jsonb;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  -- Only for those who update voters. The State office has its own view.
  if private.is_state_office() or (full_parts = '{}' and mine = '{}') then return null; end if;

  with v as materialized (
    select x.id, x.household_id, x.ac_part_id, x.serial_no, x.name_ml, x.age, x.branch_id,
           f.voter_id is not null as done, coalesce('follow_up' = any (f.needs), false) as again
    from public.voters x left join public.voter_field_notes f on f.voter_id = x.id
    where x.ac_part_id = any (full_parts) or x.branch_id = any (mine)
  ), h as materialized (
    select v.household_id as id, min(v.ac_part_id::text)::uuid as part, min(v.serial_no) as pos, count(*) as members,
           count(*) filter (where not v.done) as todo, bool_or(v.again) as again,
           array_to_string((array_agg(v.name_ml order by v.age desc nulls last, v.serial_no))[1:3], ', ') as names
    from v where v.household_id is not null group by v.household_id
  ), maybe as materialized (
    select x.household_id as id, count(*) as n
    from public.household_people x join public.households hh on hh.id = x.household_id
    join public.voters mv on mv.ac_part_id = hh.ac_part_id and mv.epic = x.maybe_epic
    where x.maybe_epic is not null and (hh.ac_part_id = any (full_parts) or mv.branch_id = any (mine))
    group by x.household_id
  ), lists as (
    -- A family somebody has started comes first, then by the order of the roll.
    select 'visit' as list, h.id, h.part, h.members, h.todo, h.names,
           row_number() over (order by (h.todo < h.members) desc, p.part_number, h.pos) as rn
    from h join public.ac_polling_parts p on p.id = h.part where h.todo > 0
    union all
    select 'again', h.id, h.part, h.members, h.todo, h.names, row_number() over (order by p.part_number, h.pos)
    from h join public.ac_polling_parts p on p.id = h.part where h.again
    union all
    select 'match', hh.id, hh.ac_part_id, coalesce(h.members, 0), coalesce(h.todo, 0), coalesce(h.names, ''), row_number() over (order by hh.id)
    from maybe join public.households hh on hh.id = maybe.id left join h on h.id = hh.id
  )
  select jsonb_build_object(
    'families', (select count(*) from h),
    'visit', (select count(*) from h where h.todo > 0),
    'again', (select count(*) from h where h.again),
    'match', (select count(*) from maybe),
    'dups', (select count(*) from private.open_duplicates() d where not exists (
               select 1 from unnest(d.voter_ids) i join public.voters x on x.id = i
               where not (x.ac_part_id = any (full_parts) or coalesce(x.branch_id = any (mine), false)))),
    'flags', (select count(*) from public.voter_flags f
              left join lateral (select x.branch_id from public.voters x where x.ac_part_id = f.ac_part_id and x.epic = f.epic limit 1) b on true
              where f.stage = 'suspected' and (f.ac_part_id = any (full_parts) or coalesce(b.branch_id, f.branch_id) = any (mine))),
    'events', (select coalesce(jsonb_object_agg(e.kind, e.n), '{}'::jsonb) from (
                 select e.kind, count(*) as n from private.life_events(v_today, v_today + 7) e
                 where e.kind <> 'death' and (e.ac_part_id = any (full_parts) or e.branch_id = any (mine)) group by e.kind) e),
    'events_today', (select count(*) from private.life_events(v_today, v_today) e
                     where e.kind <> 'death' and (e.ac_part_id = any (full_parts) or e.branch_id = any (mine))),
    'done_by_me', (select count(*) from public.voter_field_notes f
                   where f.updated_by = auth.uid() and (f.updated_at at time zone 'Asia/Kolkata')::date = v_today),
    'houses', (select coalesce(jsonb_agg(jsonb_build_object('list', l.list, 'id', l.id, 'label', hh.label_ml, 'part_id', l.part,
                 'part_number', p.part_number, 'members', l.members, 'todo', l.todo, 'names', l.names) order by l.list, l.rn), '[]'::jsonb)
               from lists l join public.households hh on hh.id = l.id join public.ac_polling_parts p on p.id = l.part
               where l.rn <= 30))
  into out;
  insert into public.voter_access_log (action, row_count) values ('today', jsonb_array_length(out -> 'houses'));
  return out;
end $$;

do $$
declare f text;
begin
  foreach f in array array['private.voter_dup_key(text,text,text)', 'private.find_duplicates(uuid)', 'private.duplicates_after_import()',
                           'private.visible_duplicates(uuid)', 'private.open_duplicates()'] loop
    execute 'revoke all on function ' || f || ' from public';
  end loop;
  foreach f in array array['public.voter_check_counts()', 'public.voter_today()'] loop
    execute 'revoke all on function ' || f || ' from public, anon';
    execute 'grant execute on function ' || f || ' to authenticated, service_role';
  end loop;
end $$;
