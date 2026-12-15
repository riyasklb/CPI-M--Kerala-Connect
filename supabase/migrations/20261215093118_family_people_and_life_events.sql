-- Family members who are not on the roll (children, adults not enrolled, new
-- residents), and life events with their dates and places. Both stay when a
-- newer roll is loaded. Someone added by hand who later comes on the roll is
-- suggested as the same person; a worker confirms, so nobody is there twice.

-- 1. Life events on voters -------------------------------------------------

alter table public.voter_field_notes
  add column status_on date,
  add column status_place text check (char_length(status_place) <= 120),
  add column vote_plan text check (vote_plan in ('coming', 'not_coming', 'not_sure')),
  add column born_on date,
  add column wedding_on date;
alter table public.voter_field_notes drop constraint voter_field_notes_status_check;
alter table public.voter_field_notes add constraint voter_field_notes_status_check
  check (status in ('abroad', 'away', 'shifted', 'married', 'died', 'duplicate'));

-- 2. People not on the roll ------------------------------------------------

-- The branch of a family that has no voters (others follow their voters).
alter table public.households add column branch_id text references public.units (id) on delete set null;
create index households_branch_idx on public.households (branch_id) where branch_id is not null;

create table public.household_people (
  id uuid primary key default gen_random_uuid(),
  -- Restrict: what a family told us must never vanish with a regrouping.
  household_id uuid not null references public.households (id) on delete restrict,
  name text not null check (char_length(name) between 1 and 120),
  gender text check (gender in ('male', 'female', 'third_gender')),
  born_on date,
  born_year int check (born_year between 1890 and 2200),
  relation text check (relation in ('son', 'daughter', 'husband', 'wife', 'father', 'mother', 'brother', 'sister',
                                    'son_in_law', 'daughter_in_law', 'grandchild', 'other')),
  relative_epic text,
  relative_name text,
  study_work text check (char_length(study_work) <= 120),
  phone text check (phone ~ '^[6-9][0-9]{9}$'),
  epic text,
  vote_place text check (vote_place in ('not_enrolled', 'elsewhere')),
  status text check (status in ('abroad', 'away', 'shifted', 'married', 'died')),
  status_on date,
  status_place text check (char_length(status_place) <= 120),
  wedding_on date,
  note text not null default '' check (char_length(note) <= 500),
  family_agreed boolean not null check (family_agreed),
  -- A voter on the roll who may be this person, and ones said not to be.
  maybe_epic text,
  not_epics text[] not null default '{}',
  created_by uuid default auth.uid() references auth.users (id),
  created_at timestamptz not null default now(),
  updated_by uuid default auth.uid() references auth.users (id),
  updated_at timestamptz not null default now()
);
create index household_people_household_idx on public.household_people (household_id);
create index household_people_created_by_idx on public.household_people (created_by);
create index household_people_updated_by_idx on public.household_people (updated_by);

-- Read and written only through the functions below.
alter table public.household_people enable row level security;
revoke all on public.household_people from anon, authenticated;

-- 3. Who may see and change a family, also one with no voters --------------

create or replace function private.family_visible(p_family uuid)
returns boolean
language sql stable security definer set search_path to ''
as $$
  select exists (select 1 from public.voters v where v.household_id = p_family and (
    v.ac_part_id = any (array(select unnest(private.voter_full_part_ids())))
    or v.branch_id = any (array(select unnest(private.voter_branch_ids())))
    or (v.branch_id is null and v.ac_part_id = any (array(select unnest(private.voter_open_part_ids()))))))
  or exists (select 1 from public.households h where h.id = p_family
    and not exists (select 1 from public.voters v where v.household_id = h.id)
    and (h.ac_part_id = any (array(select unnest(private.voter_full_part_ids())))
      or h.branch_id = any (array(select unnest(private.voter_branch_ids())))
      or (h.branch_id is null and h.ac_part_id = any (array(select unnest(private.voter_open_part_ids()))))))
