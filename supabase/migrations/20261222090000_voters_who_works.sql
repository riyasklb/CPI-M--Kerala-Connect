-- Voters plan, step 1: who works on voters (22 Dec 2026).
-- * Voter details are changed only by the branch secretary, ONE voter admin of
--   that branch, and the booth secretary (whole booth). The local secretary,
--   area, district and the State office look only. Electoral admins keep what
--   they had (roll checks only).
-- * The voter admin is chosen by the branch's own secretary (or, for a branch
--   with no secretary, its local secretary; the State office always), from the
--   members of that branch. Choosing a new one ends the earlier one's access.
-- * New job: booth secretary, one per booth, chosen by the local secretary.

-- ---------------------------------------------------------------- booth secretaries
create table if not exists public.booth_secretaries (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references public.members (id) on delete cascade,
  ac_part_id uuid not null references public.ac_polling_parts (id) on delete cascade,
  granted_by uuid references public.members (id) on delete set null,
  created_at timestamptz not null default now(),
  revoked_at timestamptz,
  revoked_by uuid references public.members (id) on delete set null,
  end_reason text
);
comment on table public.booth_secretaries is
  'One booth secretary per booth (polling part): sees and updates every voter of the booth. Chosen by the local secretary.';
create unique index if not exists booth_secretaries_one_active on public.booth_secretaries (ac_part_id) where revoked_at is null;
create index if not exists booth_secretaries_member on public.booth_secretaries (member_id) where revoked_at is null;
alter table public.booth_secretaries enable row level security;
revoke all on public.booth_secretaries from anon, authenticated;

-- Booths where I am the booth secretary (active member only).
create or replace function private.my_booth_part_ids()
 returns uuid[] language sql stable security definer set search_path to ''
as $$
  select coalesce(array_agg(distinct b.ac_part_id), '{}')
  from public.booth_secretaries b
  join public.members m on m.id = b.member_id
  where m.user_id = (select auth.uid()) and m.status = 'active' and b.revoked_at is null
$$;

-- Booths of a local committee: those with houses in its branches.
create or replace function private.local_booth_part_ids(p_local text)
 returns uuid[] language sql stable security definer set search_path to ''
as $$
  select coalesce(array_agg(distinct x.id), '{}') from (
    select v.ac_part_id as id from public.voters v
    join public.units b on b.id = v.branch_id
    where p_local = any (b.ancestors)
    union
    select r.ac_part_id from public.house_branch_rules r
    join public.units b on b.id = r.branch_id
    where p_local = any (b.ancestors)
  ) x
$$;

-- Local committees I am secretary of.
create or replace function private.my_local_secretary_ids()
 returns text[] language sql stable security definer set search_path to ''
as $$
  select coalesce(array_agg(u.id), '{}') from public.units u
  where u.level = 'local' and u.id = any (array(select unnest(private.my_secretary_unit_ids())))
$$;

-- The booth secretary sees the whole booth: it is one of "my full booths".
create or replace function private.voter_full_part_ids()
 returns uuid[] language sql stable security definer set search_path to ''
as $$
  select array(select distinct x from unnest(
    case when private.is_state_office()
         then (select coalesce(array_agg(id), '{}') from public.ac_polling_parts)
         else private.geo_part_ids(false) end
    || private.my_booth_part_ids()) x)
$$;

-- Booths where every voter may be changed: only the booth secretary's.
-- (Before: the State office.)
create or replace function private.visit_part_ids()
 returns uuid[] language sql stable security definer set search_path to ''
as $$
  select private.my_booth_part_ids()
$$;

-- House visits, notes and families: branch secretary or voter admin of the
-- voter's branch, or the booth secretary. No longer the local secretary.
create or replace function private.require_visit_change(p_voters uuid[])
 returns void language plpgsql stable security definer set search_path to ''
as $$
begin
  if exists (
    select 1 from public.voters v where v.id = any (p_voters)
      and not (v.ac_part_id = any (array(select unnest(private.visit_part_ids())))
        or coalesce(v.branch_id = any (array(select unnest(private.voter_branch_ids('{branch}')))), false))
  ) then
    raise exception 'Only the branch secretary, the branch''s voter admin or the booth secretary can change this voter.' using errcode = '42501';
  end if;
