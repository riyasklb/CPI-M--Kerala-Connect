-- Tharavads, key people and influence.
--
-- * Tharavad: families in different houses that belong together (brothers
--   living separately, a married daughter's house, the ancestral house).
--   The area admin links them; the app suggests families whose members are
--   named as each other's relatives on the roll.
-- * Key person: the member a family listens to, marked by a worker.
-- * Influence: a voter who can talk to a family (or one member of it):
--   a relative, a neighbour, a respected local person. Recorded by workers
--   from what they know in person, never guessed from religion, caste or
--   community.
--
-- People are stored by voter ID (EPIC) so a newer roll keeps them. Any
-- family that gets a tharavad, a key person or an influence link becomes
-- "ours" (checked), so it is never regrouped automatically. Only the area's
-- voter admins and the State office can read or change any of this, through
-- the functions below; every call is written to voter_access_log.

-- 1. Tables ------------------------------------------------------------------

create table if not exists public.tharavads (
  id uuid primary key default gen_random_uuid(),
  name_ml text not null check (char_length(trim(name_ml)) > 0),
  note text not null default '',
  created_by uuid default auth.uid() references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists tharavads_created_by_idx on public.tharavads (created_by);

alter table public.households
  add column if not exists tharavad_id uuid references public.tharavads (id) on delete set null,
  add column if not exists key_epic text;
create index if not exists households_tharavad_id_idx on public.households (tharavad_id);

create table if not exists public.voter_influences (
  id uuid primary key default gen_random_uuid(),
  influencer_part_id uuid not null references public.ac_polling_parts (id) on delete cascade,
  influencer_epic text not null,
  household_id uuid not null references public.households (id) on delete cascade,
  target_epic text,                         -- one member; null = the whole family
  note text not null default '',
  created_by uuid default auth.uid() references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create unique index if not exists voter_influences_unique
  on public.voter_influences (influencer_epic, household_id, coalesce(target_epic, ''));
create index if not exists voter_influences_household_idx on public.voter_influences (household_id);
create index if not exists voter_influences_influencer_idx on public.voter_influences (influencer_part_id, influencer_epic);
create index if not exists voter_influences_created_by_idx on public.voter_influences (created_by);

alter table public.tharavads enable row level security;        -- functions only
alter table public.voter_influences enable row level security; -- functions only

-- 2. Helpers -----------------------------------------------------------------

-- The booth of a family in the caller's area, or an error.
create or replace function private.family_area(p_household_id uuid)
returns uuid language plpgsql stable security definer set search_path = '' as $$
declare v_part uuid;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  select h.ac_part_id into v_part from public.households h where h.id = p_household_id;
  if v_part is null then raise exception 'That family was not found.' using errcode = 'P0001'; end if;
  if not (v_part = any (private.voter_part_ids())) then
    raise exception 'You can only see families in your own area.' using errcode = '42501';
  end if;
  return v_part;
end $$;

create or replace function private.relation_ml(t text)
returns text language sql immutable set search_path = '' as $$
  select case t when 'father' then 'അച്ഛൻ' when 'mother' then 'അമ്മ' when 'husband' then 'ഭർത്താവ്'
                when 'wife' then 'ഭാര്യ' else 'ബന്ധു' end
$$;

-- A family in one line: counts, leanings, key person.
create or replace function private.family_json(p_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'id', h.id, 'part_id', h.ac_part_id, 'part_number', p.part_number, 'label', h.label_ml,
    'is_checked', not h.is_guess, 'tharavad_id', h.tharavad_id,
    'members', count(v.id),
    'names', coalesce(array_to_string((array_agg(v.name_ml order by v.age desc nulls last, v.serial_no)
                       filter (where v.id is not null))[1:3], ', '), ''),
    'with_us', count(f.voter_id) filter (where f.leaning in ('supporter', 'leaning_us')),
    'undecided', count(f.voter_id) filter (where f.leaning = 'undecided'),
    'against', count(f.voter_id) filter (where f.leaning in ('leaning_away', 'opposed')),
    'updated', count(f.voter_id),
    'key', (select jsonb_build_object('id', k.id, 'name', k.name_ml, 'age', k.age)
            from public.voters k where k.household_id = h.id and k.epic = h.key_epic limit 1))
  from public.households h
  join public.ac_polling_parts p on p.id = h.ac_part_id
  left join public.voters v on v.household_id = h.id
  left join public.voter_field_notes f on f.voter_id = v.id
  where h.id = p_id
  group by h.id, p.part_number
$$;

-- A voter in one line, with their family and our side's leaning.
create or replace function private.voter_json(p_part uuid, p_epic text)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', v.id, 'name', v.name_ml, 'age', v.age, 'gender', v.gender,
           'serial', v.serial_no, 'house', v.house_raw, 'leaning', f.leaning,
           'family_id', v.household_id, 'family_label', h.label_ml)
  from public.voters v
  left join public.voter_field_notes f on f.voter_id = v.id
  left join public.households h on h.id = v.household_id
  where v.ac_part_id = p_part and v.epic = p_epic
  limit 1
$$;

-- Families in the same panchayat whose members are named as relatives of
-- this family's members on the roll, with how they are related.
create or replace function private.related_families(p_household_id uuid)
returns table (household_id uuid, links text[], score int)
language sql stable security definer set search_path = '' as $$
  with fam as (
    select h.id, h.tharavad_id, p.local_body_id, h.ac_part_id
    from public.households h join public.ac_polling_parts p on p.id = h.ac_part_id
    where h.id = p_household_id
  ), m as (
    select v.name_ml, v.relation_type as rt, private.person_key(v.name_ml) as nk,
           private.person_key(v.relation_name_ml) as rk, private.house_stem(v.house_raw) as hs
    from public.voters v where v.household_id = p_household_id
  ), c as (
    select v.household_id, v.name_ml, v.relation_type as rt, private.person_key(v.name_ml) as nk,
           private.person_key(v.relation_name_ml) as rk, private.house_stem(v.house_raw) as hs
    from public.voters v
    join public.ac_polling_parts p on p.id = v.ac_part_id
    join public.households h on h.id = v.household_id
    cross join fam
    where v.household_id <> fam.id
      and (p.local_body_id = fam.local_body_id or v.ac_part_id = fam.ac_part_id)
      and v.ac_part_id = any (private.voter_part_ids())
      and (fam.tharavad_id is null or h.tharavad_id is distinct from fam.tharavad_id)
  ), pairs as (
    select c.household_id,
      case
        when char_length(m.rk) >= 3 and (m.rk = c.nk or (char_length(m.rk) >= 5 and c.nk like '%' || m.rk))
          then m.name_ml || ' → ' || private.relation_ml(m.rt) || ': ' || c.name_ml
        when char_length(c.rk) >= 3 and (c.rk = m.nk or (char_length(c.rk) >= 5 and m.nk like '%' || c.rk))
          then c.name_ml || ' → ' || private.relation_ml(c.rt) || ': ' || m.name_ml
        else m.name_ml || ' & ' || c.name_ml || ' · ഒരേ രക്ഷിതാവ്'
      end as link
    from m join c
      on private.related(m.nk, m.rk, m.rt, c.nk, c.rk, c.rt)
     and ((char_length(m.hs) >= 3 and left(m.hs, 3) = left(c.hs, 3))
          or (greatest(char_length(m.nk), char_length(c.nk)) >= 6 and (m.nk = c.rk or m.rk = c.nk)))
  )
  select household_id, (array_agg(distinct link))[1:3], count(*)::int
  from pairs group by household_id
  order by count(*) desc
  limit 10
$$;

create or replace function private.influencers_json(p_household_ids uuid[])
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', i.id, 'note', i.note, 'family_id', i.household_id,
           'family_label', h.label_ml,
           'voter', private.voter_json(i.influencer_part_id, i.influencer_epic),
           'target', (select jsonb_build_object('id', t.id, 'name', t.name_ml)
                      from public.voters t where t.household_id = i.household_id and t.epic = i.target_epic limit 1),
           'by', (select m.full_name from public.members m where m.user_id = i.created_by))
         order by i.created_at), '[]'::jsonb)
  from public.voter_influences i
  join public.households h on h.id = i.household_id
  where i.household_id = any (p_household_ids)
