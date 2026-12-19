-- DYFI / SFI step 2: office-bearers keep their own rolls (members, reporter,
-- new secretary or president after a conference), and the party gets a fifth
-- and sixth job on the Access screen: DYFI in-charge and SFI in-charge of a
-- party Area Committee.

-- 1. Who may change what in a DYFI / SFI committee ----------------------------
-- Secretary of this committee or of one above it (same organisation).
create function private.mo_can_manage(p_unit text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.mass_org_roles r
      join public.mass_org_units u on u.id = p_unit
     where r.person_id = (select private.mo_my_person_id())
       and r.ended_on is null and r.role = 'secretary'
       and r.unit_id = any (u.ancestors))
$$;

-- Secretary of a committee above this one (not the committee itself): records
-- a new secretary or president after a conference.
create function private.mo_can_set_office(p_unit text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.mass_org_roles r
      join public.mass_org_units u on u.id = p_unit
     where r.person_id = (select private.mo_my_person_id())
       and r.ended_on is null and r.role = 'secretary'
       and r.unit_id = any (u.ancestors) and r.unit_id <> p_unit)
$$;

-- Finds the person with this phone, or adds them (18+ confirmed).
create function private.mo_person_for(p_name text, p_phone text, p_adult boolean) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  ph text := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
  nm text := btrim(coalesce(p_name, ''));
  pid uuid;
begin
  if length(ph) = 10 then ph := '91' || ph; end if;
  if ph !~ '^91[6-9][0-9]{9}$' then
    raise exception 'Enter a 10-digit mobile number.' using errcode = 'P0001';
  end if;
  select id into pid from public.mass_org_people where phone = ph;
  if pid is not null then return pid; end if;
  if length(nm) < 2 then raise exception 'Enter the full name.' using errcode = 'P0001'; end if;
  if not coalesce(p_adult, false) then
    raise exception 'Only people aged 18 or over can be added.' using errcode = 'P0001';
  end if;
  insert into public.mass_org_people (full_name, phone, adult_confirmed)
  values (nm, ph, true) returning id into pid;
  return pid;
end;
$$;

create function public.mo_add_member(p_unit text, p_name text, p_phone text, p_adult boolean)
returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  u public.mass_org_units;
  pid uuid;
  other text;
begin
  if private.mo_my_person_id() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  select * into u from public.mass_org_units where id = p_unit;
  if u.id is null or not private.mo_can_manage(p_unit) then
    raise exception 'Only the secretary of this unit or a committee above it can add members.' using errcode = 'P0001';
  end if;
  if u.level_key <> 'unit' then
    raise exception 'Members are added to a unit.' using errcode = 'P0001';
  end if;
  if not coalesce(p_adult, false) then
    raise exception 'Only people aged 18 or over can be added.' using errcode = 'P0001';
  end if;
  pid := private.mo_person_for(p_name, p_phone, p_adult);
  select x.name into other
    from public.mass_org_roles r join public.mass_org_units x on x.id = r.unit_id
   where r.person_id = pid and r.org_id = u.org_id and r.role = 'member' and r.ended_on is null;
  if other is not null then
    if other = u.name then
      raise exception 'Already a member of this unit.' using errcode = 'P0001';
    end if;
    raise exception 'Already a member of %. Ask that unit''s secretary to remove them first.', other using errcode = 'P0001';
  end if;
  insert into public.mass_org_roles (person_id, unit_id, role, given_by)
  values (pid, p_unit, 'member', private.mo_my_person_id());
  return pid;
end;
$$;

