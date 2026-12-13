-- Members keep their own profile: a photo, and details only they and their
-- secretaries see (email, address, blood group, education). Name, phone
-- and party details stay with the secretary.
alter table public.members
  add column if not exists photo_path text,
  add column if not exists email text not null default '',
  add column if not exists address text not null default '',
  add column if not exists blood_group text not null default '',
  add column if not exists education text not null default '';

grant select (photo_path) on public.members to authenticated;

-- Private bucket; files at <member_id>/<name>.jpg.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('member-photos', 'member-photos', false, 3145728,
        array['image/jpeg', 'image/png', 'image/webp', 'image/heic'])
on conflict (id) do nothing;

create or replace function private.can_edit_member_files(p_folder text)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare
  v_id uuid;
begin
  begin
    v_id := p_folder::uuid;
  exception when others then
    return false;
  end;
  return v_id = private.my_member_id() or private.can_manage_member(v_id);
end $$;

create policy "Signed-in members see member photos" on storage.objects
  for select to authenticated using (bucket_id = 'member-photos');
create policy "Members and their secretaries add photos" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'member-photos' and private.can_edit_member_files((storage.foldername(name))[1]));
create policy "Members and their secretaries replace photos" on storage.objects
  for update to authenticated
  using (bucket_id = 'member-photos' and private.can_edit_member_files((storage.foldername(name))[1]));
create policy "Members and their secretaries remove photos" on storage.objects
  for delete to authenticated
  using (bucket_id = 'member-photos' and private.can_edit_member_files((storage.foldername(name))[1]));

create or replace function public.set_member_photo(p_member uuid, p_path text)
returns text language plpgsql security definer set search_path = '' as $$
declare
  v_old text;
begin
  if not (p_member = private.my_member_id() or private.can_manage_member(p_member)) then
    raise exception 'Only the member and their secretaries change this photo.' using errcode = 'P0001';
  end if;
  if p_path is not null and left(p_path, length(p_member::text) + 1) <> p_member::text || '/' then
    raise exception 'This photo belongs to another member.' using errcode = 'P0001';
  end if;
  select photo_path into v_old from public.members where id = p_member;
  update public.members set photo_path = p_path, updated_at = now() where id = p_member;
  return v_old;
end $$;

create or replace function public.update_my_profile(
  p_occupation text, p_birth_date date, p_email text, p_address text, p_blood_group text, p_education text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := private.my_member_id();
  v_email text := lower(trim(coalesce(p_email, '')));
  v_blood text := upper(replace(trim(coalesce(p_blood_group, '')), ' ', ''));
begin
  if v_me is null then
    raise exception 'Sign in as a party member to change your profile.' using errcode = 'P0001';
  end if;
  if v_email <> '' and v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'Check the email address.' using errcode = 'P0001';
  end if;
  if v_blood <> '' and v_blood not in ('A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-') then
    raise exception 'Choose a blood group from the list.' using errcode = 'P0001';
  end if;
  if p_birth_date is not null and (p_birth_date > current_date - interval '15 years' or p_birth_date < date '1910-01-01') then
    raise exception 'Check the date of birth.' using errcode = 'P0001';
  end if;
  update public.members
     set occupation = left(trim(coalesce(p_occupation, '')), 80),
         birth_date = p_birth_date,
         email = left(v_email, 120),
         address = left(trim(coalesce(p_address, '')), 300),
         blood_group = v_blood,
         education = left(trim(coalesce(p_education, '')), 120),
         updated_at = now()
   where id = v_me;
end $$;

create or replace function public.member_details(p_member uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_m public.members;
begin
  if not (p_member = private.my_member_id() or private.can_manage_member(p_member) or private.is_state_office()) then
    return null;
  end if;
  select * into v_m from public.members where id = p_member;
  if v_m.id is null then return null; end if;
  return jsonb_build_object(
    'email', v_m.email,
    'address', v_m.address,
    'blood_group', v_m.blood_group,
    'education', v_m.education,
    'birth_date', v_m.birth_date,
    'updated_at', v_m.updated_at);
end $$;

revoke all on function public.set_member_photo(uuid, text) from public, anon;
revoke all on function public.update_my_profile(text, date, text, text, text, text) from public, anon;
revoke all on function public.member_details(uuid) from public, anon;
grant execute on function public.set_member_photo(uuid, text) to authenticated;
grant execute on function public.update_my_profile(text, date, text, text, text, text) to authenticated;
grant execute on function public.member_details(uuid) to authenticated;