$$;

create or replace function private.family_change(p_family uuid)
returns uuid
language plpgsql stable security definer set search_path to ''
as $$
declare v_part uuid := private.family_area(p_family);
begin
  perform private.require_voter_change(array(select v.id from public.voters v where v.household_id = p_family));
  if exists (
    select 1 from public.households h where h.id = p_family
      and not exists (select 1 from public.voters v where v.household_id = h.id)
      and not (h.ac_part_id = any (array(select unnest(private.voter_full_part_ids())))
        or coalesce(h.branch_id = any (array(select unnest(private.voter_branch_ids('{branch,local}')))), false)
        or (h.branch_id is null and exists (select 1 from public.units u where u.level = 'local'
              and u.id = any (array(select unnest(private.my_secretary_unit_ids()))))))
  ) then
    raise exception 'Only the branch or local secretary, or a voter admin, can change this family.' using errcode = '42501';
  end if;
  return v_part;
end $$;

-- A family stays while anybody is in it, on the roll or not.
create or replace function private.family_drop_empty(p_part uuid)
returns void
language sql security definer set search_path to ''
as $$
  delete from public.households h
  where h.ac_part_id = p_part
    and not exists (select 1 from public.voters v where v.household_id = h.id)
    and not exists (select 1 from public.household_people x where x.household_id = h.id);
$$;

-- When the last voter of a family moves, the people added by hand go along.
create function private.people_follow(p_old uuid[], p_new uuid)
returns void
language sql security definer set search_path to ''
as $$
  update public.household_people x set household_id = p_new
  where x.household_id = any (p_old) and x.household_id <> p_new
    and not exists (select 1 from public.voters v where v.household_id = x.household_id);
$$;

-- 4. Is someone added by hand now on the roll? ------------------------------

-- Two names, Malayalam or English: every longer word of the shorter name
-- has a match in the other, a letter or so apart.
create function private.same_name(a text, b text)
returns boolean
language sql immutable set search_path to ''
as $$
  with k as (
    select array(select w from regexp_split_to_table(private.lat_key(private.ml_latin(a)), ' ') w where char_length(w) >= 3) as x,
           array(select w from regexp_split_to_table(private.lat_key(private.ml_latin(b)), ' ') w where char_length(w) >= 3) as y
  ), o as (
    select case when cardinality(x) <= cardinality(y) then x else y end as few,
           case when cardinality(x) <= cardinality(y) then y else x end as many from k
  )
  select cardinality(few) > 0 and not exists (
    select 1 from unnest(few) f where not exists (
      select 1 from unnest(many) m
      where extensions.levenshtein(f, m) <= case when least(char_length(f), char_length(m)) >= 6 then 2
                                                 when least(char_length(f), char_length(m)) >= 4 then 1 else 0 end))
  from o
$$;

create function private.match_people(p_part uuid)
returns integer
language plpgsql security definer set search_path to ''
as $$
declare n int;
begin
  update public.household_people x set maybe_epic = (
    select v.epic from public.voters v
    where v.ac_part_id = p_part and v.epic is not null and not (v.epic = any (x.not_epics))
      and (v.epic = x.epic
        or ((x.gender is null or v.gender is null or v.gender = x.gender)
          and (x.born_year is null or v.age is null
               or abs(v.age - (extract(year from now())::int - x.born_year)) <= 2)
          and private.same_name(x.name, v.name_ml)
          and (v.household_id = x.household_id
            or private.same_name(x.relative_name, v.relation_name_ml)
            or exists (select 1 from public.voters f where f.household_id = x.household_id
                         and private.same_name(f.name_ml, v.relation_name_ml)))))
    order by (v.epic = x.epic) desc nulls last, (v.household_id = x.household_id) desc, v.serial_no
    limit 1)
  from public.households h
  where h.id = x.household_id and h.ac_part_id = p_part and x.status is distinct from 'died';
  select count(*) into n from public.household_people x join public.households h on h.id = x.household_id
  where h.ac_part_id = p_part and x.maybe_epic is not null;
  return n;
