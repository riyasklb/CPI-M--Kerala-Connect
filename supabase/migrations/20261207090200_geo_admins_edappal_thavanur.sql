-- Who manages geography below the State office.
--   * Nasar: Edappal Grama Panchayat. Edits wards, SEC stations, Edappal booths and their roll PDFs.
--   * Arif:  Thavanur Assembly Constituency (47). Everything Nasar can do, for every local body
--            linked to Thavanur, plus all AC 47 booths. Arif can also mark records 'verified'.
-- The State office keeps full control. Test logins (OTP 123456 once added in the Supabase dashboard):
--   Nasar 9000000008, Arif 9000000009.

create table public.geo_admins (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references public.members (id) on delete cascade,
  scope text not null check (scope in ('local_body', 'assembly_constituency')),
  local_body_id uuid references public.local_bodies (id) on delete cascade,
  ac_id uuid references public.assembly_constituencies (id) on delete cascade,
  can_verify boolean not null default false,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  constraint geo_admin_scope_target check (
    (scope = 'local_body' and local_body_id is not null and ac_id is null)
    or (scope = 'assembly_constituency' and ac_id is not null and local_body_id is null)
  ),
  unique (member_id, local_body_id, ac_id)
);
create index on public.geo_admins (member_id);
create index on public.geo_admins (local_body_id);
create index on public.geo_admins (ac_id);

-- Scope helpers. p_verify = true returns only scopes where the caller may verify.
create or replace function private.geo_ac_ids(p_verify boolean default false)
returns uuid[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct g.ac_id), '{}')
  from public.geo_admins g
  where g.member_id = (select private.my_member_id()) and g.active
    and g.scope = 'assembly_constituency' and (g.can_verify or not p_verify)
$$;

create or replace function private.geo_local_body_ids(p_verify boolean default false)
returns uuid[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct x.id), '{}') from (
    select g.local_body_id as id
    from public.geo_admins g
    where g.member_id = (select private.my_member_id()) and g.active
      and g.scope = 'local_body' and (g.can_verify or not p_verify)
    union
    select lbc.local_body_id
    from public.local_body_constituencies lbc
    where lbc.ac_id = any (private.geo_ac_ids(p_verify))
  ) x where x.id is not null
$$;

create or replace function private.geo_ward_ids(p_verify boolean default false)
returns uuid[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(w.id), '{}') from public.wards w
  where w.local_body_id = any (private.geo_local_body_ids(p_verify))
$$;

create or replace function private.geo_part_ids(p_verify boolean default false)
returns uuid[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(p.id), '{}') from public.ac_polling_parts p
  where p.ac_id = any (private.geo_ac_ids(p_verify))
     or p.local_body_id = any (private.geo_local_body_ids(p_verify))
$$;

-- Roll PDFs are stored as <ac_number>/<part_number>/<file>.pdf.
create or replace function private.can_use_roll_path(p_name text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.ac_polling_parts p
    join public.assembly_constituencies ac on ac.id = p.ac_id
    where ac.ac_number::text = (storage.foldername(p_name))[1]
      and p.part_number::text = (storage.foldername(p_name))[2]
      and p.id = any (private.geo_part_ids(false))
  )
$$;

revoke execute on function private.geo_ac_ids(boolean), private.geo_local_body_ids(boolean),
  private.geo_ward_ids(boolean), private.geo_part_ids(boolean), private.can_use_roll_path(text)
  from public, anon;
grant execute on function private.geo_ac_ids(boolean), private.geo_local_body_ids(boolean),
  private.geo_ward_ids(boolean), private.geo_part_ids(boolean), private.can_use_roll_path(text)
  to authenticated;

-- Only the State office or a verifier for that area may save a row as 'verified'
-- (so a non-verifier who edits a verified row must set it back to 'unverified').
-- Reviewer and time are stamped automatically on mappings.
create or replace function private.geo_guard_verified()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  ok boolean;
  j jsonb := to_jsonb(new);