-- Takes a member off a unit (moved away, left, turned out to be wrong). The
-- record stays with an end date. Their reporter job there ends too.
create function public.mo_remove_member(p_role uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  r public.mass_org_roles;
begin
  select * into r from public.mass_org_roles where id = p_role and ended_on is null;
  if r.id is null or r.role <> 'member' or not private.mo_can_manage(r.unit_id) then
    raise exception 'You cannot remove this member.' using errcode = 'P0001';
  end if;
  update public.mass_org_roles set ended_on = current_date
   where person_id = r.person_id and unit_id = r.unit_id and ended_on is null
     and role in ('member', 'reporter');
end;
$$;

-- Names (or, with p_person null, removes) the reporter of a committee. The
-- reporter is someone already in this committee or below it.
create function public.mo_set_reporter(p_unit text, p_person uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.mo_can_manage(p_unit) then
    raise exception 'Only the secretary can name the reporter.' using errcode = 'P0001';
  end if;
  if p_person is not null then
    if not exists (
      select 1 from public.mass_org_roles r join public.mass_org_units x on x.id = r.unit_id
       where r.person_id = p_person and r.ended_on is null and p_unit = any (x.ancestors)) then
      raise exception 'Choose someone from this committee or below it.' using errcode = 'P0001';
    end if;
    if exists (select 1 from public.mass_org_roles r where r.person_id = p_person and r.unit_id = p_unit
                and r.role = 'secretary' and r.ended_on is null) then
      raise exception 'The secretary can already log programmes. Choose someone else.' using errcode = 'P0001';
    end if;
    if exists (select 1 from public.mass_org_roles r where r.person_id = p_person and r.unit_id = p_unit
                and r.role = 'reporter' and r.ended_on is null) then
      return;
    end if;
  end if;
  update public.mass_org_roles set ended_on = current_date
   where unit_id = p_unit and role = 'reporter' and ended_on is null;
  if p_person is not null then
    insert into public.mass_org_roles (person_id, unit_id, role, given_by)
    values (p_person, p_unit, 'reporter', private.mo_my_person_id());
  end if;
end;
$$;

-- After a conference: the committee above records the new secretary or
-- president. The one before keeps their record with an end date.
create function public.mo_set_office(p_unit text, p_role text, p_name text, p_phone text, p_adult boolean)
returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  pid uuid;
begin
  if p_role not in ('secretary', 'president') then
    raise exception 'Choose secretary or president.' using errcode = 'P0001';
  end if;
  if not private.mo_can_set_office(p_unit) then
    raise exception 'The committee above records a new secretary or president.' using errcode = 'P0001';
  end if;
  pid := private.mo_person_for(p_name, p_phone, p_adult);
  if exists (select 1 from public.mass_org_roles r where r.person_id = pid and r.unit_id = p_unit
              and r.role = p_role::public.mass_org_role and r.ended_on is null) then
    return pid;
  end if;
  update public.mass_org_roles set ended_on = current_date
   where unit_id = p_unit and role = p_role::public.mass_org_role and ended_on is null;
  -- The new secretary no longer needs the reporter job here.
  if p_role = 'secretary' then
    update public.mass_org_roles set ended_on = current_date
     where unit_id = p_unit and person_id = pid and role = 'reporter' and ended_on is null;
  end if;
  insert into public.mass_org_roles (person_id, unit_id, role, given_by)
  values (pid, p_unit, p_role::public.mass_org_role, private.mo_my_person_id());
  return pid;
end;
$$;

revoke all on function private.mo_can_manage(text), private.mo_can_set_office(text),
  private.mo_person_for(text, text, boolean) from public, anon;
grant execute on function private.mo_can_manage(text), private.mo_can_set_office(text) to authenticated;
revoke all on function public.mo_add_member(text, text, text, boolean), public.mo_remove_member(uuid),
  public.mo_set_reporter(text, uuid), public.mo_set_office(text, text, text, text, boolean) from public, anon;
grant execute on function public.mo_add_member(text, text, text, boolean), public.mo_remove_member(uuid),
  public.mo_set_reporter(text, uuid), public.mo_set_office(text, text, text, text, boolean) to authenticated;

-- 2. Party side: DYFI in-charge and SFI in-charge -----------------------------
-- A party member who looks after DYFI or SFI for a party Area Committee.
-- Same columns as media_admins, so it works with the one Access screen.
create table public.mass_org_incharges (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references public.members (id) on delete cascade,
  org_id text not null references public.mass_orgs (id),
  unit_id text not null references public.units (id) on delete cascade,
  granted_by uuid references public.members (id) on delete set null,
  created_at timestamptz not null default now(),
  revoked_at timestamptz,
  revoked_by uuid references public.members (id) on delete set null,
  ends_at timestamptz,
  note text not null default '',
  seen_at timestamptz,
  given_from text,
  end_reason text,
  reviewed_by uuid references public.members (id) on delete set null,
  reviewed_at timestamptz
);
create index mass_org_incharges_member_idx on public.mass_org_incharges (member_id);
create index mass_org_incharges_unit_idx on public.mass_org_incharges (unit_id) where revoked_at is null;
create index mass_org_incharges_granted_by_idx on public.mass_org_incharges (granted_by);
create index mass_org_incharges_revoked_by_idx on public.mass_org_incharges (revoked_by);
create index mass_org_incharges_reviewed_by_idx on public.mass_org_incharges (reviewed_by);
create index mass_org_incharges_org_idx on public.mass_org_incharges (org_id);

create trigger mass_org_incharges_given_from
  before insert on public.mass_org_incharges
  for each row execute function private.set_given_from_unit();

-- Party Area Committees where I can give the in-charge job: my own area as its
-- secretary, or every area under my district.
create function private.mo_incharge_area_ids() returns text[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(u.id), '{}')
    from public.units u
   where u.level = 'area'
     and (u.ancestors && (select private.my_secretary_unit_ids()) or (select private.is_state_office()))
$$;

alter table public.mass_org_incharges enable row level security;
create policy "See in-charges in my tree" on public.mass_org_incharges
  for select to authenticated using (
    member_id = (select private.my_member_id())
    or unit_id = any ((select private.mo_incharge_area_ids())::text[]));
revoke all on public.mass_org_incharges from anon, authenticated;
grant select on public.mass_org_incharges to authenticated;

insert into public.access_roles (code, name, description, tree, sort, module, responsibilities) values
  ('dyfi_incharge', 'DYFI in-charge', 'Reads the DYFI reports of an area committee and follows them up', 'party', 5, 'massorg',
   array['Read every monthly DYFI report of your area',
         'Call the block secretary when a report is late or asks for help',
         'Bring DYFI work to the area committee meeting',
         'Respect DYFI as a separate organisation: follow up, do not run it']),
  ('sfi_incharge', 'SFI in-charge', 'Reads the SFI reports of an area committee and follows them up', 'party', 6, 'massorg',
   array['Read every monthly SFI report of your area',
         'Call the SFI area secretary when a report is late or asks for help',
         'Bring SFI work to the area committee meeting',
         'Respect SFI as a separate organisation: follow up, do not run it']);

-- The in-charge reads the office-bearers of the DYFI / SFI committees linked to
-- their area (never ordinary members), like the area secretary.
create or replace function private.mo_party_unit_ids() returns text[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(mu.id), '{}')
    from public.mass_org_units mu
    join public.units pu on pu.id = mu.party_unit_id
   where pu.ancestors && (select private.my_secretary_unit_ids())
      or (select private.is_state_office())
      or exists (select 1 from public.mass_org_incharges i
                  where i.member_id = (select private.my_member_id())
                    and i.revoked_at is null and (i.ends_at is null or i.ends_at > now())
                    and i.org_id = mu.org_id and i.unit_id = pu.id)
$$;

-- 3. The Access functions learn the two new jobs -------------------------------
create or replace view private.all_access as
 SELECT 'branch_voter'::text AS job, a.id, a.member_id, 'unit'::text AS place_type, a.branch_id AS place_id,
    NULL::uuid AS district_id, u.name AS place_name, u.level::text AS place_kind, COALESCE(p.name, ''::text) AS place_detail,
    a.granted_by, a.given_from, a.note, a.created_at, a.ends_at, a.seen_at, a.revoked_at, a.revoked_by, a.end_reason, a.reviewed_by
   FROM public.branch_voter_admins a
     JOIN public.units u ON u.id = a.branch_id
     LEFT JOIN public.units p ON p.id = u.parent_id
UNION ALL
 SELECT 'media_admin'::text, a.id, a.member_id, 'unit'::text, a.unit_id, NULL::uuid, u.name, u.level::text, COALESCE(p.name, ''::text),
    a.granted_by, a.given_from, a.note, a.created_at, a.ends_at, a.seen_at, a.revoked_at, a.revoked_by, a.end_reason, a.reviewed_by
   FROM public.media_admins a
     JOIN public.units u ON u.id = a.unit_id
     LEFT JOIN public.units p ON p.id = u.parent_id
UNION ALL
 SELECT 'study_admin'::text, a.id, a.member_id, 'unit'::text, a.unit_id, NULL::uuid, u.name, u.level::text, COALESCE(p.name, ''::text),
    a.granted_by, a.given_from, a.note, a.created_at, a.ends_at, a.seen_at, a.revoked_at, a.revoked_by, a.end_reason, a.reviewed_by
   FROM public.study_admins a
     JOIN public.units u ON u.id = a.unit_id
     LEFT JOIN public.units p ON p.id = u.parent_id
UNION ALL
 SELECT g.role_code, g.id, g.member_id, g.place_type, COALESCE(g.district_id, g.ac_id, g.local_body_id)::text,
    d.id, private.place_name(g.place_type, g.district_id, g.ac_id, g.local_body_id),
    CASE g.place_type WHEN 'assembly_constituency'::text THEN 'Constituency'::text
                      WHEN 'local_body'::text THEN COALESCE(lb.body_type, 'Local body'::text) ELSE g.place_type END,
    COALESCE(d.name, ''::text),
    g.granted_by, g.given_from, g.note, g.created_at, g.ends_at, g.seen_at, g.revoked_at, g.revoked_by, g.end_reason, g.reviewed_by
   FROM public.access_grants g
     LEFT JOIN public.assembly_constituencies ac ON ac.id = g.ac_id
     LEFT JOIN public.local_bodies lb ON lb.id = g.local_body_id
     LEFT JOIN public.districts d ON d.id = COALESCE(g.district_id, ac.district_id, lb.district_id)
UNION ALL
 SELECT a.org_id || '_incharge', a.id, a.member_id, 'unit'::text, a.unit_id, NULL::uuid, u.name, u.level::text, COALESCE(p.name, ''::text),
    a.granted_by, a.given_from, a.note, a.created_at, a.ends_at, a.seen_at, a.revoked_at, a.revoked_by, a.end_reason, a.reviewed_by
   FROM public.mass_org_incharges a
     JOIN public.units u ON u.id = a.unit_id
     LEFT JOIN public.units p ON p.id = u.parent_id;

CREATE OR REPLACE FUNCTION private.access_can_give(p_job text, p_place_type text, p_place_id text)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO '' AS $function$
  select case
    when p_job = 'branch_voter' then p_place_type = 'unit'
      and exists (select 1 from public.units u where u.id = p_place_id and u.level = 'branch')
      and (private.is_state_office() or p_place_id = any (private.my_secretary_branch_ids()))
    when p_job = 'media_admin' then p_place_type = 'unit' and private.can_manage_media_admins(p_place_id)
    when p_job = 'study_admin' then p_place_type = 'unit' and private.can_manage_study_admins(p_place_id)
    when p_job in ('dyfi_incharge', 'sfi_incharge') then p_place_type = 'unit'
      and p_place_id = any (private.mo_incharge_area_ids())
    when p_job = 'electoral_admin' and p_place_type in ('assembly_constituency', 'local_body')
      then private.can_manage_access(p_place_type, p_place_id::uuid, p_job)
    else false
  end
$function$;

CREATE OR REPLACE FUNCTION private.access_close(p_job text, p_id uuid, p_reason text, p_by uuid, p_at timestamp with time zone DEFAULT now())
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
begin
  if p_job = 'branch_voter' then
    update public.branch_voter_admins set revoked_at = p_at, revoked_by = p_by, end_reason = p_reason where id = p_id and revoked_at is null;
  elsif p_job = 'media_admin' then
    update public.media_admins set revoked_at = p_at, revoked_by = p_by, end_reason = p_reason where id = p_id and revoked_at is null;
  elsif p_job = 'study_admin' then
    update public.study_admins set revoked_at = p_at, revoked_by = p_by, end_reason = p_reason where id = p_id and revoked_at is null;
  elsif p_job in ('dyfi_incharge', 'sfi_incharge') then
    update public.mass_org_incharges set revoked_at = p_at, revoked_by = p_by, end_reason = p_reason where id = p_id and revoked_at is null;
  else
    update public.access_grants set revoked_at = p_at, revoked_by = p_by, end_reason = p_reason where id = p_id and revoked_at is null;
  end if;
end $function$;

CREATE OR REPLACE FUNCTION public.access_keep(p_job text, p_id uuid)
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
declare
  me uuid := private.my_member_id();
begin
  if not exists (select 1 from private.access_seen_by_me() s where s.job = p_job and s.id = p_id and s.can_manage) then
    raise exception 'You cannot remove this access.' using errcode = '42501';
  end if;
  if p_job = 'branch_voter' then
    update public.branch_voter_admins set reviewed_by = me, reviewed_at = now() where id = p_id;
  elsif p_job = 'media_admin' then
    update public.media_admins set reviewed_by = me, reviewed_at = now() where id = p_id;
  elsif p_job = 'study_admin' then
    update public.study_admins set reviewed_by = me, reviewed_at = now() where id = p_id;
  elsif p_job in ('dyfi_incharge', 'sfi_incharge') then
    update public.mass_org_incharges set reviewed_by = me, reviewed_at = now() where id = p_id;
  else
    update public.access_grants set reviewed_by = me, reviewed_at = now() where id = p_id;
  end if;
end $function$;

CREATE OR REPLACE FUNCTION public.my_jobs_seen(p_ids uuid[])
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
declare
  me uuid := private.my_member_id();
begin
  update public.branch_voter_admins set seen_at = now() where id = any (p_ids) and member_id = me and seen_at is null;
  update public.media_admins set seen_at = now() where id = any (p_ids) and member_id = me and seen_at is null;
  update public.study_admins set seen_at = now() where id = any (p_ids) and member_id = me and seen_at is null;
  update public.mass_org_incharges set seen_at = now() where id = any (p_ids) and member_id = me and seen_at is null;
  update public.access_grants set seen_at = now() where id = any (p_ids) and member_id = me and seen_at is null;
end $function$;

CREATE OR REPLACE FUNCTION private.access_seen_by_me()
 RETURNS TABLE(job text, id uuid, can_manage boolean) LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO '' AS $function$
  with s as materialized (
    select private.my_member_id() as me, private.is_state_office() as office,
           private.my_secretary_branch_ids() as branches, private.media_manage_unit_ids() as media,
           private.managed_unit_ids() as managed, private.my_study_admin_unit_ids() as study,
           private.my_secretary_district_ids() as districts, private.mo_incharge_area_ids() as areas
  ), x as (
    select a.job, a.id, a.member_id, s.me, s.office, s.managed,
           case a.job
             when 'branch_voter' then s.office or a.place_id = any (s.branches)
             when 'media_admin' then a.place_id = any (s.media)
             when 'study_admin' then s.office or a.place_id = any (s.managed)
               or exists (select 1 from public.units u where u.id = a.place_id and u.ancestors && s.study)
             when 'dyfi_incharge' then a.place_id = any (s.areas)
             when 'sfi_incharge' then a.place_id = any (s.areas)
             else s.office or coalesce(a.district_id = any (s.districts), false)
           end as manage
    from private.all_access a cross join s
    where s.me is not null
  )
  select x.job, x.id, x.manage and x.member_id <> x.me
  from x
  where x.member_id = x.me or x.office or x.manage
     or exists (select 1 from public.members m where m.id = x.member_id and m.home_branch_id = any (x.managed))
     or exists (select 1 from public.seats t where t.member_id = x.member_id and t.unit_id = any (x.managed))
$function$;

CREATE OR REPLACE FUNCTION public.access_me()
 RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO '' AS $function$
  with s as materialized (select private.is_state_office() as office)
  select jsonb_build_object(
    'review', (select count(*) from private.access_to_review()),
    'jobs', (
      select jsonb_agg(jsonb_build_object(
        'code', r.code, 'name', r.name, 'description', r.description, 'module', r.module,
        'can_give', case r.code
          when 'branch_voter' then s.office or private.my_secretary_branch_ids() <> '{}'
          when 'electoral_admin' then s.office or private.my_secretary_district_ids() <> '{}'
          when 'media_admin' then private.media_manage_unit_ids() <> '{}'
          when 'dyfi_incharge' then private.mo_incharge_area_ids() <> '{}'
          when 'sfi_incharge' then private.mo_incharge_area_ids() <> '{}'
          else s.office or private.managed_unit_ids() <> '{}' or private.my_study_admin_unit_ids() <> '{}' end)
        order by r.sort)
      from public.access_roles r cross join s
      where r.code in ('branch_voter', 'electoral_admin', 'media_admin', 'study_admin', 'dyfi_incharge', 'sfi_incharge')))
$function$;

CREATE OR REPLACE FUNCTION public.access_places(p_job text, p_query text DEFAULT ''::text, p_empty boolean DEFAULT false, p_place text DEFAULT NULL::text, p_limit integer DEFAULT 60)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO '' AS $function$
declare
  q text := lower(trim(coalesce(p_query, '')));
  office boolean := private.is_state_office();
  mine text[] := '{}';
  districts uuid[] := '{}';
  out jsonb;
begin
  if private.my_member_id() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if p_job = 'branch_voter' and not office then mine := private.my_secretary_branch_ids();
  elsif p_job = 'media_admin' then mine := private.media_manage_unit_ids();
  elsif p_job = 'study_admin' and not office then
    mine := private.managed_unit_ids()
      || array(select u.id from public.units u where u.ancestors && private.my_study_admin_unit_ids());
  elsif p_job in ('dyfi_incharge', 'sfi_incharge') then mine := private.mo_incharge_area_ids();
  elsif p_job = 'electoral_admin' then districts := private.my_secretary_district_ids(); end if;

  with places as materialized (
    select u.id, 'unit'::text as type, u.id as ref, u.name, u.level::text as kind, coalesce(p.name, '') as detail,
           case when p_job = 'branch_voter' then u.name else lpad(cardinality(u.ancestors)::text, 2, '0') || u.name end as ord
    from public.units u left join public.units p on p.id = u.parent_id
    where p_job in ('branch_voter', 'media_admin', 'study_admin', 'dyfi_incharge', 'sfi_incharge')
      and (p_job <> 'branch_voter' or u.level = 'branch')
      and ((office and p_job in ('branch_voter', 'study_admin')) or u.id = any (mine))
      and (q = '' or strpos(lower(u.name), q) > 0 or strpos(lower(coalesce(p.name, '')), q) > 0)
      and (p_place is null or u.id = p_place)
    union all
    select 'ac:' || a.id, 'assembly_constituency', a.id::text, a.ac_number || ' ' || a.name, 'Constituency', d.name,
           '0' || lpad(a.ac_number::text, 4, '0')
    from public.assembly_constituencies a join public.districts d on d.id = a.district_id
    where p_job = 'electoral_admin' and (office or a.district_id = any (districts))
      and (q = '' or strpos(lower(a.ac_number || ' ' || a.name), q) > 0)
      and (p_place is null or 'ac:' || a.id = p_place)
    union all
    select 'lb:' || lb.id, 'local_body', lb.id::text, lb.name, coalesce(lb.body_type, 'Local body'), d.name, '1' || lb.name
    from public.local_bodies lb join public.districts d on d.id = lb.district_id
    where p_job = 'electoral_admin' and (office or lb.district_id = any (districts))
      and (p_place = 'lb:' || lb.id
        or (p_place is null and q <> '' and (strpos(lower(lb.name), q) > 0 or strpos(coalesce(lb.name_ml, ''), q) > 0)))
  ), held as materialized (
    select a.place_type, a.place_id, a.member_id, m.full_name
    from private.all_access a join public.members m on m.id = a.member_id
    where a.job = p_job and a.revoked_at is null and (a.ends_at is null or a.ends_at > now())
  ), x as materialized (
    select p.*, exists (select 1 from held h where h.place_type = p.type and h.place_id = p.ref) as taken from places p
  ), page as (
    select * from x where not p_empty or not taken order by ord limit greatest(1, least(p_limit, 200))
  )
  select jsonb_build_object(
    'total', (select count(*) from x), 'empty', (select count(*) from x where not taken),
    'rows', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id, 'name', p.name, 'kind', p.kind, 'detail', p.detail,
        'voters', case when p_job = 'branch_voter' then (select count(*) from public.voters v where v.branch_id = p.ref) end,
        'people', (select coalesce(jsonb_agg(jsonb_build_object('id', h.member_id, 'name', h.full_name) order by h.full_name), '[]')
                   from held h where h.place_type = p.type and h.place_id = p.ref)) order by p.ord)
      from page p), '[]'))
  into out;
  return out;
