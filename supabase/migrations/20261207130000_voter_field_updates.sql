-- Field updates on voters: what party workers record after meeting a voter.
--
-- * leaning: what the worker saw or heard from the voter in person. Never
--   guessed from a name, religion, caste or community. Five steps, from
--   supporter to opposed; empty means not assessed yet.
-- * status: where the voter is now (abroad, elsewhere in India, shifted for
--   good, died, duplicate entry). Empty means living here.
-- * needs: practical help for polling day and roll corrections.
-- * phone: optional mobile number for follow-up.
--
-- All of it stays in voter_field_notes, apart from the roll data, so a newer
-- roll never overwrites field work. Only area admins and the State office can
-- read or write it, through the functions below. Every change is audited.

-- 1. Columns ---------------------------------------------------------------

alter table public.voter_field_notes drop constraint if exists voter_field_notes_status_check;
alter table public.voter_field_notes
  add constraint voter_field_notes_status_check
    check (status in ('abroad', 'away', 'shifted', 'died', 'duplicate')),
  add column leaning text
    constraint voter_field_notes_leaning_check
    check (leaning in ('supporter', 'leaning_us', 'undecided', 'leaning_away', 'opposed')),
  add column needs text[] not null default '{}'
    constraint voter_field_notes_needs_check
    check (needs <@ array['transport', 'home_vote', 'correction', 'follow_up']::text[]),
  add column phone text
    constraint voter_field_notes_phone_check check (phone ~ '^[6-9][0-9]{9}$');

comment on column public.voter_field_notes.leaning is
  'Observed in person by a party worker. Never inferred from name, religion, caste or community.';

-- 2. Keep field updates when a booth is re-imported -------------------------

create or replace function public.import_roll(p_job_id uuid, p_payload jsonb)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  job public.roll_import_jobs;
  c jsonb := p_payload -> 'cover';
  ac_row public.assembly_constituencies;
  lb_id uuid;
  v_part_id uuid;
  roll_id uuid;
  n_voters int;
  n_houses int;
  n_notes int;
