-- Owner, 23 December 2026: only two teams change voters. The branch secretary
-- and one voter admin; the booth secretary and one voter admin. Nobody else
-- gives voter access, and there are no electoral admins for now.

-- The booth secretary's own voter admin: one per booth.
create table if not exists public.booth_voter_admins (
  id uuid primary key default gen_random_uuid(),
  ac_part_id uuid not null references public.ac_polling_parts (id) on delete cascade,
  member_id uuid not null references public.members (id) on delete cascade,
  granted_by uuid references public.members (id) on delete set null,
  created_at timestamptz not null default now(),
  revoked_at timestamptz,
  revoked_by uuid references public.members (id) on delete set null,
  end_reason text
);
create unique index if not exists booth_voter_admins_one on public.booth_voter_admins (ac_part_id) where revoked_at is null;
create index if not exists booth_voter_admins_member on public.booth_voter_admins (member_id) where revoked_at is null;
alter table public.booth_voter_admins enable row level security;
revoke all on public.booth_voter_admins from anon, authenticated;

-- Only while the booth secretary who chose them is still the secretary.
create or replace function private.my_booth_admin_part_ids()
 returns uuid[] language sql stable security definer set search_path to ''
as $function$
  select coalesce(array_agg(distinct a.ac_part_id), '{}')
  from public.booth_voter_admins a
  join public.members m on m.id = a.member_id and m.status = 'active' and m.user_id = (select auth.uid())
  join public.booth_secretaries s on s.ac_part_id = a.ac_part_id and s.revoked_at is null and s.member_id = a.granted_by
  join public.members b on b.id = s.member_id and b.status = 'active'
  where a.revoked_at is null
$function$;

create or replace function private.visit_part_ids()
 returns uuid[] language sql stable security definer set search_path to ''
as $function$ select private.my_booth_part_ids() || private.my_booth_admin_part_ids() $function$;

create or replace function private.booth_secretary_gone()
 returns trigger language plpgsql security definer set search_path to ''
as $function$
begin
  update public.booth_voter_admins set revoked_at = now(), revoked_by = new.revoked_by, end_reason = 'secretary changed'
   where ac_part_id = new.ac_part_id and revoked_at is null;
  return null;
end $function$;
create or replace trigger booth_secretary_gone after update of revoked_at on public.booth_secretaries
  for each row when (new.revoked_at is not null and old.revoked_at is null) execute function private.booth_secretary_gone();

-- The members a booth secretary can choose from: their own local committee.
create or replace function public.booth_voter_admin_people(p_part uuid)
 returns table(member_id uuid, member_name text, branch_name text)
 language plpgsql stable security definer set search_path to ''
as $function$
declare
  me uuid := private.my_member_id();
  v_local text;
begin
  if not (p_part = any (private.my_booth_part_ids())) then
    raise exception 'Only the booth secretary can choose the voter admin.' using errcode = '42501';
  end if;
  select l.id into v_local from public.units l
  where l.level = 'local' and (
    exists (select 1 from public.members m join public.units u on u.id = m.home_branch_id where m.id = me and l.id = any (u.ancestors))
    or exists (select 1 from public.seats s join public.units u on u.id = s.unit_id where s.member_id = me and (u.id = l.id or l.id = any (u.ancestors))))
  order by (l.id = any (private.voter_branch_ids())) desc, l.id limit 1;
  return query
  select m.id, m.full_name, u.name
  from public.members m join public.units u on u.id = m.home_branch_id
  where m.status = 'active' and m.id <> me and v_local = any (u.ancestors)
  order by m.full_name;
end $function$;

create or replace function public.booth_voter_admin_set(p_part uuid, p_member uuid)
 returns void language plpgsql security definer set search_path to ''
as $function$
declare
  me uuid := private.my_member_id();
  v_label text;
begin
  if not exists (select 1 from public.booth_voter_admin_people(p_part) x where x.member_id = p_member) then
    raise exception 'Choose an active member of your local committee.' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.booth_voter_admins a where a.ac_part_id = p_part and a.member_id = p_member
             and a.granted_by = me and a.revoked_at is null) then
    return;
  end if;
  update public.booth_voter_admins set revoked_at = now(), revoked_by = me, end_reason = 'replaced'
   where ac_part_id = p_part and revoked_at is null;
  insert into public.booth_voter_admins (ac_part_id, member_id, granted_by) values (p_part, p_member, me);
  select 'Booth ' || p.part_number into v_label from public.ac_polling_parts p where p.id = p_part;
  perform private.notify_push(jsonb_build_object(
    'type', 'direct', 'member_ids', jsonb_build_array(p_member),
    'title', 'You are now a voter admin', 'body', coalesce(v_label, 'Your booth') || ' · open the Voters tab',
    'data', jsonb_build_object('type', 'voter_admin')));
end $function$;

create or replace function public.booth_voter_admin_remove(p_part uuid)
 returns void language plpgsql security definer set search_path to ''
as $function$
begin
  if not (p_part = any (private.my_booth_part_ids())) then
    raise exception 'Only the booth secretary can remove the voter admin.' using errcode = '42501';
  end if;
  update public.booth_voter_admins set revoked_at = now(), revoked_by = private.my_member_id(), end_reason = 'removed'
   where ac_part_id = p_part and revoked_at is null;