end $$;

revoke all on function private.people_follow(uuid[], uuid) from public;
revoke all on function private.same_name(text, text) from public;
revoke all on function private.match_people(uuid) from public;

-- 5. Saving people ----------------------------------------------------------

create function private.person_put(p_id uuid, p_household_id uuid, p jsonb)
returns uuid
language plpgsql security definer set search_path to ''
as $$
declare
  r public.household_people;
  v_part uuid;
  v_today date := (now() at time zone 'Asia/Kolkata')::date;
  v_age int;
begin
  select h.ac_part_id into v_part from public.households h where h.id = p_household_id;
  r.name := nullif(trim(regexp_replace(coalesce(p ->> 'name', ''), '\s+', ' ', 'g')), '');
  if r.name is null then raise exception 'Enter the name.' using errcode = 'P0001'; end if;
  if p_id is null and coalesce((p ->> 'agreed')::boolean, false) is not true then
    raise exception 'Ask the family first, then tick that they agreed.' using errcode = 'P0001';
  end if;
  r.gender := nullif(p ->> 'gender', '');
  r.born_on := nullif(p ->> 'born_on', '')::date;
  r.born_year := coalesce(extract(year from r.born_on)::int, nullif(p ->> 'born_year', '')::int);
  if r.born_on > v_today or r.born_year > extract(year from v_today) then
    raise exception 'The date of birth is in the future.' using errcode = 'P0001';
  end if;
  if r.born_year is null then raise exception 'Enter the date of birth or the age.' using errcode = 'P0001'; end if;
  v_age := coalesce(extract(year from age(v_today, r.born_on))::int, extract(year from v_today)::int - r.born_year);
  r.phone := nullif(regexp_replace(coalesce(p ->> 'phone', ''), '[^0-9]', '', 'g'), '');
  if length(r.phone) = 12 and left(r.phone, 2) = '91' then r.phone := substr(r.phone, 3); end if;
  if r.phone !~ '^[6-9][0-9]{9}$' then
    raise exception 'Enter a 10-digit mobile number.' using errcode = 'P0001';
  end if;
  r.status := nullif(p ->> 'status', '');
  r.status_on := case when r.status is not null then nullif(p ->> 'status_on', '')::date end;
  if r.status_on > v_today then raise exception 'That date is in the future.' using errcode = 'P0001'; end if;
  r.status_place := case when r.status <> 'died' then left(nullif(trim(coalesce(p ->> 'status_place', '')), ''), 120) end;
  r.wedding_on := nullif(p ->> 'wedding_on', '')::date;
  -- Voting and marriage are not noted for a child.
  if v_age < 18 then
    r.wedding_on := null;
    if r.status = 'married' then raise exception 'This person is under 18.' using errcode = 'P0001'; end if;
  else
    r.vote_place := nullif(p ->> 'vote_place', '');
    r.epic := nullif(upper(regexp_replace(coalesce(p ->> 'epic', ''), '\s', '', 'g')), '');
    if r.epic !~ '^[A-Z0-9/]{6,20}$' then raise exception 'Check the voter ID.' using errcode = 'P0001'; end if;
  end if;
  r.relation := nullif(p ->> 'relation', '');
  if r.relation is not null then
    select v.epic, v.name_ml into r.relative_epic, r.relative_name from public.voters v
    where v.household_id = p_household_id and v.id = nullif(p ->> 'relative_id', '')::uuid;
  end if;

  if p_id is null then
    insert into public.household_people (household_id, name, gender, born_on, born_year, relation, relative_epic,
      relative_name, study_work, phone, epic, vote_place, status, status_on, status_place, wedding_on, note, family_agreed)
    values (p_household_id, left(r.name, 120), r.gender, r.born_on, r.born_year, r.relation, r.relative_epic,
      r.relative_name, left(nullif(trim(coalesce(p ->> 'study_work', '')), ''), 120), r.phone, r.epic, r.vote_place,
      r.status, r.status_on, r.status_place, r.wedding_on, left(trim(coalesce(p ->> 'note', '')), 500), true)
    returning id into p_id;
  else
    update public.household_people x set name = left(r.name, 120), gender = r.gender, born_on = r.born_on,
      born_year = r.born_year, relation = r.relation, relative_epic = r.relative_epic, relative_name = r.relative_name,
      study_work = left(nullif(trim(coalesce(p ->> 'study_work', '')), ''), 120), phone = r.phone, epic = r.epic,
      vote_place = r.vote_place, status = r.status, status_on = r.status_on, status_place = r.status_place,
      wedding_on = r.wedding_on, note = left(trim(coalesce(p ->> 'note', '')), 500),
      maybe_epic = null, updated_by = auth.uid(), updated_at = now()
    where x.id = p_id and x.household_id = p_household_id;
    if not found then raise exception 'This person is no longer in the family.' using errcode = 'P0001'; end if;
  end if;
  perform private.match_people(v_part);
  return p_id;