$$;

revoke execute on function private.family_area(uuid), private.family_json(uuid), private.voter_json(uuid, text),
  private.related_families(uuid), private.influencers_json(uuid[]) from public, anon, authenticated;

-- 3. Reading -----------------------------------------------------------------

-- Everything around one family: its tharavad, related families found on the
-- roll, who can influence it, and whom its members influence.
create or replace function public.voter_family_circle(p_household_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_part uuid := private.family_area(p_household_id);
  v_th uuid;
  v_out jsonb;
begin
  select tharavad_id into v_th from public.households where id = p_household_id;
  v_out := jsonb_build_object(
    'family', private.family_json(p_household_id),
    'tharavad', case when v_th is null then null else (
      select jsonb_build_object('id', t.id, 'name', t.name_ml, 'note', t.note,
        'families', coalesce((select jsonb_agg(private.family_json(h.id) order by h.label_ml)
                              from public.households h
                              where h.tharavad_id = t.id and h.id <> p_household_id
                                and h.ac_part_id = any (private.voter_part_ids())), '[]'::jsonb))
      from public.tharavads t where t.id = v_th) end,
    'related', coalesce((select jsonb_agg(jsonb_build_object('family', private.family_json(r.household_id), 'links', r.links)
                                          order by r.score desc)
                         from private.related_families(p_household_id) r), '[]'::jsonb),
    'influencers', private.influencers_json(array[p_household_id]),
    'influences', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', i.id, 'note', i.note, 'by_member', v.name_ml,
               'family', private.family_json(i.household_id),
               'target', (select t.name_ml from public.voters t where t.household_id = i.household_id and t.epic = i.target_epic limit 1)))
      from public.voter_influences i
      join public.voters v on v.ac_part_id = i.influencer_part_id and v.epic = i.influencer_epic
      where v.household_id = p_household_id), '[]'::jsonb)
  );
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values ('family_circle', v_part, jsonb_build_object('household', p_household_id), 1);
  return v_out;