begin
  select * into job from public.roll_import_jobs where id = p_job_id for update;
  if job.id is null or job.status <> 'processing' then
    raise exception 'Job % is not being processed.', p_job_id;
  end if;
  if (c ->> 'ac_number')::int is distinct from job.ac_number
     or (c ->> 'part_number')::int is distinct from job.part_number then
    raise exception 'The roll cover says constituency % booth %, but the file name says % / %.',
      c ->> 'ac_number', c ->> 'part_number', job.ac_number, job.part_number;
  end if;
  select * into ac_row from public.assembly_constituencies where ac_number = job.ac_number;
  if ac_row.id is null then
    raise exception 'Constituency % is not set up in the app yet.', job.ac_number;
  end if;

  select id into lb_id from public.local_bodies
  where private.ml_norm(name_ml) = private.ml_norm(c ->> 'panchayat_ml') limit 1;

  insert into public.ac_polling_parts as p (ac_id, part_number, polling_station_number, polling_station_name_ml,
    address_ml, station_type, auxiliary_station_count, local_body_id, police_station, post_office, pincode, status)
  values (ac_row.id, job.part_number, (c ->> 'station_number')::int, c ->> 'station_name_ml',
    c ->> 'station_address_ml', c ->> 'station_type', coalesce((c ->> 'auxiliary_count')::int, 0), lb_id,
    c ->> 'police_station_ml', c ->> 'post_office_ml', c ->> 'pincode', 'unverified')
  on conflict (ac_id, part_number) do update set
    polling_station_number = coalesce(p.polling_station_number, excluded.polling_station_number),
    polling_station_name_ml = coalesce(p.polling_station_name_ml, excluded.polling_station_name_ml),
    address_ml = coalesce(p.address_ml, excluded.address_ml),
    station_type = coalesce(p.station_type, excluded.station_type),
    local_body_id = coalesce(p.local_body_id, excluded.local_body_id),
    police_station = coalesce(p.police_station, excluded.police_station),
    post_office = coalesce(p.post_office, excluded.post_office),
    pincode = coalesce(p.pincode, excluded.pincode)
  returning id into v_part_id;

  insert into public.ac_part_sections (part_id, section_number, section_name_ml)
  select v_part_id, (s ->> 'number')::int, s ->> 'name_ml'
  from jsonb_array_elements(coalesce(c -> 'sections', '[]')) s
  on conflict (part_id, section_number) do update set section_name_ml = excluded.section_name_ml;

  select id into roll_id from public.electoral_roll_documents
  where ac_part_id = v_part_id and file_name = job.file_name limit 1;
  if roll_id is null then
    insert into public.electoral_roll_documents (ac_part_id, revision_year, roll_type, roll_identification,
      revision_label, qualifying_date, published_date, language, with_images, page_count, file_name,
      storage_path, source_url, electors_male, electors_female, electors_third_gender, electors_total,
      status, uploaded_by)
    values (v_part_id, (c ->> 'revision_year')::int, c ->> 'roll_type', 'Special Summary Revision',
      c ->> 'revision_label', (c ->> 'qualifying_date')::date, (c ->> 'published_date')::date,
      coalesce(c ->> 'language', 'Malayalam'), true, (c ->> 'pages')::int, job.file_name,
      job.storage_path, 'https://voters.eci.gov.in/download-eroll?stateCode=S11',
      (c ->> 'male')::int, (c ->> 'female')::int, (c ->> 'third_gender')::int, (c ->> 'total')::int,
      'unverified', job.created_by)
    returning id into roll_id;
  else
    update public.electoral_roll_documents set
      storage_path = coalesce(storage_path, job.storage_path),
      page_count = coalesce(page_count, (c ->> 'pages')::int)
    where id = roll_id;
  end if;

  -- Field updates are matched back by voter ID (EPIC) after the reload.
  drop table if exists pg_temp._notes;
  create temporary table _notes on commit drop as
  select v.epic, n.leaning, n.status, n.needs, n.phone, n.employment, n.remark, n.updated_by, n.updated_at
  from public.voter_field_notes n join public.voters v on v.id = n.voter_id
  where v.ac_part_id = v_part_id and v.epic is not null;

  delete from public.voters where ac_part_id = v_part_id;
  delete from public.households where ac_part_id = v_part_id and is_guess;

  insert into public.households (ac_part_id, house_key, label_ml, house_no)
  select v_part_id, h ->> 0, h ->> 1, h ->> 2
  from jsonb_array_elements(p_payload -> 'households') h
  on conflict (ac_part_id, house_key) do nothing;

  insert into public.voters (ac_part_id, roll_document_id, section_number, serial_no, epic, name_ml,
    relation_type, relation_name_ml, house_raw, house_no, house_name_ml, age, gender, is_overseas, household_id)
  select v_part_id, roll_id, (x ->> 0)::int, (x ->> 1)::int, x ->> 2, x ->> 3, x ->> 4, x ->> 5,
         x ->> 7, x ->> 8, x ->> 9, (x ->> 10)::int, x ->> 11, (x ->> 0)::int = 999,
         (select h.id from public.households h where h.ac_part_id = v_part_id and h.house_key = x ->> 6)
  from jsonb_array_elements(p_payload -> 'voters') x;
  get diagnostics n_voters = row_count;

  insert into public.voter_field_notes (voter_id, leaning, status, needs, phone, employment, remark, updated_by, updated_at)
  select v.id, o.leaning, o.status, o.needs, o.phone, o.employment, o.remark, o.updated_by, o.updated_at
  from _notes o join public.voters v on v.ac_part_id = v_part_id and v.epic = o.epic
  on conflict (voter_id) do nothing;
  get diagnostics n_notes = row_count;

  select count(*) into n_houses from public.households where ac_part_id = v_part_id;

  update public.roll_import_jobs set
    status = 'done', voters_loaded = n_voters, households = n_houses, finished_at = now(),
    message = format('Loaded %s voters in %s families.%s%s', n_voters, n_houses,
      case when n_notes > 0 then format(' Kept %s field updates.', n_notes) else '' end,
      case when lb_id is null then ' Panchayat on the roll is not set up in the app yet.' else '' end)
  where id = p_job_id;
  return jsonb_build_object('part_id', v_part_id, 'roll_id', roll_id, 'voters', n_voters,
                            'households', n_houses, 'notes_kept', n_notes);
end $function$;

