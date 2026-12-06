-- Member management for secretaries: add, edit, transfer, status, committee
-- positions, and approving a membership application into a real member.
--
-- members and seats stay read-only to the app; every change goes through
-- these functions, which check on the server that the change is inside the
-- caller's own area (private.managed_unit_ids: the units they are secretary
-- of, and everything below them).

do $$ begin
  create type public.member_status as enum ('active', 'lapsed', 'deceased', 'removed');
exception when duplicate_object then null;
end $$;

alter table public.members
  add column if not exists status public.member_status not null default 'active',
  add column if not exists status_note text not null default '',
  add column if not exists updated_at timestamptz not null default now();

-- ------------------------------------------------------------------ helpers

-- '9846012345', '+91 98460 12345', '919846012345' -> '919846012345'
create or replace function private.normalize_phone(p text)
returns text language sql immutable set search_path = '' as $$
  select case
    when length(d) = 10 then '91' || d
    when length(d) = 12 and left(d, 2) = '91' then d
    else null
  end
  from (select regexp_replace(coalesce(p, ''), '[^0-9]', '', 'g') as d) x
$$;

-- The caller may change this member: their home branch, or any committee
-- they sit on, is inside the caller's area.
create or replace function private.can_manage_member(p_member uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.members m
    where m.id = p_member
      and (m.home_branch_id = any ((select private.managed_unit_ids())::text[])
           or exists (select 1 from public.seats s
                      where s.member_id = m.id
                        and s.unit_id = any ((select private.managed_unit_ids())::text[])))
  )
$$;

create or replace function private.require_managed_unit(p_unit text)
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if p_unit is null or not (p_unit = any ((select private.managed_unit_ids())::text[])) then
    raise exception 'You can only make changes in your own area.' using errcode = 'P0001';
  end if;
end $$;

create or replace function private.require_branch(p_unit text)
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.units where id = p_unit and level = 'branch') then
    raise exception 'Choose a branch.' using errcode = 'P0001';
  end if;
end $$;

-- Inserts the member and their branch seat. Callers check permissions.
create or replace function private.insert_member(
  p_full_name text, p_phone text, p_branch text, p_occupation text,
  p_member_since int, p_membership_number text
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_phone text := private.normalize_phone(p_phone);
  v_id uuid;
begin
  if coalesce(trim(p_full_name), '') = '' then
    raise exception 'Enter the member''s name.' using errcode = 'P0001';
  end if;
  if v_phone is null then
    raise exception 'Enter a 10-digit mobile number.' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.members where phone = v_phone) then
    raise exception 'A member with this mobile number is already on the rolls.' using errcode = 'P0001';
  end if;
  if nullif(trim(p_membership_number), '') is not null
     and exists (select 1 from public.members where membership_number = trim(p_membership_number)) then
    raise exception 'This membership number is already in use.' using errcode = 'P0001';
  end if;
  insert into public.members (full_name, phone, occupation, member_since, home_branch_id,
                              membership_number, is_demo)
  values (trim(p_full_name), v_phone, coalesce(trim(p_occupation), ''),
          coalesce(p_member_since, extract(year from now())::int), p_branch,
          nullif(trim(p_membership_number), ''), false)
  returning id into v_id;
  insert into public.seats (unit_id, member_id, role) values (p_branch, v_id, 'member');
  -- Already signed in once with this number: link the account now.
  update public.members m set user_id = u.id
    from auth.users u
   where m.id = v_id and u.phone = v_phone and m.user_id is null
     and not exists (select 1 from public.members x where x.user_id = u.id);
  return v_id;
end $$;

-- ------------------------------------------------------------ the actions

create or replace function public.add_member(
  p_full_name text, p_phone text, p_branch_id text,
  p_occupation text default '', p_member_since int default null,
  p_membership_number text default null
) returns uuid language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_branch(p_branch_id);
  perform private.require_managed_unit(p_branch_id);
  return private.insert_member(p_full_name, p_phone, p_branch_id, p_occupation,
                               p_member_since, p_membership_number);
end $$;

