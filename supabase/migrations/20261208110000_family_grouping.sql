-- Families (households) that the area's voter admin can fix by hand.
--
-- The roll has no family field, so families start as a guess. This adds:
-- 1. A better guess: two guessed families are joined when one person is
--    named on the roll as the other's father, mother, husband or wife and
--    their house names match (spelling differences ignored).
-- 2. Hand grouping by the area admin: move people between families, start a
--    new family, rename it, and mark it as checked. A family someone has
--    edited or checked is "ours" (is_guess = false) and is never regrouped
--    automatically. Its members are pinned by voter ID (EPIC), so a newer
--    roll keeps them together.
-- 3. Suggestions for a family: people elsewhere in the booth who are named
--    as a member's relative, or whose house name matches.
-- Every change goes through the functions below and is written to
-- voter_access_log.

-- 1. Columns and pins --------------------------------------------------------

alter table public.households
  add column if not exists checked_by uuid references auth.users (id) on delete set null,
  add column if not exists checked_at timestamptz;

create table if not exists public.household_pins (
  ac_part_id uuid not null references public.ac_polling_parts (id) on delete cascade,
  epic text not null,
  household_id uuid not null references public.households (id) on delete cascade,
  primary key (ac_part_id, epic)
);
create index if not exists household_pins_household_id_idx on public.household_pins (household_id);
create index if not exists households_checked_by_idx on public.households (checked_by);
alter table public.household_pins enable row level security;  -- functions only

-- 2. Matching keys -----------------------------------------------------------

-- A person's name without initials and spelling noise: "അബ്ദുല്‍ മജീദ് കെവി"
-- and "അബ്ദുല്‍ മജീദ്" give the same key.
create or replace function private.person_key(t text)
returns text language sql immutable parallel safe set search_path = '' as $$
  select coalesce(nullif(string_agg(w, '' order by i) filter (where char_length(w) > 2), ''),
                  string_agg(w, '' order by i), '')
  from unnest(regexp_split_to_array(trim(regexp_replace(
         translate(private.ml_norm(t), '്ുി', ''),
         '[[:space:][:punct:][:digit:]A-Za-z]+', ' ', 'g')), '\s+')) with ordinality as x(w, i)
$$;

-- The start of a house name without numbers, "house", "veedu" and spelling
-- noise: "0/343 ഓടത്തുവളപ്പില്‍" and "ഓടത്ത് വളപ്പിൽ" give the same stem.
create or replace function private.house_stem(t text)
returns text language sql immutable parallel safe set search_path = '' as $$
  select left(translate(regexp_replace(
           replace(replace(replace(replace(replace(private.ml_norm(t),
             'ഹൗസ്', ''), 'ഹൌസ്', ''), 'വീട്ടിൽ', ''), 'വീട്', ''), 'house', ''),
           '[[:space:][:punct:][:digit:]A-Za-z]+', '', 'g'), '്ുി', ''), 5)
$$;

-- 3. Better automatic guess --------------------------------------------------

-- Joins guessed families in the given booths whose members are named as each
-- other's relatives at a matching house. Families someone has checked are
-- left alone. Returns how many families were joined into others.
create or replace function private.regroup_guess_households(p_parts uuid[])
returns int language plpgsql security definer set search_path = '' as $$
declare
  n_changed int;
  n_joined int;
begin
  drop table if exists pg_temp._k;
  create temporary table _k on commit drop as
  select v.id, v.ac_part_id, v.household_id,
         private.person_key(v.name_ml) as nk,
         private.person_key(v.relation_name_ml) as rk,
         private.house_stem(v.house_raw) as hs
  from public.voters v
  join public.households h on h.id = v.household_id and h.is_guess
  where v.ac_part_id = any (p_parts);

  drop table if exists pg_temp._e;
  create temporary table _e on commit drop as
  select distinct a.household_id as a, b.household_id as b
  from _k a join _k b
    on b.ac_part_id = a.ac_part_id and b.household_id <> a.household_id
   and b.nk = a.rk and char_length(a.rk) >= 3
   and b.hs = a.hs and char_length(a.hs) >= 4;
  insert into _e select b, a from _e;

  -- Every family takes the smallest id among the families it is linked to.
  drop table if exists pg_temp._m;
  create temporary table _m on commit drop as
  select distinct household_id as hid, household_id as root from _k;
  loop
    update _m m set root = s.r
    from (select e.a, min(m2.root::text)::uuid as r from _e e join _m m2 on m2.hid = e.b group by e.a) s
    where s.a = m.hid and s.r::text < m.root::text;
    get diagnostics n_changed = row_count;
    exit when n_changed = 0;
  end loop;

  update public.voters v set household_id = m.root
  from _m m where m.hid = v.household_id and m.root <> m.hid;

  delete from public.households h
  using _m m where m.hid = h.id and m.root <> m.hid
    and not exists (select 1 from public.voters v where v.household_id = h.id);
  get diagnostics n_joined = row_count;
  return n_joined;