end $function$;

-- Branches whose secretary I am, by my own seat.
create or replace function private.my_own_branch_ids()
 returns text[] language sql stable security definer set search_path to ''
as $function$
  select coalesce(array_agg(distinct s.unit_id), '{}')
  from public.seats s
  join public.members m on m.id = s.member_id and m.status = 'active' and m.user_id = (select auth.uid())
  join public.units u on u.id = s.unit_id and u.level = 'branch'
  where s.role = 'secretary'
$function$;

revoke all on function private.my_booth_admin_part_ids(), private.booth_secretary_gone(), private.my_own_branch_ids() from public;
revoke all on function public.booth_voter_admin_people(uuid), public.booth_voter_admin_set(uuid, uuid), public.booth_voter_admin_remove(uuid) from public, anon;
grant execute on function public.booth_voter_admin_people(uuid), public.booth_voter_admin_set(uuid, uuid), public.booth_voter_admin_remove(uuid) to authenticated, service_role;

-- Small changes to functions that stay as they are otherwise. Each must be
-- found exactly as expected, or nothing here is saved.
do $do$
declare
  x record;
  d text;
begin
  for x in select * from (values
    -- Only the branch's own secretary gives its voter admin; no electoral admins.
    ('private.access_can_give', 'private.can_choose_voter_admin(p_place_id)', 'p_place_id = any (private.my_own_branch_ids())'),
    ('private.access_can_give', 'then private.can_manage_access(p_place_type, p_place_id::uuid, p_job)', 'then false'),
    ('private.access_seen_by_me', 'private.my_secretary_branch_ids() as branches', 'private.my_own_branch_ids() as branches'),
    ('private.access_seen_by_me', 's.office or a.place_id = any (s.branches)', 'a.place_id = any (s.branches)'),
    ('public.branch_voter_admin_list', 'private.can_choose_voter_admin(b.id)', 'b.id = any (private.my_own_branch_ids())'),
    ('public.access_me', $a$when 'branch_voter' then s.office or private.my_secretary_branch_ids() <> '{}'$a$, $a$when 'branch_voter' then false$a$),
    ('public.access_me', $a$when 'electoral_admin' then s.office or private.my_secretary_district_ids() <> '{}'$a$, $a$when 'electoral_admin' then false$a$),
    -- The Access screen is for media, study and DYFI/SFI; voters have their own page.
    ('public.access_list', 'and (p_member is null or a.member_id = p_member)', $a$and (p_member is null or a.member_id = p_member)
      and (p_member is not null or p_review or a.job not in ('branch_voter', 'electoral_admin'))$a$),
    -- The booth's voter admin sees and updates the whole booth.
    ('private.voter_full_part_ids', '|| private.my_booth_part_ids()', '|| private.my_booth_part_ids() || private.my_booth_admin_part_ids()'),
    ('public.voter_my_access', $a$or private.my_booth_part_ids() <> '{}'$a$, $a$or private.visit_part_ids() <> '{}'$a$),
    ('public.voter_my_access', $a$    'booths', coalesce(($a$, $a$    'booth_admin_of', coalesce((
      select jsonb_agg(jsonb_build_object('id', p.id, 'part_number', p.part_number, 'ac_number', c.ac_number,
               'station', coalesce(nullif(p.polling_station_name_en, ''), p.polling_station_name_ml, ''),
               'local_body_id', p.local_body_id, 'given_by', g.full_name) order by c.ac_number, p.part_number)
      from public.booth_voter_admins a
      join public.ac_polling_parts p on p.id = a.ac_part_id
      join public.assembly_constituencies c on c.id = p.ac_id
      left join public.members g on g.id = a.granted_by
      where a.member_id = private.my_member_id() and a.revoked_at is null
        and p.id = any (private.my_booth_admin_part_ids())), '[]'::jsonb),
    'booths', coalesce(($a$),
    ('public.voter_my_access', $a$'local_body_id', p.local_body_id, 'given_by', g.full_name,
               'shared'$a$, $a$'local_body_id', p.local_body_id, 'given_by', g.full_name,
               'admin_id', (select a.member_id from public.booth_voter_admins a where a.ac_part_id = p.id and a.revoked_at is null),
               'admin_name', (select am.full_name from public.booth_voter_admins a join public.members am on am.id = a.member_id
                              where a.ac_part_id = p.id and a.revoked_at is null),
               'shared'$a$)
  ) v(fn, was, now) loop
    d := pg_get_functiondef(x.fn::regproc);
    if strpos(d, x.was) = 0 then raise exception '% has changed: %', x.fn, left(x.was, 60); end if;
    execute replace(d, x.was, x.now);
  end loop;
end $do$;

-- The electoral admins there are now end; it stays in the history.
update public.access_grants set revoked_at = now(), end_reason = 'removed'
 where role_code in ('electoral_admin', 'voter_admin', 'voter_lead', 'voter_coordinator') and revoked_at is null;
notify pgrst, 'reload schema';