end $function$;

CREATE OR REPLACE FUNCTION public.access_give(p_member uuid, p_job text, p_places text[], p_ends_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_note text DEFAULT ''::text)
 RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
declare
  me uuid := private.my_member_id();
  r public.access_roles;
  base text[];
  pl text;
  kind text;
  pid text;
  nm text;
  fresh uuid;
  names text[] := '{}';
begin
  if me is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if p_member = me then raise exception 'You cannot give access to yourself.' using errcode = '42501'; end if;
  if p_job not in ('branch_voter', 'electoral_admin', 'media_admin', 'study_admin', 'dyfi_incharge', 'sfi_incharge') then
    raise exception 'You cannot give this access here.' using errcode = '42501';
  end if;
  if p_ends_at is not null and p_ends_at <= now() then
    raise exception 'The end date must be in the future.' using errcode = 'P0001';
  end if;
  if coalesce(cardinality(p_places), 0) = 0 then raise exception 'Choose a place.' using errcode = 'P0001'; end if;
  select * into r from public.access_roles where code = p_job;

  if not exists (select 1 from public.members m where m.id = p_member and m.status = 'active') then
    raise exception 'Choose an active member from your own area.' using errcode = 'P0001';
  end if;
  if not private.is_state_office() then
    base := private.my_secretary_unit_ids() || private.my_media_admin_unit_ids() || private.my_study_admin_unit_ids();
    if not exists (
      select 1 from public.units u
      where u.ancestors && base
        and (u.id = (select m.home_branch_id from public.members m where m.id = p_member)
          or exists (select 1 from public.seats s where s.member_id = p_member and s.unit_id = u.id))
    ) then
      raise exception 'Choose an active member from your own area.' using errcode = 'P0001';
    end if;
  end if;

  perform private.close_ended_access(p_member);

  foreach pl in array array(select distinct x from unnest(p_places) x) loop
    kind := case when pl like 'ac:%' then 'assembly_constituency' when pl like 'lb:%' then 'local_body' else 'unit' end;
    pid := case when kind = 'unit' then pl else substr(pl, 4) end;
    if not private.access_can_give(p_job, kind, pid) then
      raise exception 'You cannot give this access here.' using errcode = '42501';
    end if;
    if exists (select 1 from private.all_access a
               where a.member_id = p_member and a.job = p_job and a.revoked_at is null
                 and private.access_covers(a.place_type, a.place_id, kind, pid)
                 and not (a.place_type = kind and a.place_id = pid and a.ends_at is distinct from p_ends_at)) then
      continue;
    end if;
    perform private.access_close(a.job, a.id, 'replaced', me)
    from private.all_access a
    where a.member_id = p_member and a.job = p_job and a.revoked_at is null
      and private.access_covers(kind, pid, a.place_type, a.place_id);

    if p_job = 'branch_voter' then
      insert into public.branch_voter_admins (member_id, branch_id, granted_by, ends_at, note)
      values (p_member, pid, me, p_ends_at, left(coalesce(p_note, ''), 300)) returning id into fresh;
    elsif p_job = 'media_admin' then
      insert into public.media_admins (member_id, unit_id, granted_by, ends_at, note)
      values (p_member, pid, me, p_ends_at, left(coalesce(p_note, ''), 300)) returning id into fresh;
    elsif p_job = 'study_admin' then
      insert into public.study_admins (member_id, unit_id, granted_by, ends_at, note)
      values (p_member, pid, me, p_ends_at, left(coalesce(p_note, ''), 300)) returning id into fresh;
    elsif p_job in ('dyfi_incharge', 'sfi_incharge') then
      insert into public.mass_org_incharges (member_id, org_id, unit_id, granted_by, ends_at, note)
      values (p_member, split_part(p_job, '_', 1), pid, me, p_ends_at, left(coalesce(p_note, ''), 300)) returning id into fresh;
    else
      insert into public.access_grants (member_id, role_code, place_type, ac_id, local_body_id, granted_by, ends_at, note)
      values (p_member, p_job, kind, case when kind = 'assembly_constituency' then pid::uuid end,
              case when kind = 'local_body' then pid::uuid end, me, p_ends_at, left(coalesce(p_note, ''), 300))
      returning id into fresh;
    end if;
    select a.place_name into nm from private.all_access a where a.job = p_job and a.id = fresh;
    names := names || nm;
  end loop;

  if names = '{}' then raise exception 'already_has_access' using errcode = '23505'; end if;

  perform private.notify_push(jsonb_build_object(
    'type', 'direct', 'member_ids', jsonb_build_array(p_member),
    'title', 'You are now ' || case when p_job = 'electoral_admin' then 'an ' else 'a ' end || r.name,
    'body', array_to_string(names, ', '),
    'data', jsonb_build_object('type', case when p_job in ('media_admin', 'study_admin') then p_job
                                            when p_job in ('dyfi_incharge', 'sfi_incharge') then 'mass_org'
                                            else 'voter_admin' end)));
  return cardinality(names);
end $function$;