end $$;
revoke execute on function private.regroup_guess_households(uuid[]) from public, anon, authenticated;

-- 4. Helpers for hand grouping ---------------------------------------------

-- The booth of these voters. Refuses voters outside the caller's area or
-- from more than one booth.
create or replace function private.family_part(p_voter_ids uuid[])
returns uuid language plpgsql stable security definer set search_path = '' as $$
declare
  v_parts uuid[];
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if coalesce(array_length(p_voter_ids, 1), 0) = 0 then
    raise exception 'Choose at least one person.' using errcode = 'P0001';
  end if;
  select array_agg(distinct v.ac_part_id) into v_parts from public.voters v where v.id = any (p_voter_ids);
  if v_parts is null or (select count(*) from public.voters v where v.id = any (p_voter_ids)) <> cardinality(array(select distinct unnest(p_voter_ids))) then
    raise exception 'Some of these voters were not found.' using errcode = 'P0001';
  end if;
  if cardinality(v_parts) > 1 then
    raise exception 'A family can only have voters from one booth.' using errcode = 'P0001';
  end if;
  if not (v_parts[1] = any (private.voter_part_ids())) then
    raise exception 'You can only change families in your own area.' using errcode = '42501';
  end if;
  return v_parts[1];
end $$;

-- Marks a family as ours and pins its members by voter ID.
create or replace function private.family_mark_ours(p_household_id uuid)
returns void language sql security definer set search_path = '' as $$
  update public.households set is_guess = false, checked_by = auth.uid(), checked_at = now()
  where id = p_household_id;
  insert into public.household_pins (ac_part_id, epic, household_id)
  select v.ac_part_id, v.epic, v.household_id from public.voters v
  where v.household_id = p_household_id and v.epic is not null
  on conflict (ac_part_id, epic) do update set household_id = excluded.household_id;
$$;

-- Removes families in a booth that nobody belongs to any more.
create or replace function private.family_drop_empty(p_part uuid)
returns void language sql security definer set search_path = '' as $$
  delete from public.households h
  where h.ac_part_id = p_part
    and not exists (select 1 from public.voters v where v.household_id = h.id);
$$;

revoke execute on function private.family_part(uuid[]), private.family_mark_ours(uuid),
  private.family_drop_empty(uuid) from public, anon, authenticated;

-- 5. Hand grouping -----------------------------------------------------------