end $$;
revoke all on function private.person_put(uuid, uuid, jsonb) from public;

create function public.voter_person_save(p_household_id uuid, p_data jsonb, p_id uuid default null)
returns uuid
language plpgsql security definer set search_path to ''
as $$
declare v_part uuid := private.family_change(p_household_id); v_id uuid;
begin
  v_id := private.person_put(p_id, p_household_id, p_data);
  -- Someone knows this family now: it is ours, and stays with a newer roll.
  perform private.family_mark_ours(p_household_id);
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values (case when p_id is null then 'person_add' else 'person_change' end, v_part,
          jsonb_build_object('household', p_household_id, 'person', v_id), 1);
  return v_id;
end $$;

create function public.voter_person_remove(p_id uuid)
returns void
language plpgsql security definer set search_path to ''
as $$
declare v_family uuid; v_part uuid;
begin
  select household_id into v_family from public.household_people where id = p_id;
  if v_family is null then return; end if;
  v_part := private.family_change(v_family);
  delete from public.household_people where id = p_id;
  perform private.family_drop_empty(v_part);
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values ('person_remove', v_part, jsonb_build_object('household', v_family, 'person', p_id), 1);
end $$;

-- A house where nobody is on this booth's roll, with its first person.
create function public.voter_family_add(p_part_id uuid, p_branch_id text, p_label text, p_person jsonb)
returns uuid
language plpgsql security definer set search_path to ''
as $$
declare v_id uuid; v_label text := nullif(trim(coalesce(p_label, '')), '');
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if v_label is null then raise exception 'Enter the house name or number.' using errcode = 'P0001'; end if;
  if not (p_part_id = any (private.voter_part_ids())) then
    raise exception 'You can only change families in your own area.' using errcode = '42501';
  end if;
  if p_branch_id is not null and not private.branch_fits_part(p_branch_id, p_part_id) then
    raise exception 'Choose a branch in this district.' using errcode = 'P0001';
  end if;
  insert into public.households (ac_part_id, house_key, label_ml, is_guess, branch_id, checked_by, checked_at)
  values (p_part_id, 'ours|' || gen_random_uuid(), left(v_label, 120), false, p_branch_id, auth.uid(), now())
  returning id into v_id;
  perform private.family_change(v_id);
  perform private.person_put(null, v_id, p_person);
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values ('family_add', p_part_id, jsonb_build_object('household', v_id), 1);
  return v_id;
end $$;