revoke execute on function public.import_roll(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.import_roll(uuid, jsonb) to service_role;

-- 3. Voter list with field updates and more filters ------------------------

drop function if exists public.voter_list(uuid, uuid, uuid, text, text, int, int, int, uuid, text, int, int);

create function public.voter_list(
  p_part_id uuid default null,
  p_local_body_id uuid default null,
  p_ward_id uuid default null,
  p_search text default null,
  p_gender text default null,
  p_age_min int default null,
  p_age_max int default null,
  p_section int default null,
  p_household_id uuid default null,
  p_status text default null,      -- a status, or 'none' for living here
  p_leaning text default null,     -- a leaning, or 'none' for not assessed
  p_need text default null,        -- one of the needs
  p_updated boolean default null,  -- true: updated by us, false: not yet
  p_has_phone boolean default null,
  p_limit int default 200,
  p_offset int default 0
) returns table (
  id uuid, ac_part_id uuid, part_number int, section_number int, serial_no int, epic text,
  name_ml text, relation_type text, relation_name_ml text, house_raw text, house_no text,
  house_name_ml text, age int, gender text, is_overseas boolean, household_id uuid,
  household_label text, ward_id uuid, ward_source text,
  leaning text, status text, needs text[], phone text, employment text, remark text,
  updated_at timestamptz, updated_by_name text, total_count bigint
) language plpgsql security definer set search_path = '' as $$
declare
  parts uuid[] := private.voter_part_ids();
  q text := nullif(private.ml_norm(p_search), '');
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
         f.leaning, f.status, coalesce(f.needs, '{}'), f.phone, f.employment, f.remark,
         f.updated_at, m.full_name, count(*) over ()
  from public.voters v
  join public.ac_polling_parts p on p.id = v.ac_part_id
  left join public.households h on h.id = v.household_id
  left join public.voter_field_notes f on f.voter_id = v.id
  left join public.members m on m.user_id = f.updated_by
  where v.ac_part_id = any (parts)
    and (p_part_id is null or v.ac_part_id = p_part_id)
    and (p_local_body_id is null or p.local_body_id = p_local_body_id)
    and (p_ward_id is null or v.ward_id = p_ward_id)
    and (q is null or private.ml_norm(v.name_ml) like '%' || q || '%'
         or private.ml_norm(v.relation_name_ml) like '%' || q || '%'
         or private.ml_norm(v.house_raw) like '%' || q || '%'
         or lower(v.epic) like q || '%' or v.serial_no::text = q
         or f.phone like q || '%')
    and (p_gender is null or v.gender = p_gender)
    and (p_age_min is null or v.age >= p_age_min)
    and (p_age_max is null or v.age <= p_age_max)
    and (p_section is null or v.section_number = p_section)
    and (p_household_id is null or v.household_id = p_household_id)
    and (p_status is null or (p_status = 'none' and f.status is null) or f.status = p_status)
    and (p_leaning is null or (p_leaning = 'none' and f.leaning is null) or f.leaning = p_leaning)
    and (p_need is null or p_need = any (f.needs))
    and (p_updated is null or (f.voter_id is not null) = p_updated)
    and (p_has_phone is null or (f.phone is not null) = p_has_phone)
  order by p.part_number, v.serial_no
  limit least(coalesce(p_limit, 200), 500) offset coalesce(p_offset, 0);
  get diagnostics n = row_count;
  insert into public.voter_access_log (action, ac_part_id, local_body_id, ward_id, filters, row_count)
  values ('list', p_part_id, p_local_body_id, p_ward_id, jsonb_strip_nulls(jsonb_build_object(
    'search', p_search, 'gender', p_gender, 'age_min', p_age_min, 'age_max', p_age_max,
    'section', p_section, 'household', p_household_id, 'status', p_status, 'leaning', p_leaning,
    'need', p_need, 'updated', p_updated, 'has_phone', p_has_phone, 'offset', p_offset)), n);
end $$;

-- 4. Families with update progress -----------------------------------------

drop function if exists public.voter_households(uuid, uuid, text);

create function public.voter_households(
  p_part_id uuid default null,
  p_local_body_id uuid default null,
  p_search text default null
) returns table (
  id uuid, ac_part_id uuid, part_number int, label_ml text, house_no text, is_guess boolean,
  members bigint, men bigint, women bigint, first_time bigint, oldest int,
  updated bigint, with_us bigint, undecided bigint, against bigint, follow_up bigint
) language plpgsql security definer set search_path = '' as $$
declare
  parts uuid[] := private.voter_part_ids();
  q text := nullif(private.ml_norm(p_search), '');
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
         count(f.voter_id) filter (where 'follow_up' = any (f.needs))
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
                    and private.ml_norm(x.name_ml) like '%' || q || '%'))
  group by h.id, p.part_number
  order by p.part_number, min(v.serial_no);
  get diagnostics n = row_count;
  insert into public.voter_access_log (action, ac_part_id, local_body_id, filters, row_count)
  values ('households', p_part_id, p_local_body_id, jsonb_strip_nulls(jsonb_build_object('search', p_search)), n);
end $$;

-- 5. Totals with field-work progress (counts only, no names) ---------------

drop function if exists public.voter_summary(uuid, uuid, uuid);