end $$;

-- One tharavad: its families (in the caller's area) and who influences them.
create or replace function public.voter_tharavad(p_tharavad_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  ids uuid[];
  v_out jsonb;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  select array_agg(h.id) into ids from public.households h
  where h.tharavad_id = p_tharavad_id and h.ac_part_id = any (private.voter_part_ids());
  if ids is null then raise exception 'You can only see tharavads in your own area.' using errcode = '42501'; end if;
  select jsonb_build_object('id', t.id, 'name', t.name_ml, 'note', t.note,
           'families', (select jsonb_agg(private.family_json(x) order by x) from unnest(ids) x),
           'influencers', private.influencers_json(ids))
    into v_out from public.tharavads t where t.id = p_tharavad_id;
  insert into public.voter_access_log (action, filters, row_count)
  values ('tharavad', jsonb_build_object('tharavad', p_tharavad_id), cardinality(ids));
  return v_out;
end $$;

-- 4. Changes -----------------------------------------------------------------

-- Links families into one tharavad. Uses p_tharavad_id, or the tharavad one
-- of them already has, or makes a new one (named p_name, or after the first
-- family's house). Tharavads the families were in are merged into it.
create or replace function public.voter_tharavad_link(p_household_ids uuid[], p_name text default null, p_tharavad_id uuid default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid := p_tharavad_id;
  v_name text := nullif(trim(coalesce(p_name, '')), '');
  h uuid;
  old uuid[];
begin
  if coalesce(array_length(p_household_ids, 1), 0) = 0 then
    raise exception 'Choose the families to link.' using errcode = 'P0001';
  end if;
  foreach h in array p_household_ids loop perform private.family_area(h); end loop;
  select array_agg(distinct x.tharavad_id) filter (where x.tharavad_id is not null) into old
  from public.households x where x.id = any (p_household_ids);
  if v_id is null then v_id := old[1]; end if;
  if v_id is null then
    if v_name is null then
      select trim(regexp_replace(x.label_ml, '[0-9/,.\-]+', ' ', 'g')) into v_name
      from public.households x where x.id = p_household_ids[1];
      v_name := coalesce(nullif(v_name, ''), 'തറവാട്');
    end if;
    insert into public.tharavads (name_ml) values (left(v_name, 120)) returning id into v_id;
  elsif not exists (select 1 from public.households x where x.tharavad_id = v_id and x.ac_part_id = any (private.voter_part_ids()))
        and not (v_id = any (coalesce(old, '{}'))) then
    raise exception 'You can only change tharavads in your own area.' using errcode = '42501';
  elsif v_name is not null then
    update public.tharavads set name_ml = left(v_name, 120), updated_at = now() where id = v_id;
  end if;
  update public.households x set tharavad_id = v_id
  where x.id = any (p_household_ids) or (old is not null and x.tharavad_id = any (old));
  foreach h in array p_household_ids loop perform private.family_mark_ours(h); end loop;
  delete from public.tharavads t where t.id = any (coalesce(old, '{}')) and t.id <> v_id;
  insert into public.voter_access_log (action, filters, row_count)
  values ('tharavad_link', jsonb_build_object('tharavad', v_id), cardinality(p_household_ids));
  return v_id;
end $$;

-- Takes a family out of its tharavad. A tharavad left with one family is
-- removed.
create or replace function public.voter_tharavad_unlink(p_household_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_th uuid;
begin
  perform private.family_area(p_household_id);
  select tharavad_id into v_th from public.households where id = p_household_id;
  update public.households set tharavad_id = null where id = p_household_id;
  if v_th is not null and (select count(*) from public.households where tharavad_id = v_th) < 2 then
    update public.households set tharavad_id = null where tharavad_id = v_th;
    delete from public.tharavads where id = v_th;
  end if;
  insert into public.voter_access_log (action, filters, row_count)
  values ('tharavad_unlink', jsonb_build_object('household', p_household_id, 'tharavad', v_th), 1);
end $$;

create or replace function public.voter_tharavad_rename(p_tharavad_id uuid, p_name text, p_note text default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if not exists (select 1 from public.households h where h.tharavad_id = p_tharavad_id
                 and h.ac_part_id = any (private.voter_part_ids())) then
    raise exception 'You can only change tharavads in your own area.' using errcode = '42501';
  end if;
  if nullif(trim(coalesce(p_name, '')), '') is null then
    raise exception 'Give the tharavad a name.' using errcode = 'P0001';
  end if;
  update public.tharavads set name_ml = left(trim(p_name), 120),
         note = coalesce(trim(p_note), note), updated_at = now()
  where id = p_tharavad_id;
  insert into public.voter_access_log (action, filters, row_count)
  values ('tharavad_rename', jsonb_build_object('tharavad', p_tharavad_id), 1);
end $$;

-- Marks the member the family listens to (null clears it).
create or replace function public.voter_family_set_key(p_household_id uuid, p_voter_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_epic text;
begin
  perform private.family_area(p_household_id);
  if p_voter_id is not null then
    select v.epic into v_epic from public.voters v where v.id = p_voter_id and v.household_id = p_household_id;
    if v_epic is null then
      raise exception 'Choose someone from this family who has a voter ID on the roll.' using errcode = 'P0001';
    end if;
  end if;
  update public.households set key_epic = v_epic where id = p_household_id;
  perform private.family_mark_ours(p_household_id);
  insert into public.voter_access_log (action, filters, row_count)
  values ('family_key', jsonb_build_object('household', p_household_id), 1);
end $$;

-- Records that a voter can influence a family, or one member of it.
create or replace function public.voter_influence_add(p_voter_id uuid, p_household_id uuid,
  p_target_voter_id uuid default null, p_note text default '')
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_part uuid;
  v_epic text;
  v_target text;
  v_id uuid;
begin
  perform private.family_area(p_household_id);
  select v.ac_part_id, v.epic into v_part, v_epic from public.voters v where v.id = p_voter_id;
  if v_part is null or not (v_part = any (private.voter_part_ids())) then
    raise exception 'You can only choose voters in your own area.' using errcode = '42501';
  end if;
  if v_epic is null then
    raise exception 'This voter has no voter ID on the roll, so they cannot be linked.' using errcode = 'P0001';
  end if;
  if p_target_voter_id is not null then
    select v.epic into v_target from public.voters v where v.id = p_target_voter_id and v.household_id = p_household_id;
    if v_target is null then
      raise exception 'Choose a member of this family.' using errcode = 'P0001';
    end if;
  end if;
  if exists (select 1 from public.voters v where v.id = p_voter_id and v.household_id = p_household_id and p_target_voter_id is null) then
    raise exception 'They are in this family already. Mark them as the key person instead.' using errcode = 'P0001';
  end if;
  insert into public.voter_influences (influencer_part_id, influencer_epic, household_id, target_epic, note)
  values (v_part, v_epic, p_household_id, v_target, left(coalesce(trim(p_note), ''), 300))
  on conflict (influencer_epic, household_id, coalesce(target_epic, '')) do update set note = excluded.note
  returning id into v_id;
  perform private.family_mark_ours(p_household_id);
  insert into public.voter_access_log (action, filters, row_count)
  values ('influence_add', jsonb_build_object('household', p_household_id), 1);
  return v_id;
end $$;

create or replace function public.voter_influence_remove(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_h uuid;
begin
  select household_id into v_h from public.voter_influences where id = p_id;
  if v_h is null then return; end if;
  perform private.family_area(v_h);
  delete from public.voter_influences where id = p_id;
  insert into public.voter_access_log (action, filters, row_count)
  values ('influence_remove', jsonb_build_object('household', v_h), 1);
end $$;

revoke execute on function public.voter_family_circle(uuid), public.voter_tharavad(uuid),
  public.voter_tharavad_link(uuid[], text, uuid), public.voter_tharavad_unlink(uuid),
  public.voter_tharavad_rename(uuid, text, text), public.voter_family_set_key(uuid, uuid),
  public.voter_influence_add(uuid, uuid, uuid, text), public.voter_influence_remove(uuid) from public, anon;
grant execute on function public.voter_family_circle(uuid), public.voter_tharavad(uuid),
  public.voter_tharavad_link(uuid[], text, uuid), public.voter_tharavad_unlink(uuid),
  public.voter_tharavad_rename(uuid, text, text), public.voter_family_set_key(uuid, uuid),
  public.voter_influence_add(uuid, uuid, uuid, text), public.voter_influence_remove(uuid) to authenticated;

-- 5. Families list: tharavad, key person, influencers -------------------------

drop function if exists public.voter_households(uuid, uuid, text);

create function public.voter_households(
  p_part_id uuid default null,
  p_local_body_id uuid default null,
  p_search text default null
) returns table (
  id uuid, ac_part_id uuid, part_number int, label_ml text, house_no text, is_guess boolean,
  members bigint, men bigint, women bigint, first_time bigint, oldest int,
  updated bigint, with_us bigint, undecided bigint, against bigint, follow_up bigint,
  member_names text, checked_by_name text, checked_at timestamptz,
  tharavad_id uuid, tharavad_name text, key_name text, influencer_count bigint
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
         h.checked_at,
         h.tharavad_id,
         (select t.name_ml from public.tharavads t where t.id = h.tharavad_id),
         (array_agg(v.name_ml) filter (where v.epic = h.key_epic))[1],
         (select count(*) from public.voter_influences i where i.household_id = h.id)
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
         or exists (select 1 from public.tharavads t where t.id = h.tharavad_id
                    and private.ml_norm(t.name_ml) like '%' || q || '%')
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