create function public.voter_family_people(p_household_id uuid)
returns jsonb
language plpgsql security definer set search_path to ''
as $$
declare v_part uuid := private.family_area(p_household_id); v_out jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', x.id, 'name', x.name, 'gender', x.gender, 'born_on', x.born_on, 'born_year', x.born_year,
    'relation', x.relation, 'relative_id', rv.id, 'relative_name', coalesce(rv.name_ml, x.relative_name),
    'study_work', x.study_work, 'phone', x.phone, 'epic', x.epic, 'vote_place', x.vote_place,
    'status', x.status, 'status_on', x.status_on, 'status_place', x.status_place, 'wedding_on', x.wedding_on,
    'note', x.note, 'updated_at', x.updated_at, 'updated_by', m.full_name,
    'match', case when mv.id is not null and private.voter_visible(mv.id) then jsonb_build_object(
       'name', mv.name_ml, 'age', mv.age, 'serial', mv.serial_no, 'relation_type', mv.relation_type,
       'relation_name', mv.relation_name_ml, 'house', mv.house_raw, 'epic', mv.epic) end)
    order by x.born_year, x.born_on, x.created_at), '[]'::jsonb)
  into v_out
  from public.household_people x
  left join public.voters rv on rv.ac_part_id = v_part and rv.epic = x.relative_epic
  left join public.voters mv on mv.ac_part_id = v_part and mv.epic = x.maybe_epic
  left join public.members m on m.user_id = x.updated_by
  where x.household_id = p_household_id;
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values ('family_people', v_part, jsonb_build_object('household', p_household_id), jsonb_array_length(v_out));
  return v_out;
end $$;

-- "Same person": the voter joins the family, what we knew is kept on the
-- voter, and the hand-added entry goes. "Not the same": never asked again.
create function public.voter_person_match(p_id uuid, p_same boolean)
returns void
language plpgsql security definer set search_path to ''
as $$
declare
  x public.household_people;
  v public.voters;
  v_part uuid;
begin
  select * into x from public.household_people where id = p_id for update;
  if x.id is null then raise exception 'This person is no longer in the family.' using errcode = 'P0001'; end if;
  v_part := private.family_change(x.household_id);
  if x.maybe_epic is null then return; end if;
  if not p_same then
    update public.household_people set not_epics = not_epics || x.maybe_epic where id = p_id;
    perform private.match_people(v_part);
    return;
  end if;
  select * into v from public.voters where ac_part_id = v_part and epic = x.maybe_epic limit 1;
  if v.id is null or not private.voter_visible(v.id) then
    raise exception 'You can only change families in your own area.' using errcode = '42501';
  end if;
  perform private.require_voter_change(array[v.id]);

  insert into public.voter_field_notes as f (voter_id, status, status_on, status_place, employment, phone, remark,
                                             born_on, wedding_on, updated_by, updated_at)
  values (v.id, x.status, x.status_on, x.status_place, x.study_work,
          -- A child's number is a parent's.
          case when extract(year from x.created_at)::int - x.born_year >= 18 then x.phone end,
          x.note, x.born_on, x.wedding_on, auth.uid(), now())
  on conflict (voter_id) do update set
    status = coalesce(f.status, excluded.status),
    status_on = case when f.status is null then excluded.status_on else f.status_on end,
    status_place = case when f.status is null then excluded.status_place else f.status_place end,
    employment = coalesce(f.employment, excluded.employment),
    phone = coalesce(f.phone, excluded.phone),
    remark = case when f.remark = '' then excluded.remark else f.remark end,
    born_on = coalesce(f.born_on, excluded.born_on),
    wedding_on = coalesce(f.wedding_on, excluded.wedding_on),
    updated_by = excluded.updated_by, updated_at = excluded.updated_at;

  delete from public.household_people where id = p_id;
  if v.household_id is distinct from x.household_id then
    update public.voters set household_id = x.household_id where id = v.id;
    perform private.people_follow(array[v.household_id], x.household_id);
  end if;
  perform private.family_mark_ours(x.household_id);
  perform private.family_drop_empty(v_part);
  perform private.match_people(v_part);
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values ('person_on_roll', v_part, jsonb_build_object('household', x.household_id, 'person', p_id, 'voter', v.id), 1);
end $$;

-- 6. Saving a voter's update, now with the life details ---------------------