end $$;

create or replace function private.family_change(p_family uuid)
 returns uuid language plpgsql stable security definer set search_path to ''
as $$
declare v_part uuid := private.family_area(p_family);
begin
  perform private.require_visit_change(array(select v.id from public.voters v where v.household_id = p_family));
  if exists (
    select 1 from public.households h where h.id = p_family
      and not exists (select 1 from public.voters v where v.household_id = h.id)
      and not (h.ac_part_id = any (array(select unnest(private.visit_part_ids())))
        or coalesce(h.branch_id = any (array(select unnest(private.voter_branch_ids('{branch}')))), false))
  ) then
    raise exception 'Only the branch secretary, the branch''s voter admin or the booth secretary can change this family.' using errcode = '42501';
  end if;
  return v_part;
end $$;

-- Roll checks (duplicates, suspicious votes): the same people, plus those who
-- look after the roll (electoral admins, State office) as before.
create or replace function private.require_voter_change(p_voters uuid[])
 returns void language plpgsql stable security definer set search_path to ''
as $$
begin
  if exists (
    select 1 from public.voters v where v.id = any (p_voters)
      and not (v.ac_part_id = any (array(select unnest(private.voter_full_part_ids())))
        or coalesce(v.branch_id = any (array(select unnest(private.voter_branch_ids('{branch}')))), false))
  ) then
    raise exception 'Only the branch secretary, the branch''s voter admin or the booth secretary can change this voter.' using errcode = '42501';
  end if;
end $$;

-- ---------------------------------------------------------------- voter admin rules
-- Who may choose a branch's voter admin.
create or replace function private.can_choose_voter_admin(p_branch text)
 returns boolean language sql stable security definer set search_path to ''
as $$
  select exists (select 1 from public.units b where b.id = p_branch and b.level = 'branch')
    and (private.is_state_office()
      or exists (select 1 from public.seats s join public.members m on m.id = s.member_id
                 where s.unit_id = p_branch and s.role = 'secretary'
                   and m.user_id = (select auth.uid()) and m.status = 'active')
      or (not exists (select 1 from public.seats s join public.members m on m.id = s.member_id
                      where s.unit_id = p_branch and s.role = 'secretary' and m.status = 'active')
          and exists (select 1 from public.units b where b.id = p_branch
                      and b.parent_id = any (private.my_local_secretary_ids()))))
$$;

create or replace function private.access_can_give(p_job text, p_place_type text, p_place_id text)
 returns boolean language sql stable security definer set search_path to ''
as $$
  select case
    when p_job = 'branch_voter' then p_place_type = 'unit' and private.can_choose_voter_admin(p_place_id)
    when p_job = 'media_admin' then p_place_type = 'unit' and private.can_manage_media_admins(p_place_id)
    when p_job = 'study_admin' then p_place_type = 'unit' and private.can_manage_study_admins(p_place_id)
    when p_job in ('dyfi_incharge', 'sfi_incharge') then p_place_type = 'unit'
      and p_place_id = any (private.mo_incharge_area_ids())
    when p_job = 'electoral_admin' and p_place_type in ('assembly_constituency', 'local_body')
      then private.can_manage_access(p_place_type, p_place_id::uuid, p_job)
    else false
  end
$$;

-- A voter admin is a member of that branch, and there is one per branch.
create or replace function private.voter_admin_rules()
 returns trigger language plpgsql security definer set search_path to ''
as $$
begin
  if tg_op = 'INSERT' and tg_when = 'BEFORE' then
    if not exists (
      select 1 from public.members m where m.id = new.member_id and m.status = 'active'
        and (m.home_branch_id = new.branch_id
          or exists (select 1 from public.seats s where s.member_id = m.id and s.unit_id = new.branch_id))
    ) then
      raise exception 'The voter admin must be a member of this branch.' using errcode = 'P0001';
    end if;
    return new;
  end if;
  -- After: the earlier voter admin of the branch stops.
  update public.branch_voter_admins a
     set revoked_at = now(), revoked_by = new.granted_by, end_reason = 'replaced'
   where a.branch_id = new.branch_id and a.id <> new.id and a.revoked_at is null;
  return null;
