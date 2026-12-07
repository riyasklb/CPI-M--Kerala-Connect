-- Voters read from official roll PDFs, grouped into likely households.
--
-- Who can read: only geography admins for their own area (geo_admins) and the
-- State office. There is no direct table access: the app calls the functions
-- below, which check the area and write every read to voter_access_log.
--
-- Roll data (what the PDF says) and field updates (what party workers record)
-- are kept in separate tables, so re-importing a newer roll never overwrites
-- field work.

create table public.households (
  id uuid primary key default gen_random_uuid(),
  ac_part_id uuid not null references public.ac_polling_parts (id) on delete cascade,
  house_key text not null,                 -- normalised number + name, see import script
  label_ml text not null,                  -- house number and name as printed most often
  house_no text,
  is_guess boolean not null default true,  -- false once an admin confirms the grouping
  created_at timestamptz not null default now(),
  unique (ac_part_id, house_key)
);

create table public.voters (
  id uuid primary key default gen_random_uuid(),
  ac_part_id uuid not null references public.ac_polling_parts (id) on delete cascade,
  roll_document_id uuid not null references public.electoral_roll_documents (id) on delete cascade,
  section_number int not null,
  serial_no int not null,
  epic text,
  name_ml text not null,
  relation_type text check (relation_type in ('father', 'mother', 'husband', 'wife', 'other')),
  relation_name_ml text,
  house_raw text,
  house_no text,
  house_name_ml text,
  age int check (age between 18 and 130),
  gender text check (gender in ('male', 'female', 'third_gender')),
  is_overseas boolean not null default false,  -- section 999 on Kerala rolls
  household_id uuid references public.households (id) on delete set null,
  ward_id uuid references public.wards (id) on delete set null,  -- set from the SEC ward roll
  ward_source text,                             -- 'sec_ward_roll' or 'admin'
  created_at timestamptz not null default now(),
  unique (roll_document_id, serial_no)
);
create index on public.voters (ac_part_id, serial_no);
create index on public.voters (household_id);
create index on public.voters (ward_id);
create index on public.voters (epic);

-- What party workers record about a voter. Kept apart from roll data.
create table public.voter_field_notes (
  voter_id uuid primary key references public.voters (id) on delete cascade,
  status text check (status in ('abroad', 'shifted', 'died', 'not_voting', 'duplicate')),
  employment text,
  remark text not null default '',
  updated_by uuid references auth.users (id) default auth.uid(),
  updated_at timestamptz not null default now()
);
create index on public.voter_field_notes (updated_by);

create table public.voter_access_log (
  id bigint generated always as identity primary key,
  actor uuid default auth.uid(),
  action text not null,
  ac_part_id uuid,
  local_body_id uuid,
  ward_id uuid,
  filters jsonb not null default '{}',
  row_count int,
  at timestamptz not null default now()
);
create index on public.voter_access_log (actor, at desc);

-- No direct access from the app; functions below only.
alter table public.households enable row level security;
alter table public.voters enable row level security;
alter table public.voter_field_notes enable row level security;
alter table public.voter_access_log enable row level security;
create policy "State office reads voter access log" on public.voter_access_log
  for select to authenticated using ((select private.is_state_office()));
grant select on public.voter_access_log to authenticated;

create or replace function private.geo_audit_notes()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.audit_logs (table_name, record_id, action, old_row, new_row)
  values (tg_table_name, coalesce(new.voter_id, old.voter_id), tg_op,
          case when tg_op <> 'INSERT' then to_jsonb(old) end,
          case when tg_op <> 'DELETE' then to_jsonb(new) end);
  return coalesce(new, old);
end $$;

create trigger voter_field_notes_audit after insert or update or delete on public.voter_field_notes
  for each row execute function private.geo_audit_notes();

-- Which booths the caller may see voters for.
create or replace function private.voter_part_ids()
returns uuid[] language sql stable security definer set search_path = '' as $$
  select case when private.is_state_office()
              then (select coalesce(array_agg(id), '{}') from public.ac_polling_parts)
              else private.geo_part_ids(false) end