create or replace function public.update_member(
  p_member_id uuid, p_full_name text, p_phone text, p_occupation text,
  p_member_since int, p_membership_number text
) returns void language plpgsql security definer set search_path = '' as $$
declare
  v_phone text := private.normalize_phone(p_phone);
begin
  if not private.can_manage_member(p_member_id) then
    raise exception 'You can only change members in your own area.' using errcode = 'P0001';
  end if;
  if coalesce(trim(p_full_name), '') = '' then
    raise exception 'Enter the member''s name.' using errcode = 'P0001';
  end if;
  if v_phone is null then
    raise exception 'Enter a 10-digit mobile number.' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.members where phone = v_phone and id <> p_member_id) then
    raise exception 'Another member already has this mobile number.' using errcode = 'P0001';
  end if;
  if nullif(trim(p_membership_number), '') is not null
     and exists (select 1 from public.members
                 where membership_number = trim(p_membership_number) and id <> p_member_id) then
    raise exception 'This membership number is already in use.' using errcode = 'P0001';
  end if;
  update public.members
     set full_name = trim(p_full_name),
         phone = v_phone,
         occupation = coalesce(trim(p_occupation), ''),
         member_since = coalesce(p_member_since, member_since),
         membership_number = nullif(trim(p_membership_number), ''),
         updated_at = now()
   where id = p_member_id;
end $$;