end $$;

drop trigger if exists voter_admin_member_check on public.branch_voter_admins;
create trigger voter_admin_member_check before insert on public.branch_voter_admins
  for each row execute function private.voter_admin_rules();
drop trigger if exists voter_admin_one_per_branch on public.branch_voter_admins;
create trigger voter_admin_one_per_branch after insert on public.branch_voter_admins
  for each row execute function private.voter_admin_rules();

-- The old screen's function chose admins for several branches at once.
revoke execute on function public.voter_admin_set(uuid, text[]) from authenticated, public;

-- ---------------------------------------------------------------- booth secretary functions
-- The local secretary's booths, with who is booth secretary.
create or replace function public.booth_secretary_list()
 returns table (part_id uuid, ac_number integer, ac_name text, part_number integer, station text,
                local_id text, voters bigint, visited bigint, branches text,
                member_id uuid, member_name text, member_branch text, since timestamptz)
 language plpgsql stable security definer set search_path to ''
as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  with mine as (
    select l.id as local_id, unnest(private.local_booth_part_ids(l.id)) as part_id
    from unnest(private.my_local_secretary_ids()) l(id)
  )
  select p.id, a.ac_number, a.name, p.part_number,
         coalesce(nullif(p.polling_station_name_en, ''), p.polling_station_name_ml, ''),
         mine.local_id,
         (select count(*) from public.voters v where v.ac_part_id = p.id),
         (select count(*) from public.voters v join public.voter_field_notes f on f.voter_id = v.id where v.ac_part_id = p.id),
         (select string_agg(distinct b.name, ', ') from public.voters v join public.units b on b.id = v.branch_id
           where v.ac_part_id = p.id),
         m.id, m.full_name, hb.name, s.created_at
  from mine
  join public.ac_polling_parts p on p.id = mine.part_id
  join public.assembly_constituencies a on a.id = p.ac_id
  left join public.booth_secretaries s on s.ac_part_id = p.id and s.revoked_at is null
  left join public.members m on m.id = s.member_id and m.status = 'active'
  left join public.units hb on hb.id = m.home_branch_id
  order by a.ac_number, p.part_number;
end $$;

create or replace function private.require_booth_lead(p_part uuid)
 returns text language plpgsql stable security definer set search_path to ''
as $$
declare v_local text;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  select l.id into v_local from unnest(private.my_local_secretary_ids()) l(id)
  where p_part = any (private.local_booth_part_ids(l.id)) limit 1;
  if v_local is null then
    raise exception 'Only the local secretary can choose this booth''s secretary.' using errcode = '42501';
  end if;
  return v_local;
end $$;

create or replace function public.booth_secretary_set(p_part uuid, p_member uuid)
 returns void language plpgsql security definer set search_path to ''
as $$
declare
  v_local text := private.require_booth_lead(p_part);
  me uuid := private.my_member_id();
  v_label text;
begin
  if p_member = me then raise exception 'You cannot choose yourself.' using errcode = 'P0001'; end if;
  if not exists (
    select 1 from public.members m where m.id = p_member and m.status = 'active'
      and (exists (select 1 from public.units b where b.id = m.home_branch_id and v_local = any (b.ancestors))
        or exists (select 1 from public.seats s join public.units u on u.id = s.unit_id
                   where s.member_id = m.id and (u.id = v_local or v_local = any (u.ancestors))))
  ) then
    raise exception 'Choose an active member of your local committee.' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.booth_secretaries s where s.ac_part_id = p_part and s.revoked_at is null and s.member_id = p_member) then
    return;
  end if;
  update public.booth_secretaries set revoked_at = now(), revoked_by = me, end_reason = 'replaced'
   where ac_part_id = p_part and revoked_at is null;
  insert into public.booth_secretaries (member_id, ac_part_id, granted_by) values (p_member, p_part, me);

  select 'Booth ' || p.part_number || coalesce(' · ' || nullif(coalesce(nullif(p.polling_station_name_en, ''), p.polling_station_name_ml), ''), '')
    into v_label from public.ac_polling_parts p where p.id = p_part;
  perform private.notify_push(jsonb_build_object(
    'type', 'direct', 'member_ids', jsonb_build_array(p_member),
    'title', 'You are now a booth secretary',
    'body', coalesce(v_label, 'Your booth') || ' · open the Voters tab',
    'data', jsonb_build_object('type', 'voter_admin')));