$$;
revoke execute on function private.voter_part_ids() from public, anon;
grant execute on function private.voter_part_ids() to authenticated;

-- Voter list. Give one of: booth, local body (all its booths) or ward.
create or replace function public.voter_list(
  p_part_id uuid default null,
  p_local_body_id uuid default null,
  p_ward_id uuid default null,
  p_search text default null,
  p_gender text default null,
  p_age_min int default null,
  p_age_max int default null,
  p_section int default null,
  p_household_id uuid default null,
  p_status text default null,
  p_limit int default 200,
  p_offset int default 0
) returns table (
  id uuid, ac_part_id uuid, part_number int, section_number int, serial_no int, epic text,
  name_ml text, relation_type text, relation_name_ml text, house_raw text, house_no text,
  house_name_ml text, age int, gender text, is_overseas boolean, household_id uuid,
  household_label text, ward_id uuid, ward_source text,
  status text, employment text, remark text, total_count bigint
) language plpgsql security definer set search_path = '' as $$
declare
  parts uuid[] := private.voter_part_ids();
  n int;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if p_part_id is null and p_local_body_id is null and p_ward_id is null then
    raise exception 'Choose a booth, local body or ward.' using errcode = '22023';
  end if;
  return query
  select v.id, v.ac_part_id, p.part_number, v.section_number, v.serial_no, v.epic,
         v.name_ml, v.relation_type, v.relation_name_ml, v.house_raw, v.house_no,
         v.house_name_ml, v.age, v.gender, v.is_overseas, v.household_id,
         h.label_ml, v.ward_id, v.ward_source,
         f.status, f.employment, f.remark, count(*) over ()
  from public.voters v
  join public.ac_polling_parts p on p.id = v.ac_part_id
  left join public.households h on h.id = v.household_id
  left join public.voter_field_notes f on f.voter_id = v.id
  where v.ac_part_id = any (parts)
    and (p_part_id is null or v.ac_part_id = p_part_id)
    and (p_local_body_id is null or p.local_body_id = p_local_body_id)
    and (p_ward_id is null or v.ward_id = p_ward_id)
    and (p_search is null or v.name_ml ilike '%' || p_search || '%' or v.relation_name_ml ilike '%' || p_search || '%'
         or v.house_raw ilike '%' || p_search || '%' or v.epic ilike p_search || '%' or v.serial_no::text = p_search)
    and (p_gender is null or v.gender = p_gender)
    and (p_age_min is null or v.age >= p_age_min)
    and (p_age_max is null or v.age <= p_age_max)
    and (p_section is null or v.section_number = p_section)
    and (p_household_id is null or v.household_id = p_household_id)
    and (p_status is null or (p_status = 'none' and f.status is null) or f.status = p_status)
  order by p.part_number, v.serial_no
  limit least(coalesce(p_limit, 200), 500) offset coalesce(p_offset, 0);
  get diagnostics n = row_count;
  insert into public.voter_access_log (action, ac_part_id, local_body_id, ward_id, filters, row_count)
  values ('list', p_part_id, p_local_body_id, p_ward_id, jsonb_strip_nulls(jsonb_build_object(
    'search', p_search, 'gender', p_gender, 'age_min', p_age_min, 'age_max', p_age_max,
    'section', p_section, 'household', p_household_id, 'status', p_status, 'offset', p_offset)), n);
end $$;

