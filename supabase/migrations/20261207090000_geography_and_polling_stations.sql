-- Geography and polling stations for Kerala Connect.
--
-- Two official datasets are kept apart on purpose:
--   * SEC (State Election Commission) local-body polling stations, which belong to a ward.
--   * ECI / CEO Kerala Assembly polling-station parts, which belong to an Assembly Constituency.
-- They are only linked through ward_polling_station_mappings, many-to-many, with a
-- verification status. Nothing here stores individual voters.

create type public.geo_verification as enum ('verified', 'unverified', 'candidate', 'rejected');
create type public.geo_dataset as enum ('SEC_LOCAL_BODY', 'ECI_ASSEMBLY');

-- Where every record came from.
create table public.data_sources (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,                 -- e.g. SEC_EDAPPAL_PS
  publisher text not null,
  title text not null,
  url text,
  file_name text,
  publication_date date,                     -- null when the source does not show one
  accessed_on date not null,
  notes text not null default '',
  created_at timestamptz not null default now()
);

create table public.districts (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  name_ml text,
  eci_state_code text not null default 'S11',
  created_at timestamptz not null default now()
);

create table public.assembly_constituencies (
  id uuid primary key default gen_random_uuid(),
  district_id uuid not null references public.districts (id) on delete restrict,
  ac_number int not null unique check (ac_number between 1 and 140),
  name text not null,
  name_ml text,
  reservation text not null default 'General',
  pc_number int,
  pc_name text,
  source_id uuid references public.data_sources (id),
  created_at timestamptz not null default now()
);
create index on public.assembly_constituencies (district_id);
create index on public.assembly_constituencies (source_id);

create table public.local_bodies (
  id uuid primary key default gen_random_uuid(),
  district_id uuid not null references public.districts (id) on delete restrict,
  sec_code text unique,                      -- e.g. G10094
  sec_code_status text not null default 'derived',
  name text not null,
  name_ml text,
  body_type text not null check (body_type in ('Grama Panchayat', 'Municipality', 'Corporation', 'Block Panchayat', 'District Panchayat')),
  block text,
  taluk text,
  ward_count int,
  source_id uuid references public.data_sources (id),
  created_at timestamptz not null default now()
);
create index on public.local_bodies (district_id);
create index on public.local_bodies (source_id);

-- A local body can straddle Assembly Constituencies, so this is many-to-many.
create table public.local_body_constituencies (
  local_body_id uuid not null references public.local_bodies (id) on delete cascade,
  ac_id uuid not null references public.assembly_constituencies (id) on delete cascade,
  status public.geo_verification not null default 'unverified',
  evidence text not null default '',
  source_id uuid references public.data_sources (id),
  primary key (local_body_id, ac_id)
);
create index on public.local_body_constituencies (ac_id);
create index on public.local_body_constituencies (source_id);