begin
  -- Migrations and server-side imports run without a signed-in user.
  if auth.uid() is null or new.status is distinct from 'verified' then
    return new;
  end if;
  ok := private.is_state_office() or case tg_table_name
    when 'wards' then (j->>'local_body_id')::uuid = any (private.geo_local_body_ids(true))
    when 'polling_stations' then (j->>'ward_id')::uuid = any (private.geo_ward_ids(true))
    when 'ac_polling_parts' then (j->>'ac_id')::uuid = any (private.geo_ac_ids(true))
                               or (j->>'local_body_id')::uuid = any (private.geo_local_body_ids(true))
    when 'electoral_roll_documents' then (j->>'ac_part_id')::uuid = any (private.geo_part_ids(true))
    when 'ward_polling_station_mappings' then (j->>'ward_id')::uuid = any (private.geo_ward_ids(true))
                                            or (j->>'ac_part_id')::uuid = any (private.geo_part_ids(true))
    else false end;
  if not coalesce(ok, false) then
    raise exception 'Only a verifier for this area can mark it verified.' using errcode = 'P0001';
  end if;
  if tg_table_name = 'ward_polling_station_mappings' then
    new := jsonb_populate_record(new, jsonb_build_object(
      'reviewed_by', coalesce(j->>'reviewed_by', auth.uid()::text),
      'reviewed_at', coalesce(j->>'reviewed_at', now()::text)));
  end if;
  return new;
end $$;

do $$
declare t text;
begin
  foreach t in array array['wards', 'polling_stations', 'ac_polling_parts',
                           'electoral_roll_documents', 'ward_polling_station_mappings'] loop
    execute format('create trigger %I_guard_verified before insert or update on public.%I
                    for each row execute function private.geo_guard_verified()', t, t);
  end loop;
end $$;

-- Scoped write policies (added alongside the State office policies).
create policy "Area admins write wards" on public.wards for all to authenticated
  using (local_body_id = any ((select private.geo_local_body_ids())::uuid[])) with check (local_body_id = any ((select private.geo_local_body_ids())::uuid[]));
create policy "Area admins write polling stations" on public.polling_stations for all to authenticated
  using (ward_id = any ((select private.geo_ward_ids())::uuid[])) with check (ward_id = any ((select private.geo_ward_ids())::uuid[]));
create policy "Area admins write AC parts" on public.ac_polling_parts for all to authenticated
  using (id = any ((select private.geo_part_ids())::uuid[]))
  with check (ac_id = any ((select private.geo_ac_ids())::uuid[]) or local_body_id = any ((select private.geo_local_body_ids())::uuid[]));
create policy "Area admins write AC part sections" on public.ac_part_sections for all to authenticated
  using (part_id = any ((select private.geo_part_ids())::uuid[])) with check (part_id = any ((select private.geo_part_ids())::uuid[]));
create policy "Area admins write mappings" on public.ward_polling_station_mappings for all to authenticated
  using (ward_id = any ((select private.geo_ward_ids())::uuid[]) or ac_part_id = any ((select private.geo_part_ids())::uuid[]))
  with check (ward_id = any ((select private.geo_ward_ids())::uuid[]) or ac_part_id = any ((select private.geo_part_ids())::uuid[]));
create policy "Area admins manage roll documents" on public.electoral_roll_documents for all to authenticated
  using (ac_part_id = any ((select private.geo_part_ids())::uuid[])) with check (ac_part_id = any ((select private.geo_part_ids())::uuid[]));
create policy "Area admins log their imports" on public.import_history for all to authenticated
  using (imported_by = (select auth.uid()))
  with check (imported_by = (select auth.uid()) and (
    local_body_id = any ((select private.geo_local_body_ids())::uuid[]) or ac_id = any ((select private.geo_ac_ids())::uuid[])));

create policy "Area admins read roll PDFs" on storage.objects for select to authenticated
  using (bucket_id = 'electoral-rolls' and (select private.can_use_roll_path(name)));
create policy "Area admins upload roll PDFs" on storage.objects for insert to authenticated
  with check (bucket_id = 'electoral-rolls' and (select private.can_use_roll_path(name)));

alter table public.geo_admins enable row level security;
create policy "See own geography role" on public.geo_admins for select to authenticated
  using (member_id = (select private.my_member_id()) or (select private.is_state_office()));
create policy "State office assigns geography roles" on public.geo_admins for all to authenticated
  using ((select private.is_state_office())) with check ((select private.is_state_office()));
grant select, insert, update, delete on public.geo_admins to authenticated;

-- Nasar and Arif.
insert into public.members (full_name, phone, occupation, is_demo)
values ('Nasar', '919000000008', '', false),
       ('Arif', '919000000009', '', false)
on conflict (phone) do nothing;

insert into public.geo_admins (member_id, scope, local_body_id, can_verify)
select m.id, 'local_body', lb.id, false
from public.members m, public.local_bodies lb
where m.phone = '919000000008' and lb.sec_code = 'G10094';

insert into public.geo_admins (member_id, scope, ac_id, can_verify)
select m.id, 'assembly_constituency', ac.id, true
from public.members m, public.assembly_constituencies ac
where m.phone = '919000000009' and ac.ac_number = 47;