-- Families (likely households) with member counts.
create or replace function public.voter_households(
  p_part_id uuid default null,
  p_local_body_id uuid default null,
  p_search text default null
) returns table (
  id uuid, ac_part_id uuid, part_number int, label_ml text, house_no text, is_guess boolean,
  members bigint, men bigint, women bigint, first_time bigint, oldest int
) language plpgsql security definer set search_path = '' as $$
declare parts uuid[] := private.voter_part_ids(); n int;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  select h.id, h.ac_part_id, p.part_number, h.label_ml, h.house_no, h.is_guess,
         count(v.id), count(v.id) filter (where v.gender = 'male'),
         count(v.id) filter (where v.gender = 'female'),
         count(v.id) filter (where v.age <= 21), max(v.age)
  from public.households h
  join public.ac_polling_parts p on p.id = h.ac_part_id
  join public.voters v on v.household_id = h.id
  where h.ac_part_id = any (parts)
    and (p_part_id is null or h.ac_part_id = p_part_id)
    and (p_local_body_id is null or p.local_body_id = p_local_body_id)
    and (p_part_id is not null or p_local_body_id is not null)
    and (p_search is null or h.label_ml ilike '%' || p_search || '%'
         or exists (select 1 from public.voters x where x.household_id = h.id and x.name_ml ilike '%' || p_search || '%'))
  group by h.id, p.part_number
  order by p.part_number, min(v.serial_no);
  get diagnostics n = row_count;
  insert into public.voter_access_log (action, ac_part_id, local_body_id, filters, row_count)
  values ('households', p_part_id, p_local_body_id, jsonb_strip_nulls(jsonb_build_object('search', p_search)), n);
end $$;

-- Totals for a booth / local body / ward (no names, not logged).
create or replace function public.voter_summary(
  p_part_id uuid default null,
  p_local_body_id uuid default null,
  p_ward_id uuid default null
) returns table (total bigint, men bigint, women bigint, third_gender bigint, first_time bigint,
                 seniors bigint, overseas bigint, households bigint, marked bigint)
language sql stable security definer set search_path = '' as $$
  select count(*), count(*) filter (where v.gender = 'male'), count(*) filter (where v.gender = 'female'),
         count(*) filter (where v.gender = 'third_gender'), count(*) filter (where v.age <= 21),
         count(*) filter (where v.age >= 60), count(*) filter (where v.is_overseas),
         count(distinct v.household_id), count(f.voter_id) filter (where f.status is not null)
  from public.voters v
  join public.ac_polling_parts p on p.id = v.ac_part_id
  left join public.voter_field_notes f on f.voter_id = v.id
  where v.ac_part_id = any (private.voter_part_ids())
    and (p_part_id is null or v.ac_part_id = p_part_id)
    and (p_local_body_id is null or p.local_body_id = p_local_body_id)
    and (p_ward_id is null or v.ward_id = p_ward_id)
    and (p_part_id is not null or p_local_body_id is not null or p_ward_id is not null)
$$;

-- Field update by an area admin: status (abroad, shifted, died, not voting,
-- duplicate), employment and a remark.
create or replace function public.voter_set_note(
  p_voter_id uuid,
  p_status text,
  p_employment text,
  p_remark text
) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.voters v where v.id = p_voter_id and v.ac_part_id = any (private.voter_part_ids())) then
    raise exception 'You can only change records in your own area.' using errcode = '42501';
  end if;
  insert into public.voter_field_notes (voter_id, status, employment, remark, updated_by, updated_at)
  values (p_voter_id, nullif(p_status, ''), nullif(trim(p_employment), ''), coalesce(trim(p_remark), ''), auth.uid(), now())
  on conflict (voter_id) do update set
    status = excluded.status, employment = excluded.employment, remark = excluded.remark,
    updated_by = excluded.updated_by, updated_at = excluded.updated_at;
end $$;

revoke execute on function public.voter_list(uuid, uuid, uuid, text, text, int, int, int, uuid, text, int, int),
  public.voter_households(uuid, uuid, text), public.voter_summary(uuid, uuid, uuid),
  public.voter_set_note(uuid, text, text, text) from public, anon;
grant execute on function public.voter_list(uuid, uuid, uuid, text, text, int, int, int, uuid, text, int, int),
  public.voter_households(uuid, uuid, text), public.voter_summary(uuid, uuid, uuid),
  public.voter_set_note(uuid, text, text, text) to authenticated;