-- Moves people into an existing family of the same booth.
create or replace function public.voter_family_move(p_voter_ids uuid[], p_household_id uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_part uuid := private.family_part(p_voter_ids);
begin
  if not exists (select 1 from public.households h where h.id = p_household_id and h.ac_part_id = v_part) then
    raise exception 'That family is in a different booth.' using errcode = 'P0001';
  end if;
  update public.voters set household_id = p_household_id where id = any (p_voter_ids);
  perform private.family_mark_ours(p_household_id);
  perform private.family_drop_empty(v_part);
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values ('family_move', v_part, jsonb_build_object('household', p_household_id), cardinality(p_voter_ids));
  return p_household_id;
end $$;

-- Starts a new family with these people. The name defaults to the first
-- person's house on the roll.
create or replace function public.voter_family_new(p_voter_ids uuid[], p_label text default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_part uuid := private.family_part(p_voter_ids);
  v_label text := nullif(trim(coalesce(p_label, '')), '');
  v_id uuid;
begin
  if v_label is null then
    select coalesce(nullif(trim(v.house_raw), ''), v.name_ml) into v_label
    from public.voters v where v.id = any (p_voter_ids) order by v.serial_no limit 1;
  end if;
  insert into public.households (ac_part_id, house_key, label_ml, house_no, is_guess)
  values (v_part, 'ours|' || gen_random_uuid(), left(v_label, 120), null, false)
  returning id into v_id;
  update public.voters set household_id = v_id where id = any (p_voter_ids);
  perform private.family_mark_ours(v_id);
  perform private.family_drop_empty(v_part);
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values ('family_new', v_part, jsonb_build_object('household', v_id), cardinality(p_voter_ids));
  return v_id;
end $$;

-- Renames a family and/or marks it as checked.
create or replace function public.voter_family_update(p_household_id uuid, p_label text default null, p_checked boolean default true)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_part uuid;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  select h.ac_part_id into v_part from public.households h where h.id = p_household_id;
  if v_part is null or not (v_part = any (private.voter_part_ids())) then
    raise exception 'You can only change families in your own area.' using errcode = '42501';
  end if;
  if nullif(trim(coalesce(p_label, '')), '') is not null then
    update public.households set label_ml = left(trim(p_label), 120) where id = p_household_id;
  end if;
  if coalesce(p_checked, true) then
    perform private.family_mark_ours(p_household_id);
  end if;
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values ('family_update', v_part, jsonb_strip_nulls(jsonb_build_object('household', p_household_id, 'label', p_label)), 1);
end $$;

-- People in the same booth who may belong to this family: named as a
-- member's relative (or naming a member as theirs), or living at a house
-- with the same name. Relatives first.
create or replace function public.voter_family_suggestions(p_household_id uuid)
returns table (
  id uuid, serial_no int, name_ml text, relation_type text, relation_name_ml text, house_raw text,
  age int, gender text, household_id uuid, household_label text, household_members bigint,
  household_is_guess boolean, reason text
) language plpgsql security definer set search_path = '' as $$
declare
  v_part uuid;
  n int;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  select h.ac_part_id into v_part from public.households h where h.id = p_household_id;
  if v_part is null or not (v_part = any (private.voter_part_ids())) then
    raise exception 'You can only see families in your own area.' using errcode = '42501';
  end if;
  return query
  with m as (
    select private.person_key(v.name_ml) as nk, private.person_key(v.relation_name_ml) as rk,
           private.house_stem(v.house_raw) as hs
    from public.voters v where v.household_id = p_household_id
  ), c as (
    select v.*, private.person_key(v.name_ml) as nk, private.person_key(v.relation_name_ml) as rk,
           private.house_stem(v.house_raw) as hs
    from public.voters v
    where v.ac_part_id = v_part and v.household_id is distinct from p_household_id
  ), scored as (
    select c.*,
      case
        when exists (select 1 from m where char_length(m.nk) >= 3 and (m.nk = c.rk or m.rk = c.nk)) then 'relative'
        when exists (select 1 from m where char_length(m.hs) >= 4 and m.hs = c.hs) then 'house'
      end as why,
      exists (select 1 from m where char_length(m.hs) >= 4 and m.hs = c.hs) as same_house
    from c
  )
  select s.id, s.serial_no, s.name_ml, s.relation_type, s.relation_name_ml, s.house_raw, s.age, s.gender,
         s.household_id, h.label_ml,
         (select count(*) from public.voters x where x.household_id = s.household_id),
         h.is_guess, s.why
  from scored s left join public.households h on h.id = s.household_id
  where s.why is not null
  order by (s.why = 'relative') desc, s.same_house desc, s.serial_no
  limit 40;
  get diagnostics n = row_count;
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values ('family_suggestions', v_part, jsonb_build_object('household', p_household_id), n);
end $$;

revoke execute on function public.voter_family_move(uuid[], uuid), public.voter_family_new(uuid[], text),
  public.voter_family_update(uuid, text, boolean), public.voter_family_suggestions(uuid) from public, anon;
grant execute on function public.voter_family_move(uuid[], uuid), public.voter_family_new(uuid[], text),
  public.voter_family_update(uuid, text, boolean), public.voter_family_suggestions(uuid) to authenticated;

-- 6. Families list: who checked it and the first few names -------------------

drop function if exists public.voter_households(uuid, uuid, text);

create function public.voter_households(
  p_part_id uuid default null,
  p_local_body_id uuid default null,
  p_search text default null
) returns table (
  id uuid, ac_part_id uuid, part_number int, label_ml text, house_no text, is_guess boolean,
  members bigint, men bigint, women bigint, first_time bigint, oldest int,
  updated bigint, with_us bigint, undecided bigint, against bigint, follow_up bigint,
  member_names text, checked_by_name text, checked_at timestamptz
) language plpgsql security definer set search_path = '' as $$
declare
  parts uuid[] := private.voter_part_ids();
  q text := nullif(private.ml_norm(p_search), '');
  lq text := case when p_search ~ '[A-Za-z]' then nullif(private.lat_key(p_search), '') end;
  n int;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  select h.id, h.ac_part_id, p.part_number, h.label_ml, h.house_no, h.is_guess,
         count(v.id), count(v.id) filter (where v.gender = 'male'),
         count(v.id) filter (where v.gender = 'female'),
         count(v.id) filter (where v.age <= 21), max(v.age),
         count(f.voter_id),
         count(f.voter_id) filter (where f.leaning in ('supporter', 'leaning_us')),
         count(f.voter_id) filter (where f.leaning = 'undecided'),
         count(f.voter_id) filter (where f.leaning in ('leaning_away', 'opposed')),
         count(f.voter_id) filter (where 'follow_up' = any (f.needs)),
         array_to_string((array_agg(v.name_ml order by v.age desc nulls last, v.serial_no))[1:4], ', '),
         (select m.full_name from public.members m where m.user_id = h.checked_by),
         h.checked_at
  from public.households h
  join public.ac_polling_parts p on p.id = h.ac_part_id
  join public.voters v on v.household_id = h.id
  left join public.voter_field_notes f on f.voter_id = v.id
  where h.ac_part_id = any (parts)
    and (p_part_id is null or h.ac_part_id = p_part_id)
    and (p_local_body_id is null or p.local_body_id = p_local_body_id)
    and (p_part_id is not null or p_local_body_id is not null)
    and (q is null or private.ml_norm(h.label_ml) like '%' || q || '%'
         or exists (select 1 from public.voters x where x.household_id = h.id
                    and private.ml_norm(x.name_ml) like '%' || q || '%')
         or (lq is not null and (h.label_key like '%' || lq || '%'
             or exists (select 1 from public.voters x where x.household_id = h.id
                        and x.name_key like '%' || lq || '%'))))
  group by h.id, p.part_number
  order by p.part_number, min(v.serial_no);
  get diagnostics n = row_count;
  insert into public.voter_access_log (action, ac_part_id, local_body_id, filters, row_count)
  values ('households', p_part_id, p_local_body_id, jsonb_strip_nulls(jsonb_build_object('search', p_search)), n);
end $$;

revoke execute on function public.voter_households(uuid, uuid, text) from public, anon;
grant execute on function public.voter_households(uuid, uuid, text) to authenticated;

-- 7. Keep our families when a booth's roll is loaded again --------------------

do $$
declare
  d text := pg_get_functiondef('public.import_roll(uuid, jsonb)'::regprocedure);
  anchor text := '  get diagnostics n_voters = row_count;';
begin
  if position('household_pins' in d) = 0 then
    if position(anchor in d) = 0 then
      raise exception 'import_roll has changed; update this migration.';
    end if;
    d := replace(d, anchor, anchor || '

  -- Families checked by us: put their members back by voter ID, regroup
  -- the guessed ones, and drop families nobody belongs to.
  update public.voters v set household_id = pin.household_id
  from public.household_pins pin
  where v.ac_part_id = v_part_id and pin.ac_part_id = v_part_id and pin.epic = v.epic;
  perform private.regroup_guess_households(array[v_part_id]);
  delete from public.households h where h.ac_part_id = v_part_id
    and not exists (select 1 from public.voters x where x.household_id = h.id);');
    execute d;
  end if;
end $$;

-- 8. Regroup what is loaded now ----------------------------------------------

select private.regroup_guess_households(array(select id from public.ac_polling_parts));