create function public.voter_summary(
  p_part_id uuid default null,
  p_local_body_id uuid default null,
  p_ward_id uuid default null
) returns table (
  total bigint, men bigint, women bigint, third_gender bigint, first_time bigint, seniors bigint,
  overseas bigint, households bigint, updated bigint,
  supporter bigint, leaning_us bigint, undecided bigint, leaning_away bigint, opposed bigint,
  abroad bigint, away bigint, shifted bigint, died bigint, duplicate bigint,
  transport bigint, home_vote bigint, correction bigint, follow_up bigint, with_phone bigint
)
language sql stable security definer set search_path = '' as $$
  select count(*), count(*) filter (where v.gender = 'male'), count(*) filter (where v.gender = 'female'),
         count(*) filter (where v.gender = 'third_gender'), count(*) filter (where v.age <= 21),
         count(*) filter (where v.age >= 60), count(*) filter (where v.is_overseas),
         count(distinct v.household_id), count(f.voter_id),
         count(*) filter (where f.leaning = 'supporter'), count(*) filter (where f.leaning = 'leaning_us'),
         count(*) filter (where f.leaning = 'undecided'), count(*) filter (where f.leaning = 'leaning_away'),
         count(*) filter (where f.leaning = 'opposed'),
         count(*) filter (where f.status = 'abroad'), count(*) filter (where f.status = 'away'),
         count(*) filter (where f.status = 'shifted'), count(*) filter (where f.status = 'died'),
         count(*) filter (where f.status = 'duplicate'),
         count(*) filter (where 'transport' = any (f.needs)), count(*) filter (where 'home_vote' = any (f.needs)),
         count(*) filter (where 'correction' = any (f.needs)), count(*) filter (where 'follow_up' = any (f.needs)),
         count(f.phone)
  from public.voters v
  join public.ac_polling_parts p on p.id = v.ac_part_id
  left join public.voter_field_notes f on f.voter_id = v.id
  where v.ac_part_id = any (private.voter_part_ids())
    and (p_part_id is null or v.ac_part_id = p_part_id)
    and (p_local_body_id is null or p.local_body_id = p_local_body_id)
    and (p_ward_id is null or v.ward_id = p_ward_id)
    and (p_part_id is not null or p_local_body_id is not null or p_ward_id is not null)
$$;

-- 6. Save a field update ----------------------------------------------------

drop function if exists public.voter_set_note(uuid, text, text, text);

create function public.voter_set_note(
  p_voter_id uuid,
  p_leaning text default null,
  p_status text default null,
  p_needs text[] default '{}',
  p_phone text default null,
  p_employment text default null,
  p_remark text default null
) returns void language plpgsql security definer set search_path = '' as $$
declare
  ph text := nullif(regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g'), '');
  lean text := nullif(p_leaning, '');
  st text := nullif(p_status, '');
  nd text[] := coalesce(array(select distinct x from unnest(coalesce(p_needs, '{}')) x where x <> '' order by 1), '{}');
  job text := nullif(trim(coalesce(p_employment, '')), '');
  rem text := trim(coalesce(p_remark, ''));
begin
  if not exists (select 1 from public.voters v where v.id = p_voter_id and v.ac_part_id = any (private.voter_part_ids())) then
    raise exception 'You can only change records in your own area.' using errcode = '42501';
  end if;
  if ph is not null and length(ph) = 12 and left(ph, 2) = '91' then ph := substr(ph, 3); end if;
  if ph is not null and ph !~ '^[6-9][0-9]{9}$' then
    raise exception 'Enter a 10-digit mobile number.' using errcode = '22023';
  end if;
  -- Nothing left: remove the update, so the voter shows as not updated.
  if lean is null and st is null and cardinality(nd) = 0 and ph is null and job is null and rem = '' then
    delete from public.voter_field_notes where voter_id = p_voter_id;
    return;
  end if;
  insert into public.voter_field_notes (voter_id, leaning, status, needs, phone, employment, remark, updated_by, updated_at)
  values (p_voter_id, lean, st, nd, ph, job, rem, auth.uid(), now())
  on conflict (voter_id) do update set
    leaning = excluded.leaning, status = excluded.status, needs = excluded.needs, phone = excluded.phone,
    employment = excluded.employment, remark = excluded.remark,
    updated_by = excluded.updated_by, updated_at = excluded.updated_at;
end $$;

revoke execute on function
  public.voter_list(uuid, uuid, uuid, text, text, int, int, int, uuid, text, text, text, boolean, boolean, int, int),
  public.voter_households(uuid, uuid, text), public.voter_summary(uuid, uuid, uuid),
  public.voter_set_note(uuid, text, text, text[], text, text, text) from public, anon;
grant execute on function
  public.voter_list(uuid, uuid, uuid, text, text, int, int, int, uuid, text, text, text, boolean, boolean, int, int),
  public.voter_households(uuid, uuid, text), public.voter_summary(uuid, uuid, uuid),
  public.voter_set_note(uuid, text, text, text[], text, text, text) to authenticated;
