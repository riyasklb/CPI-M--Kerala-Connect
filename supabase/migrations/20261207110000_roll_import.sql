-- Bulk roll import.
--
-- 1. Area admins upload roll PDFs from the app; each upload adds a row to
--    roll_import_jobs ("queued").
-- 2. A worker (GitHub Actions, tools/voter_import/import_worker.py) reads each
--    PDF with poppler, checks the voter count against the roll's own totals,
--    and calls import_roll(), which creates or updates the booth, its sections,
--    the roll document, voters and likely households, in one transaction.
--    Only the worker (service_role) may call import_roll().
-- 3. Field notes survive a newer roll for the same booth: they move to the new
--    entry with the same voter ID (EPIC).

-- Malayalam text in one form for matching: NFC (ോ as one letter, not േ + ാ),
-- atomic chillu letters (ൽ, not ല് + joiner), no joiners, lower case.
create or replace function private.ml_norm(t text)
returns text language sql immutable parallel safe set search_path = '' as $$
  select lower(replace(replace(
    replace(replace(replace(replace(replace(replace(normalize(coalesce(t, ''), nfc),
      'ല്' || chr(8205), 'ൽ'), 'ന്' || chr(8205), 'ൻ'), 'ര്' || chr(8205), 'ർ'),
      'ള്' || chr(8205), 'ൾ'), 'ണ്' || chr(8205), 'ൺ'), 'ക്' || chr(8205), 'ൿ'),
    chr(8205), ''), chr(8204), ''))
$$;

-- Voters loaded before this change hold vowel signs in two parts: fix them.
update public.voters set
  name_ml = normalize(name_ml, nfc),
  relation_name_ml = normalize(relation_name_ml, nfc),
  house_raw = normalize(house_raw, nfc),
  house_name_ml = normalize(house_name_ml, nfc);
update public.households set label_ml = normalize(label_ml, nfc);
update public.ac_part_sections set section_name_ml = normalize(section_name_ml, nfc);

-- ------------------------------------------------------------------ jobs

create table public.roll_import_jobs (
  id uuid primary key default gen_random_uuid(),
  ac_number int not null,
  part_number int not null,
  file_name text not null,
  storage_path text not null unique,
  status text not null default 'queued'
    check (status in ('queued', 'processing', 'done', 'failed', 'needs_review')),
  message text not null default '',
  voters_loaded int,
  households int,
  attempts int not null default 0,
  created_by uuid references auth.users (id) default auth.uid(),
  created_at timestamptz not null default now(),
  started_at timestamptz,
  finished_at timestamptz
);
create index on public.roll_import_jobs (status, created_at);
create index on public.roll_import_jobs (created_by);

-- Constituency numbers the caller may upload for: their constituency roles,
-- constituencies of their local bodies, or every constituency for the State office.
create or replace function private.geo_ac_numbers()
returns int[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct a.ac_number), '{}')
  from public.assembly_constituencies a
  where private.is_state_office()
     or a.id = any (private.geo_ac_ids(false))
     or exists (select 1 from public.local_body_constituencies l
                where l.ac_id = a.id and l.local_body_id = any (private.geo_local_body_ids(false)))
$$;
revoke execute on function private.geo_ac_numbers() from public, anon;
grant execute on function private.geo_ac_numbers() to authenticated;

alter table public.roll_import_jobs enable row level security;
create policy "Area admins see imports in their constituencies" on public.roll_import_jobs
  for select to authenticated
  using (created_by = (select auth.uid()) or ac_number = any ((select private.geo_ac_numbers())::int[]));
create policy "Area admins queue imports in their constituencies" on public.roll_import_jobs
  for insert to authenticated
  with check (created_by = (select auth.uid()) and status = 'queued'
              and ac_number = any ((select private.geo_ac_numbers())::int[]));
grant select, insert on public.roll_import_jobs to authenticated;

-- PDFs for booths that do not exist yet: allowed by constituency number.
create policy "Area admins upload roll PDFs for their constituencies" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'electoral-rolls'
              and (storage.foldername(name))[1] = any (
                    select n::text from unnest((select private.geo_ac_numbers())::int[]) as n));

-- ------------------------------------------------------------ the import

create or replace function public.import_roll(p_job_id uuid, p_payload jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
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

  -- Keep field notes by voter ID, replace this booth's voters, put notes back.
  drop table if exists pg_temp._notes;
  create temporary table _notes on commit drop as
  select v.epic, n.status, n.employment, n.remark, n.updated_by, n.updated_at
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

  insert into public.voter_field_notes (voter_id, status, employment, remark, updated_by, updated_at)
  select v.id, o.status, o.employment, o.remark, o.updated_by, o.updated_at
  from _notes o join public.voters v on v.ac_part_id = v_part_id and v.epic = o.epic
  on conflict (voter_id) do nothing;
  get diagnostics n_notes = row_count;

  select count(*) into n_houses from public.households where ac_part_id = v_part_id;

  update public.roll_import_jobs set
    status = 'done', voters_loaded = n_voters, households = n_houses, finished_at = now(),
    message = format('Loaded %s voters in %s families.%s%s', n_voters, n_houses,
      case when n_notes > 0 then format(' Kept %s field notes.', n_notes) else '' end,
      case when lb_id is null then ' Panchayat on the roll is not set up in the app yet.' else '' end)
  where id = p_job_id;
  return jsonb_build_object('part_id', v_part_id, 'roll_id', roll_id, 'voters', n_voters,
                            'households', n_houses, 'notes_kept', n_notes);
end $$;

revoke execute on function public.import_roll(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.import_roll(uuid, jsonb) to service_role;

-- ------------------------------------------- search with normalised text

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
         f.status, f.employment, f.remark, count(*) over ()
  from public.voters v
  join public.ac_polling_parts p on p.id = v.ac_part_id
  left join public.households h on h.id = v.household_id
  left join public.voter_field_notes f on f.voter_id = v.id
  where v.ac_part_id = any (parts)
    and (p_part_id is null or v.ac_part_id = p_part_id)
    and (p_local_body_id is null or p.local_body_id = p_local_body_id)
    and (p_ward_id is null or v.ward_id = p_ward_id)
    and (q is null or private.ml_norm(v.name_ml) like '%' || q || '%'
         or private.ml_norm(v.relation_name_ml) like '%' || q || '%'
         or private.ml_norm(v.house_raw) like '%' || q || '%'
         or lower(v.epic) like q || '%' or v.serial_no::text = q)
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

create or replace function public.voter_households(
  p_part_id uuid default null,
  p_local_body_id uuid default null,
  p_search text default null
) returns table (
  id uuid, ac_part_id uuid, part_number int, label_ml text, house_no text, is_guess boolean,
  members bigint, men bigint, women bigint, first_time bigint, oldest int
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
         count(v.id) filter (where v.age <= 21), max(v.age)
  from public.households h
  join public.ac_polling_parts p on p.id = h.ac_part_id
  join public.voters v on v.household_id = h.id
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