end $$;

create or replace function public.booth_secretary_remove(p_part uuid)
 returns void language plpgsql security definer set search_path to ''
as $$
declare me uuid := private.my_member_id();
begin
  perform private.require_booth_lead(p_part);
  update public.booth_secretaries set revoked_at = now(), revoked_by = me, end_reason = 'removed'
   where ac_part_id = p_part and revoked_at is null;
end $$;

revoke execute on function public.booth_secretary_list() from public, anon;
revoke execute on function public.booth_secretary_set(uuid, uuid) from public, anon;
revoke execute on function public.booth_secretary_remove(uuid) from public, anon;
grant execute on function public.booth_secretary_list() to authenticated;
grant execute on function public.booth_secretary_set(uuid, uuid) to authenticated;
grant execute on function public.booth_secretary_remove(uuid) to authenticated;

-- ---------------------------------------------------------------- what the app is told
create or replace function public.voter_my_access()
 returns jsonb language sql stable security definer set search_path to ''
as $$
  select jsonb_build_object(
    'secretary', u.id is not null,
    'unit_id', u.id, 'unit_name', u.name, 'level', u.level,
    'can_link', coalesce(u.level <> 'branch', false),
    -- Changes voters: branch secretary, voter admin, booth secretary.
    'can_update', private.voter_branch_ids('{branch}') <> '{}' or private.my_booth_part_ids() <> '{}',
    'booth_lead', private.my_local_secretary_ids() <> '{}',
    'upload_acs', to_jsonb(private.roll_upload_ac_numbers()),
    'admin_branches', coalesce((
      select jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'given_by', g.full_name, 'given_at', a.created_at) order by b.name)
      from public.branch_voter_admins a
      join public.units b on b.id = a.branch_id
      left join public.members g on g.id = a.granted_by
      where a.member_id = private.my_member_id() and a.revoked_at is null
        and a.branch_id = any (private.my_voter_admin_branch_ids())), '[]'::jsonb),
    'booths', coalesce((
      select jsonb_agg(jsonb_build_object('id', p.id, 'part_number', p.part_number, 'ac_number', c.ac_number,
               'station', coalesce(nullif(p.polling_station_name_en, ''), p.polling_station_name_ml, ''),
               'local_body_id', p.local_body_id, 'given_by', g.full_name) order by c.ac_number, p.part_number)
      from public.booth_secretaries s
      join public.members me on me.id = s.member_id and me.user_id = (select auth.uid()) and me.status = 'active'
      join public.ac_polling_parts p on p.id = s.ac_part_id
      join public.assembly_constituencies c on c.id = p.ac_id
      left join public.members g on g.id = s.granted_by
      where s.revoked_at is null), '[]'::jsonb))
  from (select 1) one
  left join lateral (
    select s.id, s.name, s.level from public.units s
    where s.id = any (array(select unnest(private.my_secretary_unit_ids())))
    order by cardinality(s.ancestors) limit 1) u on true
$$;

-- The branches I may choose a voter admin for, with the current one.
create or replace function public.branch_voter_admin_list()
 returns table (branch_id text, branch_name text, grant_id uuid, member_id uuid, member_name text,
                since timestamptz, updated bigint)
 language plpgsql stable security definer set search_path to ''
as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  select b.id, b.name, a.id, m.id, m.full_name, a.created_at,
         (select count(*) from public.voter_field_notes f join public.voters v on v.id = f.voter_id
           where v.branch_id = b.id and f.updated_by = m.user_id)
  from public.units b
  left join public.branch_voter_admins a on a.branch_id = b.id and a.revoked_at is null
    and (a.ends_at is null or a.ends_at > now())
  left join public.members m on m.id = a.member_id
  where b.level = 'branch' and private.can_choose_voter_admin(b.id)
    and not private.is_state_office()
  order by b.name;
end $$;
revoke execute on function public.branch_voter_admin_list() from public, anon;
grant execute on function public.branch_voter_admin_list() to authenticated;