-- Moves a member's home branch. Committee positions elsewhere are kept.
create or replace function public.transfer_member(p_member_id uuid, p_to_branch_id text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_from text;
begin
  if not private.can_manage_member(p_member_id) then
    raise exception 'You can only transfer members in your own area.' using errcode = 'P0001';
  end if;
  perform private.require_branch(p_to_branch_id);
  select home_branch_id into v_from from public.members where id = p_member_id;
  if v_from = p_to_branch_id then
    raise exception 'The member is already in this branch.' using errcode = 'P0001';
  end if;
  delete from public.seats where unit_id = v_from and member_id = p_member_id;
  update public.members set home_branch_id = p_to_branch_id, updated_at = now()
   where id = p_member_id;
  insert into public.seats (unit_id, member_id, role) values (p_to_branch_id, p_member_id, 'member')
  on conflict (unit_id, member_id) do nothing;
end $$;

-- Lapsed, deceased or removed members leave every committee; the record
-- stays. Making someone active again puts them back in their branch.
create or replace function public.set_member_status(
  p_member_id uuid, p_status public.member_status, p_note text default ''
) returns void language plpgsql security definer set search_path = '' as $$
declare
  v_branch text;
begin
  if not private.can_manage_member(p_member_id) then
    raise exception 'You can only change members in your own area.' using errcode = 'P0001';
  end if;
  if p_member_id = (select private.my_member_id()) then
    raise exception 'You cannot change your own membership status.' using errcode = 'P0001';
  end if;
  update public.members set status = p_status, status_note = coalesce(p_note, ''), updated_at = now()
   where id = p_member_id
  returning home_branch_id into v_branch;
  if p_status = 'active' then
    insert into public.seats (unit_id, member_id, role) values (v_branch, p_member_id, 'member')
    on conflict (unit_id, member_id) do nothing;
  else
    delete from public.seats where member_id = p_member_id;
  end if;
end $$;

-- Puts a member on a committee, or changes their position on it. A new
-- secretary takes over: the previous one stays on as a committee member.
create or replace function public.set_seat(
  p_unit_id text, p_member_id uuid, p_role public.committee_role
) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_managed_unit(p_unit_id);
  if not exists (select 1 from public.members where id = p_member_id and status = 'active') then
    raise exception 'Only active members can hold a position.' using errcode = 'P0001';
  end if;
  -- The secretary of your own committee is chosen with the committee above.
  if p_unit_id = any ((select private.my_secretary_unit_ids())::text[])
     and (p_role = 'secretary' or exists (
           select 1 from public.seats
           where unit_id = p_unit_id and member_id = p_member_id and role = 'secretary')) then
    raise exception 'The committee above records a change of secretary here.' using errcode = 'P0001';
  end if;
  if p_role = 'secretary' then
    update public.seats set role = 'member'
     where unit_id = p_unit_id and role = 'secretary' and member_id <> p_member_id;
  end if;
  insert into public.seats (unit_id, member_id, role) values (p_unit_id, p_member_id, p_role)
  on conflict (unit_id, member_id) do update set role = excluded.role;
end $$;

-- Takes a member off a committee (not out of their own branch: use a
-- transfer or a status change for that).
create or replace function public.remove_seat(p_unit_id text, p_member_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_managed_unit(p_unit_id);
  if exists (select 1 from public.members where id = p_member_id and home_branch_id = p_unit_id) then
    raise exception 'This is the member''s own branch. Transfer them or change their status instead.'
      using errcode = 'P0001';
  end if;
  if p_unit_id = any ((select private.my_secretary_unit_ids())::text[])
     and exists (select 1 from public.seats
                 where unit_id = p_unit_id and member_id = p_member_id and role = 'secretary') then
    raise exception 'The committee above records a change of secretary here.' using errcode = 'P0001';
  end if;
  delete from public.seats where unit_id = p_unit_id and member_id = p_member_id;
end $$;

-- Approves an application. A new member is put on the rolls of the branch
-- they applied to; a renewal makes the matching member active again. A
-- join from a number that already belongs to an active member is refused;
-- a former member joining again becomes active in the new branch.
create or replace function public.approve_application(p_application_id uuid, p_note text default '')
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  a public.membership_applications;
  v_member uuid;
  v_status public.member_status;
  v_name text;
begin
  select * into a from public.membership_applications where id = p_application_id for update;
  if not found then
    raise exception 'Application not found.' using errcode = 'P0001';
  end if;
  perform private.require_managed_unit(a.branch_id);
  if a.status <> 'pending' then
    raise exception 'This application has already been decided.' using errcode = 'P0001';
  end if;
  if a.kind = 'join' then
    select id, status, full_name into v_member, v_status, v_name
      from public.members where phone = private.normalize_phone(a.phone);
    if v_member is null then
      v_member := private.insert_member(a.full_name, a.phone, a.branch_id, a.occupation, null, null);
    elsif v_status = 'active' then
      raise exception 'This mobile number already belongs to a member (%). Check with the applicant.', v_name
        using errcode = 'P0001';
    else
      update public.members set status = 'active', status_note = '', home_branch_id = a.branch_id,
                                updated_at = now()
       where id = v_member;
      insert into public.seats (unit_id, member_id, role) values (a.branch_id, v_member, 'member')
      on conflict (unit_id, member_id) do nothing;
    end if;
  else
    select id into v_member from public.members
     where membership_number = nullif(trim(a.membership_number), '')
        or phone = private.normalize_phone(a.phone)
     limit 1;
    if v_member is not null then
      update public.members set status = 'active', updated_at = now() where id = v_member;
      insert into public.seats (unit_id, member_id, role)
      select home_branch_id, id, 'member' from public.members where id = v_member
      on conflict (unit_id, member_id) do nothing;
    end if;
  end if;
  -- decided_by refers to members(id), not the login account.
  update public.membership_applications
     set status = 'approved', decision_note = coalesce(p_note, ''), decided_by = (select private.my_member_id())
   where id = p_application_id;
  return v_member;
end $$;

revoke all on function public.add_member(text, text, text, text, int, text) from public, anon;
revoke all on function public.update_member(uuid, text, text, text, int, text) from public, anon;
revoke all on function public.transfer_member(uuid, text) from public, anon;
revoke all on function public.set_member_status(uuid, public.member_status, text) from public, anon;
revoke all on function public.set_seat(text, uuid, public.committee_role) from public, anon;
revoke all on function public.remove_seat(text, uuid) from public, anon;
revoke all on function public.approve_application(uuid, text) from public, anon;
grant execute on function public.add_member(text, text, text, text, int, text) to authenticated;
grant execute on function public.update_member(uuid, text, text, text, int, text) to authenticated;
grant execute on function public.transfer_member(uuid, text) to authenticated;
grant execute on function public.set_member_status(uuid, public.member_status, text) to authenticated;
grant execute on function public.set_seat(text, uuid, public.committee_role) to authenticated;
grant execute on function public.remove_seat(text, uuid) to authenticated;
grant execute on function public.approve_application(uuid, text) to authenticated;