-- p_life null (an older app): what was noted before stays.
drop function public.voter_set_note(uuid, text, text, text[], text, text, text);
create function public.voter_set_note(p_voter_id uuid, p_leaning text default null, p_status text default null,
  p_needs text[] default '{}', p_phone text default null, p_employment text default null, p_remark text default null,
  p_life jsonb default null)
returns void
language plpgsql security definer set search_path to ''
as $$
declare
  ph text := nullif(regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g'), '');
  lean text := nullif(p_leaning, '');
  st text := nullif(p_status, '');
  nd text[] := coalesce(array(select distinct x from unnest(coalesce(p_needs, '{}')) x where x <> '' order by 1), '{}');
  job text := nullif(trim(coalesce(p_employment, '')), '');
  rem text := trim(coalesce(p_remark, ''));
  v_today date := (now() at time zone 'Asia/Kolkata')::date;
  o public.voter_field_notes;
  l jsonb;
  s_on date; s_place text; plan text; born date; wed date;
begin
  if not private.voter_visible(p_voter_id) then
    raise exception 'You can only change records in your own area.' using errcode = '42501';
  end if;
  perform private.require_voter_change(array[p_voter_id]);
  if ph is not null and length(ph) = 12 and left(ph, 2) = '91' then ph := substr(ph, 3); end if;
  if ph is not null and ph !~ '^[6-9][0-9]{9}$' then
    raise exception 'Enter a 10-digit mobile number.' using errcode = '22023';
  end if;
  select * into o from public.voter_field_notes where voter_id = p_voter_id;
  l := coalesce(p_life, jsonb_build_object('born_on', o.born_on, 'wedding_on', o.wedding_on)
         || case when o.status = st then jsonb_build_object('status_on', o.status_on, 'status_place', o.status_place,
                                                            'vote_plan', o.vote_plan) else '{}'::jsonb end);
  born := nullif(l ->> 'born_on', '')::date;
  wed := nullif(l ->> 'wedding_on', '')::date;
  if st is not null and st <> 'duplicate' then s_on := nullif(l ->> 'status_on', '')::date; end if;
  if st in ('abroad', 'away', 'shifted', 'married') then
    s_place := left(nullif(trim(coalesce(l ->> 'status_place', '')), ''), 120);
  end if;
  if st in ('abroad', 'away') then plan := nullif(l ->> 'vote_plan', ''); end if;
  if s_on > v_today or born > v_today then
    raise exception 'That date is in the future.' using errcode = '22023';
  end if;
  if lean is null and st is null and cardinality(nd) = 0 and ph is null and job is null and rem = ''
     and born is null and wed is null then
    delete from public.voter_field_notes where voter_id = p_voter_id;
    return;
  end if;
  insert into public.voter_field_notes (voter_id, leaning, status, needs, phone, employment, remark,
    status_on, status_place, vote_plan, born_on, wedding_on, updated_by, updated_at)
  values (p_voter_id, lean, st, nd, ph, job, rem, s_on, s_place, plan, born, wed, auth.uid(), now())
  on conflict (voter_id) do update set
    leaning = excluded.leaning, status = excluded.status, needs = excluded.needs, phone = excluded.phone,
    employment = excluded.employment, remark = excluded.remark, status_on = excluded.status_on,
    status_place = excluded.status_place, vote_plan = excluded.vote_plan, born_on = excluded.born_on,
    wedding_on = excluded.wedding_on, updated_by = excluded.updated_by, updated_at = excluded.updated_at;
end $$;

-- 7. Lists, counts and the import --------------------------------------------

-- Changes a function's text; stops if a piece is not there exactly once.
create function pg_temp.patch(p_fn regprocedure, p_drop boolean, variadic p text[])
returns void language plpgsql as $$
declare d text := pg_get_functiondef(p_fn); i int := 1;
begin
  while i < cardinality(p) loop
    if (length(d) - length(replace(d, p[i], ''))) / length(p[i]) <> 1 then
      raise exception 'Not found once in %: %', p_fn, p[i];
    end if;
    d := replace(d, p[i], p[i + 1]);
    i := i + 2;
  end loop;
  if p_drop then execute 'drop function ' || p_fn::text; end if;
  execute d;
end $$;

select pg_temp.patch('public.voter_list(uuid,uuid,uuid,text,text,integer,integer,integer,uuid,text,text,text,boolean,boolean,integer,integer,text)', true,
  'total_count bigint, branch_id text, branch_name text)',
  'total_count bigint, branch_id text, branch_name text, status_on date, status_place text, vote_plan text, born_on date, wedding_on date)',
  'count(*) over (), v.branch_id, bu.name',
  'count(*) over (), v.branch_id, bu.name, f.status_on, f.status_place, f.vote_plan, f.born_on, f.wedding_on');

select pg_temp.patch('public.voter_summary(uuid,uuid,uuid,text)', true,
  'with_phone bigint)', 'with_phone bigint, married bigint)',
  'count(f.phone)', 'count(f.phone), count(*) filter (where f.status = ''married'')');

select pg_temp.patch('public.voter_overview()', true,
  'last_update timestamp with time zone)', 'last_update timestamp with time zone, married bigint)',
  'max(f.updated_at)', 'max(f.updated_at), count(*) filter (where f.status = ''married'')');

select pg_temp.patch('public.voter_households(uuid,uuid,text,text)', true,
  'influencer_count bigint)', 'influencer_count bigint, others bigint, maybe_on_roll bigint)',
  '(select count(*) from public.voter_influences i where i.household_id = h.id)',
  '(select count(*) from public.voter_influences i where i.household_id = h.id),
         (select count(*) from public.household_people x where x.household_id = h.id),
         (select count(*) from public.household_people x
          join public.voters mv on mv.ac_part_id = h.ac_part_id and mv.epic = x.maybe_epic
          where x.household_id = h.id and private.voter_visible(mv.id))',
  'array_to_string((array_agg(v.name_ml order by v.age desc nulls last, v.serial_no))[1:4], '', '')',
  'case when count(v.id) > 0 then array_to_string((array_agg(v.name_ml order by v.age desc nulls last, v.serial_no))[1:4], '', '')
              else (select array_to_string((array_agg(x.name order by x.born_year))[1:4], '', '') from public.household_people x where x.household_id = h.id) end',
  'join public.voters v on v.household_id = h.id', 'left join public.voters v on v.household_id = h.id',
  'and (v.ac_part_id = any (array(select unnest(private.voter_full_part_ids())))
      or v.branch_id = any (array(select unnest(private.voter_branch_ids())))
      or (v.branch_id is null and v.ac_part_id = any (array(select unnest(private.voter_open_part_ids())))))',
  'and (h.ac_part_id = any (array(select unnest(private.voter_full_part_ids())))
      or coalesce(v.branch_id, case when v.id is null then h.branch_id end) = any (array(select unnest(private.voter_branch_ids())))
      or (coalesce(v.branch_id, case when v.id is null then h.branch_id end) is null
          and h.ac_part_id = any (array(select unnest(private.voter_open_part_ids())))))',
  'and (p_branch_id is null or v.branch_id = p_branch_id or (p_branch_id = ''none'' and v.branch_id is null))',
  'and (p_branch_id is null or coalesce(v.branch_id, case when v.id is null then h.branch_id end) = p_branch_id
         or (p_branch_id = ''none'' and coalesce(v.branch_id, case when v.id is null then h.branch_id end) is null))',
  'or exists (select 1 from public.tharavads t where t.id = h.tharavad_id',
  'or exists (select 1 from public.household_people x where x.household_id = h.id
                    and (private.ml_norm(x.name) like ''%'' || q || ''%''
                         or (lq is not null and private.lat_key(private.ml_latin(x.name)) like ''%'' || lq || ''%'')))
         or exists (select 1 from public.tharavads t where t.id = h.tharavad_id');

select pg_temp.patch('public.voter_family_move(uuid[],uuid)', false,
  'v_part uuid := private.family_part(p_voter_ids);',
  'v_part uuid := private.family_part(p_voter_ids);
  v_old uuid[] := array(select distinct v.household_id from public.voters v where v.id = any (p_voter_ids) and v.household_id is not null);',
  'perform private.family_drop_empty(v_part);',
  'perform private.people_follow(v_old, p_household_id);
  perform private.family_drop_empty(v_part);');
select pg_temp.patch('public.voter_family_new(uuid[],text)', false,
  'v_part uuid := private.family_part(p_voter_ids);',
  'v_part uuid := private.family_part(p_voter_ids);
  v_old uuid[] := array(select distinct v.household_id from public.voters v where v.id = any (p_voter_ids) and v.household_id is not null);',
  'perform private.family_drop_empty(v_part);',
  'perform private.people_follow(v_old, v_id);
  perform private.family_drop_empty(v_part);');

select pg_temp.patch('public.import_roll(uuid,jsonb)', false,
  'n_notes int;', 'n_notes int;
  n_same int;',
  'n.remark, n.updated_by, n.updated_at
  from',
  'n.remark, n.updated_by, n.updated_at,
         n.status_on, n.status_place, n.vote_plan, n.born_on, n.wedding_on
  from',
  'delete from public.voters where ac_part_id = v_part_id;',
  '-- A family whose voters all leave the roll keeps its branch, and the
  -- people added by hand.
  update public.households h set branch_id = b.branch_id
  from (select v.household_id, min(v.branch_id) as branch_id from public.voters v
        where v.ac_part_id = v_part_id and v.branch_id is not null group by v.household_id) b
  where h.id = b.household_id and exists (select 1 from public.household_people x where x.household_id = h.id);
  delete from public.voters where ac_part_id = v_part_id;',
  'and not exists (select 1 from public.voters x where x.household_id = h.id);',
  'and not exists (select 1 from public.voters x where x.household_id = h.id)
    and not exists (select 1 from public.household_people x where x.household_id = h.id);
  n_same := private.match_people(v_part_id);',
  'employment, remark, updated_by, updated_at)
  select v.id, o.leaning, o.status, o.needs, o.phone, o.employment, o.remark, o.updated_by, o.updated_at',
  'employment, remark, updated_by, updated_at,
    status_on, status_place, vote_plan, born_on, wedding_on)
  select v.id, o.leaning, o.status, o.needs, o.phone, o.employment, o.remark, o.updated_by, o.updated_at,
    o.status_on, o.status_place, o.vote_plan, o.born_on, o.wedding_on',
  'coalesce('' '' || nullif(p_payload ->> ''note'', ''''), ''''))',
  'case when n_same > 0 then format('' %s people added by hand may now be on this roll: open their families to confirm.'', n_same) else '''' end
        || coalesce('' '' || nullif(p_payload ->> ''note'', ''''), ''''))');

do $$
declare f text;
begin
  foreach f in array array[
    'public.voter_person_save(uuid,jsonb,uuid)', 'public.voter_person_remove(uuid)', 'public.voter_person_match(uuid,boolean)',
    'public.voter_family_add(uuid,text,text,jsonb)', 'public.voter_family_people(uuid)',
    'public.voter_set_note(uuid,text,text,text[],text,text,text,jsonb)',
    'public.voter_list(uuid,uuid,uuid,text,text,integer,integer,integer,uuid,text,text,text,boolean,boolean,integer,integer,text)',
    'public.voter_summary(uuid,uuid,uuid,text)', 'public.voter_overview()', 'public.voter_households(uuid,uuid,text,text)'] loop
    execute 'revoke all on function ' || f || ' from public, anon';
    execute 'grant execute on function ' || f || ' to authenticated, service_role';
  end loop;
end $$;