create table public.wards (
  id uuid primary key default gen_random_uuid(),
  local_body_id uuid not null references public.local_bodies (id) on delete restrict,
  ward_code text not null unique,            -- SEC code, e.g. G10094016
  ward_number int not null,
  ward_number_status text not null default 'derived',
  ward_name text not null,
  ward_name_ml text,
  is_current boolean not null default true,  -- false after a later delimitation replaces it
  status public.geo_verification not null default 'unverified',
  source_id uuid references public.data_sources (id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (local_body_id, ward_number, is_current)
);
create index on public.wards (source_id);

-- SEC local-body polling stations. Codes restart at 001 in every ward.
create table public.polling_stations (
  id uuid primary key default gen_random_uuid(),
  ward_id uuid not null references public.wards (id) on delete restrict,
  station_code text not null,
  station_name text not null,                -- verbatim from SEC
  building text,                             -- parsed from station_name
  room_or_side text,                         -- parsed from station_name
  status public.geo_verification not null default 'unverified',
  source_id uuid references public.data_sources (id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (ward_id, station_code)
);
create index on public.polling_stations (source_id);

-- ECI / CEO Kerala Assembly parts ("booths"). Never mixed with SEC codes.
create table public.ac_polling_parts (
  id uuid primary key default gen_random_uuid(),
  ac_id uuid not null references public.assembly_constituencies (id) on delete restrict,
  part_number int not null,
  polling_station_number int,
  polling_station_name_ml text,
  polling_station_name_en text,              -- transliteration unless an official English name is sourced
  address_ml text,
  station_type text,                         -- General / Male / Female
  auxiliary_station_count int not null default 0,
  local_body_id uuid references public.local_bodies (id),  -- as printed on the roll cover
  police_station text,
  post_office text,
  pincode text,
  status public.geo_verification not null default 'unverified',
  source_id uuid references public.data_sources (id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (ac_id, part_number)
);
create index on public.ac_polling_parts (local_body_id);
create index on public.ac_polling_parts (source_id);

create table public.ac_part_sections (
  id uuid primary key default gen_random_uuid(),
  part_id uuid not null references public.ac_polling_parts (id) on delete cascade,
  section_number int not null,
  section_name_ml text not null,
  section_name_en text,
  unique (part_id, section_number)
);

-- Ward <-> Assembly part. Many-to-many; 'verified' needs a reviewer and a source.
create table public.ward_polling_station_mappings (
  id uuid primary key default gen_random_uuid(),
  ward_id uuid not null references public.wards (id) on delete cascade,
  ac_part_id uuid not null references public.ac_polling_parts (id) on delete cascade,
  status public.geo_verification not null default 'unverified',
  evidence text not null default '',
  missing_evidence text not null default '',
  source_id uuid references public.data_sources (id),
  reviewed_by uuid references auth.users (id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (ward_id, ac_part_id),
  constraint verified_needs_review check (
    status <> 'verified' or (reviewed_by is not null and reviewed_at is not null and source_id is not null)
  )
);
create index on public.ward_polling_station_mappings (ac_part_id);
create index on public.ward_polling_station_mappings (source_id);
create index on public.ward_polling_station_mappings (reviewed_by);

-- Official roll PDFs: metadata and aggregate counts only. The file lives in the
-- private 'electoral-rolls' storage bucket or stays a link to the ECI portal.
create table public.electoral_roll_documents (
  id uuid primary key default gen_random_uuid(),
  ac_part_id uuid not null references public.ac_polling_parts (id) on delete restrict,
  revision_year int not null,
  roll_type text not null,                   -- e.g. 'SSR Draft Roll 2027'
  roll_identification text,                  -- e.g. 'Special Summary Revision'
  revision_label text,                       -- e.g. 'Revision1'
  qualifying_date date,
  published_date date,
  language text not null,
  with_images boolean not null default false,
  page_count int,
  file_name text,
  storage_path text,                         -- electoral-rolls/<ac>/<part>/<file>
  source_url text,
  sha256 text,
  electors_male int,
  electors_female int,
  electors_third_gender int,
  electors_total int,
  status public.geo_verification not null default 'unverified',
  source_id uuid references public.data_sources (id),
  uploaded_by uuid references auth.users (id) default auth.uid(),
  created_at timestamptz not null default now(),
  unique (ac_part_id, revision_year, roll_type, revision_label, language),
  constraint totals_add_up check (
    electors_total is null
    or electors_total = coalesce(electors_male, 0) + coalesce(electors_female, 0) + coalesce(electors_third_gender, 0)
  )
);
create index on public.electoral_roll_documents (source_id);
create index on public.electoral_roll_documents (uploaded_by);

create table public.import_history (
  id uuid primary key default gen_random_uuid(),
  dataset public.geo_dataset not null,
  source_id uuid references public.data_sources (id),
  local_body_id uuid references public.local_bodies (id),
  ac_id uuid references public.assembly_constituencies (id),
  status text not null default 'running' check (status in ('running', 'review', 'published', 'failed', 'rolled_back')),
  rows_in int not null default 0,
  rows_inserted int not null default 0,
  rows_updated int not null default 0,
  rows_flagged int not null default 0,
  notes text not null default '',
  imported_by uuid references auth.users (id) default auth.uid(),
  started_at timestamptz not null default now(),
  finished_at timestamptz
);
create index on public.import_history (source_id);
create index on public.import_history (local_body_id);
create index on public.import_history (ac_id);
create index on public.import_history (imported_by);

create table public.audit_logs (
  id bigint generated always as identity primary key,
  table_name text not null,
  record_id uuid,
  action text not null,
  old_row jsonb,
  new_row jsonb,
  actor uuid default auth.uid(),
  at timestamptz not null default now()
);
create index on public.audit_logs (table_name, record_id);
create index on public.audit_logs (at desc);

-- Audit + updated_at triggers.
create or replace function private.geo_audit()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.audit_logs (table_name, record_id, action, old_row, new_row)
  values (
    tg_table_name,
    case when tg_op = 'DELETE' then old.id else new.id end,
    tg_op,
    case when tg_op in ('UPDATE', 'DELETE') then to_jsonb(old) end,
    case when tg_op in ('INSERT', 'UPDATE') then to_jsonb(new) end
  );
  return coalesce(new, old);
end $$;

do $$
declare t text;
begin
  foreach t in array array['local_bodies', 'wards', 'polling_stations', 'ac_polling_parts',
                           'ward_polling_station_mappings', 'electoral_roll_documents'] loop
    execute format('create trigger %I_audit after insert or update or delete on public.%I
                    for each row execute function private.geo_audit()', t, t);
  end loop;
  foreach t in array array['wards', 'polling_stations', 'ac_polling_parts', 'ward_polling_station_mappings'] loop
    execute format('create trigger %I_touch before update on public.%I
                    for each row execute function private.touch_updated_at()', t, t);
  end loop;
end $$;

-- Row level security. Geography is readable by signed-in members; only the
-- State office can change it, see roll documents or read the audit log.
do $$
declare t text;
begin
  foreach t in array array['data_sources', 'districts', 'assembly_constituencies', 'local_bodies',
                           'local_body_constituencies', 'wards', 'polling_stations', 'ac_polling_parts',
                           'ac_part_sections', 'ward_polling_station_mappings'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy "Members read %s" on public.%I for select to authenticated using (true)', t, t);
    execute format('create policy "State office writes %s" on public.%I for all to authenticated
                    using ((select private.is_state_office())) with check ((select private.is_state_office()))', t, t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
  end loop;
  foreach t in array array['electoral_roll_documents', 'import_history'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy "State office manages %s" on public.%I for all to authenticated
                    using ((select private.is_state_office())) with check ((select private.is_state_office()))', t, t);
    execute format('grant select, insert, update on public.%I to authenticated', t);
  end loop;
end $$;

alter table public.audit_logs enable row level security;
create policy "State office reads audit log" on public.audit_logs
  for select to authenticated using ((select private.is_state_office()));
grant select on public.audit_logs to authenticated;

-- Private bucket for uploaded official roll PDFs.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('electoral-rolls', 'electoral-rolls', false, 20971520, array['application/pdf'])
on conflict (id) do nothing;

create policy "State office reads roll PDFs" on storage.objects
  for select to authenticated
  using (bucket_id = 'electoral-rolls' and (select private.is_state_office()));
create policy "State office uploads roll PDFs" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'electoral-rolls' and (select private.is_state_office()));
