-- DYFI / SFI "My profile", like the party profile: a photo and the
-- person's own details, which they fill in themselves (all optional).
-- Name and mobile stay with the unit secretary (the mobile is the login).
-- Who sees the details: the person, and the office-bearers of their unit and
-- of the committee just above it (the same people who see a unit's members),
-- the same as "only you and your secretaries" in the party.

alter table public.mass_org_people add column if not exists photo_path text;

create table if not exists public.mass_org_person_details (
  person_id uuid primary key references public.mass_org_people(id) on delete cascade,
  birth_date date,
  gender text not null default '' check (gender in ('', 'male', 'female', 'other')),
  blood_group text not null default '' check (blood_group in ('', 'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-')),
  occupation text not null default '',
  education text not null default '',
  email text not null default '',
  address text not null default '',
  updated_at timestamptz not null default now()
);
alter table public.mass_org_person_details enable row level security;

-- The person, or an office-bearer of a unit / committee they belong to or of
-- the committee just above it.
create or replace function private.mo_can_see_details(p_person uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select p_person = (select private.mo_my_person_id())
      or exists (
        select 1 from public.mass_org_roles r
         where r.person_id = p_person and r.ended_on is null
           and r.unit_id = any ((select private.mo_member_unit_ids())::text[]))
$$;
revoke all on function private.mo_can_see_details(uuid) from public, anon;
-- Used by the policy below, which runs as the signed-in user.
grant execute on function private.mo_can_see_details(uuid) to authenticated;

drop policy if exists "Details: the person and their secretaries" on public.mass_org_person_details;
create policy "Details: the person and their secretaries" on public.mass_org_person_details
  for select to authenticated
  using ((select private.mo_can_see_details(person_id)));

grant select on public.mass_org_person_details to authenticated;

create or replace function public.mo_update_my_profile(
  p_birth date default null,
  p_gender text default '',
  p_blood text default '',
  p_occupation text default '',
  p_education text default '',
  p_email text default '',
  p_address text default '')
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.mo_my_person_id();
  v_email text := btrim(coalesce(p_email, ''));
begin
  if me is null then raise exception 'Sign in again and try.' using errcode = 'P0001'; end if;
  if coalesce(p_gender, '') not in ('', 'male', 'female', 'other') then
    raise exception 'Choose Male, Female or Others.' using errcode = 'P0001';
  end if;
  if coalesce(p_blood, '') not in ('', 'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-') then
    raise exception 'Choose a blood group from the list.' using errcode = 'P0001';
  end if;
  if v_email <> '' and v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'Check the email address.' using errcode = 'P0001';
  end if;
  if p_birth is not null and (p_birth > (current_date - interval '18 years')::date or p_birth < date '1940-01-01') then
    raise exception 'The date of birth must be of someone 18 or over.' using errcode = 'P0001';
  end if;
  insert into public.mass_org_person_details as d
         (person_id, birth_date, gender, blood_group, occupation, education, email, address, updated_at)
  values (me, p_birth, coalesce(p_gender, ''), coalesce(p_blood, ''), left(btrim(coalesce(p_occupation, '')), 120),
          left(btrim(coalesce(p_education, '')), 120), left(v_email, 120), left(btrim(coalesce(p_address, '')), 300), now())
  on conflict (person_id) do update
     set birth_date = excluded.birth_date, gender = excluded.gender, blood_group = excluded.blood_group,
         occupation = excluded.occupation, education = excluded.education, email = excluded.email,
         address = excluded.address, updated_at = now();
end $$;

-- The photo: a file in the private bucket "mass-org-people", in a folder
-- named after the person. Null removes it.
create or replace function public.mo_set_my_photo(p_path text)
returns void
language plpgsql security definer set search_path = ''
as $$
declare me uuid := private.mo_my_person_id();
begin
  if me is null then raise exception 'Sign in again and try.' using errcode = 'P0001'; end if;
  if p_path is not null and p_path not like me::text || '/%' then
    raise exception 'Photo not found.' using errcode = 'P0001';
  end if;
  update public.mass_org_people set photo_path = p_path, updated_at = now() where id = me;
end $$;

revoke all on function public.mo_update_my_profile(date, text, text, text, text, text, text) from public, anon;
revoke all on function public.mo_set_my_photo(text) from public, anon;
grant execute on function public.mo_update_my_profile(date, text, text, text, text, text, text) to authenticated;
grant execute on function public.mo_set_my_photo(text) to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('mass-org-people', 'mass-org-people', false, 3145728, array['image/jpeg', 'image/png', 'image/webp', 'image/heic'])
on conflict (id) do nothing;

-- Upload, replace and remove: only in one's own folder.
drop policy if exists "DYFI/SFI photos: own folder add" on storage.objects;
create policy "DYFI/SFI photos: own folder add" on storage.objects for insert to authenticated
  with check (bucket_id = 'mass-org-people'
              and (storage.foldername(name))[1] = (select private.mo_my_person_id())::text);
drop policy if exists "DYFI/SFI photos: own folder replace" on storage.objects;
create policy "DYFI/SFI photos: own folder replace" on storage.objects for update to authenticated
  using (bucket_id = 'mass-org-people'
         and (storage.foldername(name))[1] = (select private.mo_my_person_id())::text);
drop policy if exists "DYFI/SFI photos: own folder remove" on storage.objects;
create policy "DYFI/SFI photos: own folder remove" on storage.objects for delete to authenticated
  using (bucket_id = 'mass-org-people'
         and (storage.foldername(name))[1] = (select private.mo_my_person_id())::text);
-- Seen by whoever may see the person (the people rules decide).
drop policy if exists "DYFI/SFI photos: who can see the person" on storage.objects;
create policy "DYFI/SFI photos: who can see the person" on storage.objects for select to authenticated
  using (bucket_id = 'mass-org-people'
         and exists (select 1 from public.mass_org_people p
                      where p.id::text = (storage.foldername(name))[1]));
