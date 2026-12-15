-- One way to give access: Who -> What (4 jobs) -> Where.
--   branch_voter    Voter admin      branches                    branch / local / area / district secretary, State office
--   electoral_admin Electoral admin  constituency or panchayat   district secretary, State office
--   media_admin     Media admin      committee                   as before (secretary or media admin above it)
--   study_admin     Study admin      committee                   as before (secretary or study admin above it, State office)
-- Positions give their own access; only these four are handed out.
-- The four tables stay where they are, so everything that reads them keeps
-- working. One view and one set of functions sit on top.

-- ------------------------------------------------------------ the 4 jobs

insert into public.access_permissions (code, label, area) values
  ('families.add', 'Add family members who are not on the roll', 'voters'),
  ('media.post', 'Post posters, videos and notices in Media', 'media'),
  ('media.remove', 'Remove wrong posts in this area', 'media'),
  ('study.add', 'Add books, notes and history to the Study Centre', 'study'),
  ('study.approve', 'Approve what others add in this area', 'study')
on conflict (code) do nothing;

insert into public.access_roles (code, name, description, tree, sort, module, responsibilities) values
  ('branch_voter', 'Voter admin', 'Visits houses, sees and updates the voters of the branches you choose', 'party', 1, 'voters',
   array['Mark each house visit on the same day',
         'Mark a voter''s stand only from what you saw or heard yourself',
         'Keep voters'' details inside the party: no screenshots or lists outside',
         'Tell the person who gave you access when something in the list looks wrong']),
  ('electoral_admin', 'Electoral admin', 'Uploads rolls, links houses to branches and looks after the voters of a constituency or panchayat', 'place', 2, 'voters',
   array['Upload the new roll PDF when a new roll is published',
         'Link houses to the right party branches',
         'Check duplicates and suspicious votes',
         'Mark a voter''s stand only from what you saw or heard yourself',
         'Keep voters'' details inside the party: no screenshots or lists outside']),
  ('media_admin', 'Media admin', 'Posts in Media for a committee and everything below it', 'party', 3, 'media',
   array['Post only what the committee has agreed to',
         'Check names, dates and photos before you post',
         'Remove a wrong post at once and tell the secretary']),
  ('study_admin', 'Study admin', 'Adds and approves study material for a committee and everything below it', 'party', 4, 'study',
   array['Add only material you have checked, with its source',
         'Review what others add within a few days',
         'Return material with a clear note when something is missing'])
on conflict (code) do nothing;

insert into public.access_role_permissions (role_code, permission_code) values
  ('branch_voter', 'voters.view'), ('branch_voter', 'voters.update'), ('branch_voter', 'families.add'),
  ('electoral_admin', 'voters.view'), ('electoral_admin', 'voters.update'), ('electoral_admin', 'families.add'),
  ('electoral_admin', 'rolls.upload'), ('electoral_admin', 'houses.link'),
  ('media_admin', 'media.post'), ('media_admin', 'media.remove'),
  ('study_admin', 'study.add'), ('study_admin', 'study.approve')
on conflict do nothing;

-- ---------------------------------------------- the same details on all four

alter table public.branch_voter_admins
  add column if not exists ends_at timestamptz,
  add column if not exists note text not null default '',
  add column if not exists seen_at timestamptz,
  add column if not exists given_from text references public.units (id),
  add column if not exists end_reason text,
  add column if not exists reviewed_by uuid references public.members (id),
  add column if not exists reviewed_at timestamptz;
alter table public.media_admins
  add column if not exists ends_at timestamptz,
  add column if not exists note text not null default '',
  add column if not exists seen_at timestamptz,
  add column if not exists given_from text references public.units (id),
  add column if not exists end_reason text,
  add column if not exists reviewed_by uuid references public.members (id),
  add column if not exists reviewed_at timestamptz;
alter table public.study_admins
  add column if not exists ends_at timestamptz,
  add column if not exists note text not null default '',
  add column if not exists seen_at timestamptz,
  add column if not exists given_from text references public.units (id),
  add column if not exists end_reason text,
  add column if not exists reviewed_by uuid references public.members (id),
  add column if not exists reviewed_at timestamptz;
alter table public.access_grants
  add column if not exists given_from text references public.units (id),
  add column if not exists end_reason text,
  add column if not exists reviewed_by uuid references public.members (id),
  add column if not exists reviewed_at timestamptz;

create index if not exists branch_voter_admins_given_from_idx on public.branch_voter_admins (given_from);
create index if not exists branch_voter_admins_reviewed_by_idx on public.branch_voter_admins (reviewed_by);
create index if not exists media_admins_given_from_idx on public.media_admins (given_from);
create index if not exists media_admins_reviewed_by_idx on public.media_admins (reviewed_by);
create index if not exists study_admins_given_from_idx on public.study_admins (given_from);
create index if not exists study_admins_reviewed_by_idx on public.study_admins (reviewed_by);
create index if not exists study_admins_unit_idx on public.study_admins (unit_id);
create index if not exists access_grants_given_from_idx on public.access_grants (given_from);
create index if not exists access_grants_reviewed_by_idx on public.access_grants (reviewed_by);

comment on column public.branch_voter_admins.given_from is 'The committee whose secretary gave it; a new secretary there is asked to keep or remove it';
comment on column public.access_grants.given_from is 'The committee whose secretary gave it; a new secretary there is asked to keep or remove it';

-- --------------------------------------------------------- one view of all

create or replace view private.all_access as
select 'branch_voter'::text as job, a.id, a.member_id, 'unit'::text as place_type, a.branch_id as place_id,
       null::uuid as district_id, u.name as place_name, u.level::text as place_kind, coalesce(p.name, '') as place_detail,
       a.granted_by, a.given_from, a.note, a.created_at, a.ends_at, a.seen_at, a.revoked_at, a.revoked_by, a.end_reason, a.reviewed_by
from public.branch_voter_admins a join public.units u on u.id = a.branch_id left join public.units p on p.id = u.parent_id
union all
select 'media_admin', a.id, a.member_id, 'unit', a.unit_id, null, u.name, u.level::text, coalesce(p.name, ''),
       a.granted_by, a.given_from, a.note, a.created_at, a.ends_at, a.seen_at, a.revoked_at, a.revoked_by, a.end_reason, a.reviewed_by
from public.media_admins a join public.units u on u.id = a.unit_id left join public.units p on p.id = u.parent_id
union all
select 'study_admin', a.id, a.member_id, 'unit', a.unit_id, null, u.name, u.level::text, coalesce(p.name, ''),
       a.granted_by, a.given_from, a.note, a.created_at, a.ends_at, a.seen_at, a.revoked_at, a.revoked_by, a.end_reason, a.reviewed_by
from public.study_admins a join public.units u on u.id = a.unit_id left join public.units p on p.id = u.parent_id
union all
select g.role_code, g.id, g.member_id, g.place_type, coalesce(g.district_id, g.ac_id, g.local_body_id)::text,
       d.id, private.place_name(g.place_type, g.district_id, g.ac_id, g.local_body_id),
       case g.place_type when 'assembly_constituency' then 'Constituency' when 'local_body' then coalesce(lb.body_type, 'Local body') else g.place_type end,
       coalesce(d.name, ''),
       g.granted_by, g.given_from, g.note, g.created_at, g.ends_at, g.seen_at, g.revoked_at, g.revoked_by, g.end_reason, g.reviewed_by
from public.access_grants g
left join public.assembly_constituencies ac on ac.id = g.ac_id
left join public.local_bodies lb on lb.id = g.local_body_id
left join public.districts d on d.id = coalesce(g.district_id, ac.district_id, lb.district_id);

revoke all on private.all_access from public, anon, authenticated;

-- ------------------------------------------------------------- who may give

create or replace function private.my_secretary_district_ids()
returns uuid[] language sql stable security definer set search_path to '' as $$
  select coalesce(array_agg(d.id), '{}')
  from public.units du
  join public.districts d on lower(d.name) = lower(coalesce(nullif(du.place, ''), du.name))
  where du.level = 'district' and du.id = any (array(select unnest(private.my_secretary_unit_ids())))
$$;

-- Electoral admin is the only job left on the place tree; every older place
-- function asks here, so they all follow the same rule.
create or replace function public.grantable_roles(p_place_type text, p_place_id uuid)
returns table(code text, name text, description text)
language sql stable security definer set search_path to '' as $$
  select r.code, r.name, r.description
  from public.access_roles r
  where r.code = 'electoral_admin'
    and p_place_type in ('assembly_constituency', 'local_body')
    and ((select private.is_state_office())
      or (p_place_type = 'assembly_constituency' and exists (
            select 1 from public.assembly_constituencies a
            where a.id = p_place_id and a.district_id = any (array(select unnest(private.my_secretary_district_ids())))))
      or (p_place_type = 'local_body' and exists (
            select 1 from public.local_bodies lb
            where lb.id = p_place_id and lb.district_id = any (array(select unnest(private.my_secretary_district_ids()))))))
$$;

create or replace function public.my_grantable_roles()
returns table(code text, name text, description text, module text, can_give boolean)
language sql stable security definer set search_path to '' as $$
  select r.code, r.name, r.description, r.module,
         (select private.is_state_office()) or (select private.my_secretary_district_ids()) <> '{}'
  from public.access_roles r where r.code = 'electoral_admin'
$$;

create or replace function public.my_manageable_places(p_role text default null::text)
returns table(place_type text, place_id uuid, place_name text, detail text)
language sql stable security definer set search_path to '' as $$
  with s as materialized (select private.is_state_office() as office, private.my_secretary_district_ids() as districts)
  select 'assembly_constituency', a.id, a.ac_number || ' ' || a.name, 'Constituency'
  from public.assembly_constituencies a, s where s.office or a.district_id = any (s.districts)
  union all
  select 'local_body', lb.id, lb.name, coalesce(lb.body_type, 'Local body')
  from public.local_bodies lb, s where s.office or lb.district_id = any (s.districts)
  order by 1, 3
$$;

create or replace function private.access_can_give(p_job text, p_place_type text, p_place_id text)
returns boolean language sql stable security definer set search_path to '' as $$
  select case
    when p_job = 'branch_voter' then p_place_type = 'unit'
      and exists (select 1 from public.units u where u.id = p_place_id and u.level = 'branch')
      and (private.is_state_office() or p_place_id = any (private.my_secretary_branch_ids()))
    when p_job = 'media_admin' then p_place_type = 'unit' and private.can_manage_media_admins(p_place_id)
    when p_job = 'study_admin' then p_place_type = 'unit' and private.can_manage_study_admins(p_place_id)
    when p_job = 'electoral_admin' and p_place_type in ('assembly_constituency', 'local_body')
      then private.can_manage_access(p_place_type, p_place_id::uuid, p_job)
    else false
  end
$$;

-- Does access at place A already cover place B?
create or replace function private.access_covers(a_type text, a_id text, b_type text, b_id text)
returns boolean language sql stable security definer set search_path to '' as $$
  select case
    when a_type = 'unit' then b_type = 'unit' and exists (select 1 from public.units u where u.id = b_id and a_id = any (u.ancestors))
    when a_type = 'assembly_constituency' and b_type <> 'unit' then private.place_covers(a_type, null, a_id::uuid, null, b_type, b_id::uuid)
    when a_type = 'local_body' and b_type <> 'unit' then private.place_covers(a_type, null, null, a_id::uuid, b_type, b_id::uuid)
    else false
  end
$$;

-- Everything the signed-in person may see, and whether they may remove it:
-- their own, what is in the area they give access in, and what their own
-- members hold.
create or replace function private.access_seen_by_me()
returns table(job text, id uuid, can_manage boolean)
language sql stable security definer set search_path to '' as $$
  with s as materialized (
    select private.my_member_id() as me, private.is_state_office() as office,
           private.my_secretary_branch_ids() as branches, private.media_manage_unit_ids() as media,
           private.managed_unit_ids() as managed, private.my_study_admin_unit_ids() as study,
           private.my_secretary_district_ids() as districts
  ), x as (
    select a.job, a.id, a.member_id, s.me, s.office, s.managed,
           case a.job
             when 'branch_voter' then s.office or a.place_id = any (s.branches)
             when 'media_admin' then a.place_id = any (s.media)
             when 'study_admin' then s.office or a.place_id = any (s.managed)
               or exists (select 1 from public.units u where u.id = a.place_id and u.ancestors && s.study)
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
$$;

-- -------------------------------------------- which committee it came from

create or replace function private.access_given_from(p_by uuid, p_path text[])
returns text language sql stable security definer set search_path to '' as $$
  select coalesce(
    (select s.unit_id from public.seats s join public.units u on u.id = s.unit_id
      where s.member_id = p_by and s.role = 'secretary' and s.unit_id = any (p_path)
      order by cardinality(u.ancestors) desc limit 1),
    (select s.unit_id from public.seats s join public.units u on u.id = s.unit_id and u.parent_id is null
      where s.member_id = p_by and s.role in ('secretary', 'secretariat') limit 1))
$$;

create or replace function private.district_unit_path(p_ac uuid, p_lb uuid)
returns text[] language sql stable security definer set search_path to '' as $$
  select coalesce((
    select u.ancestors from public.units u
    join public.districts d on lower(d.name) = lower(coalesce(nullif(u.place, ''), u.name))
    where u.level = 'district'
      and d.id = coalesce((select a.district_id from public.assembly_constituencies a where a.id = p_ac),
                          (select lb.district_id from public.local_bodies lb where lb.id = p_lb))
    limit 1), '{}')
$$;

create or replace function private.set_given_from()
returns trigger language plpgsql security definer set search_path to '' as $$
declare
  n jsonb := to_jsonb(new);
begin
  if new.given_from is null and new.granted_by is not null then
    new.given_from := private.access_given_from(new.granted_by,
      case when tg_table_name = 'access_grants' then private.district_unit_path(new.ac_id, new.local_body_id)
           else (select u.ancestors from public.units u where u.id = coalesce(n ->> 'branch_id', n ->> 'unit_id')) end);
  end if;
  return new;
end $$;

-- access_grants has ac_id and local_body_id; the party tables do not, so they
-- get their own small version.
create or replace function private.set_given_from_unit()
returns trigger language plpgsql security definer set search_path to '' as $$
declare
  n jsonb := to_jsonb(new);
begin
  if new.given_from is null and new.granted_by is not null then
    new.given_from := private.access_given_from(new.granted_by,
      (select u.ancestors from public.units u where u.id = coalesce(n ->> 'branch_id', n ->> 'unit_id')));
  end if;
  return new;
end $$;

create or replace trigger branch_voter_admins_given_from before insert on public.branch_voter_admins
  for each row execute function private.set_given_from_unit();
create or replace trigger media_admins_given_from before insert on public.media_admins
  for each row execute function private.set_given_from_unit();
create or replace trigger study_admins_given_from before insert on public.study_admins
  for each row execute function private.set_given_from_unit();
create or replace trigger access_grants_given_from before insert on public.access_grants
  for each row execute function private.set_given_from();

update public.branch_voter_admins a
   set given_from = private.access_given_from(a.granted_by, (select u.ancestors from public.units u where u.id = a.branch_id))
 where a.given_from is null and a.granted_by is not null;

-- ----------------------------------------------------------- giving, ending

create or replace function private.access_close(p_job text, p_id uuid, p_reason text, p_by uuid, p_at timestamptz default now())
returns void language plpgsql security definer set search_path to '' as $$
begin
  if p_job = 'branch_voter' then
    update public.branch_voter_admins set revoked_at = p_at, revoked_by = p_by, end_reason = p_reason where id = p_id and revoked_at is null;
  elsif p_job = 'media_admin' then
    update public.media_admins set revoked_at = p_at, revoked_by = p_by, end_reason = p_reason where id = p_id and revoked_at is null;
  elsif p_job = 'study_admin' then
    update public.study_admins set revoked_at = p_at, revoked_by = p_by, end_reason = p_reason where id = p_id and revoked_at is null;
  else
    update public.access_grants set revoked_at = p_at, revoked_by = p_by, end_reason = p_reason where id = p_id and revoked_at is null;
  end if;
end $$;

-- Access whose end date has passed. The rules already ignore it from that
-- minute; this writes it into the history.
create or replace function private.close_ended_access(p_member uuid default null)
returns void language plpgsql security definer set search_path to '' as $$
begin
  perform private.access_close(a.job, a.id, 'ended', null, a.ends_at)
  from private.all_access a
  where a.revoked_at is null and a.ends_at <= now() and (p_member is null or a.member_id = p_member);
end $$;

create or replace function public.access_give(
  p_member uuid, p_job text, p_places text[], p_ends_at timestamptz default null, p_note text default '')
returns integer language plpgsql security definer set search_path to '' as $$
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
  if p_job not in ('branch_voter', 'electoral_admin', 'media_admin', 'study_admin') then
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
    -- Already covered: nothing to do, unless only the end date is new.
    if exists (select 1 from private.all_access a
               where a.member_id = p_member and a.job = p_job and a.revoked_at is null
                 and private.access_covers(a.place_type, a.place_id, kind, pid)
                 and not (a.place_type = kind and a.place_id = pid and a.ends_at is distinct from p_ends_at)) then
      continue;
    end if;
    -- The same place with another end date, and smaller places inside this one.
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
    'data', jsonb_build_object('type', case when p_job in ('media_admin', 'study_admin') then p_job else 'voter_admin' end)));
  return cardinality(names);
end $$;

create or replace function public.access_remove(p_job text, p_id uuid)
returns void language plpgsql security definer set search_path to '' as $$
begin
  if not exists (select 1 from private.access_seen_by_me() s where s.job = p_job and s.id = p_id and s.can_manage) then
    raise exception 'You cannot remove this access.' using errcode = '42501';
  end if;
  perform private.access_close(p_job, p_id, 'removed', private.my_member_id());
end $$;

-- A new secretary keeps what the one before them gave.
create or replace function public.access_keep(p_job text, p_id uuid)
returns void language plpgsql security definer set search_path to '' as $$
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
  else
    update public.access_grants set reviewed_by = me, reviewed_at = now() where id = p_id;
  end if;
end $$;

-- The older give function, for phones that still have the older app.
create or replace function public.give_access(p_member_id uuid, p_role_code text, p_place_type text, p_place_id uuid,
  p_ends_at timestamptz default null, p_note text default '')
returns uuid language plpgsql security definer set search_path to '' as $$
declare
  v_id uuid;
begin
  if p_role_code <> 'electoral_admin' or p_place_type not in ('assembly_constituency', 'local_body') then
    raise exception 'You cannot give this access here.' using errcode = '42501';
  end if;
  perform public.access_give(p_member_id, p_role_code,
    array[case when p_place_type = 'local_body' then 'lb:' else 'ac:' end || p_place_id], p_ends_at, p_note);
  select g.id into v_id from public.access_grants g
  where g.member_id = p_member_id and g.role_code = p_role_code and g.revoked_at is null
    and coalesce(g.ac_id, g.local_body_id) = p_place_id
  order by g.created_at desc limit 1;
  return v_id;
end $$;

-- --------------------------------------------------------- stops by itself

create or replace function private.my_voter_admin_branch_ids()
returns text[] language sql stable security definer set search_path to '' as $$
  select coalesce(array_agg(a.branch_id), '{}')
  from public.branch_voter_admins a
  join public.members m on m.id = a.member_id
  where m.user_id = (select auth.uid()) and m.status = 'active' and a.revoked_at is null
    and (a.ends_at is null or a.ends_at > now())
$$;

create or replace function private.my_media_admin_unit_ids()
returns text[] language sql stable security definer set search_path to '' as $$
  select coalesce(array_agg(a.unit_id), '{}')
  from public.media_admins a
  where a.member_id = (select private.my_member_id()) and a.revoked_at is null
    and (a.ends_at is null or a.ends_at > now())
$$;

create or replace function private.my_study_admin_unit_ids()
returns text[] language sql stable security definer set search_path to '' as $$
  select coalesce(array_agg(a.unit_id), '{}')
  from public.study_admins a
  where a.member_id = (select private.my_member_id()) and a.revoked_at is null
    and (a.ends_at is null or a.ends_at > now())
$$;

create or replace function private.branch_voter_people(p_branch text)
returns uuid[] language sql stable security definer set search_path to '' as $$
  select coalesce(array_agg(distinct m.id), '{}')
  from public.members m
  where m.status = 'active' and (
    exists (select 1 from public.seats s where s.member_id = m.id and s.unit_id = p_branch and s.role = 'secretary')
    or exists (select 1 from public.branch_voter_admins a
               where a.member_id = m.id and a.branch_id = p_branch and a.revoked_at is null
                 and (a.ends_at is null or a.ends_at > now())))
$$;

-- Leaving the party, or moving out of the area, ends the access.
create or replace function private.member_access_ends()
returns trigger language plpgsql security definer set search_path to '' as $$
declare
  was text[];
  now_in text[];
begin
  if new.status is distinct from old.status and new.status <> 'active' then
    perform private.access_close(a.job, a.id, 'membership', private.my_member_id())
    from private.all_access a where a.member_id = new.id and a.revoked_at is null;
  elsif new.home_branch_id is distinct from old.home_branch_id and old.home_branch_id is not null then
    select ancestors into was from public.units where id = old.home_branch_id;
    select ancestors into now_in from public.units where id = new.home_branch_id;
    was := coalesce(was, '{}');
    now_in := coalesce(now_in, '{}');
    perform private.access_close(a.job, a.id, 'transferred', private.my_member_id())
    from private.all_access a
    cross join lateral (
      -- The area the person must stay in: the local committee of a branch,
      -- the committee itself, or the district of a constituency.
      select case
        when a.job = 'branch_voter' then (select u.parent_id from public.units u where u.id = a.place_id)
        when a.place_type = 'unit' then a.place_id
        else (select u.id from public.units u join public.districts d on lower(d.name) = lower(coalesce(nullif(u.place, ''), u.name))
              where u.level = 'district' and d.id = a.district_id limit 1) end as id) area
    where a.member_id = new.id and a.revoked_at is null
      and area.id = any (was) and not (area.id = any (now_in));
  end if;
  return null;
end $$;

create or replace trigger members_access_ends after update of home_branch_id, status on public.members
  for each row execute function private.member_access_ends();

select cron.schedule('access-ends', '13 * * * *', 'select private.close_ended_access()');

-- ---------------------------------------------------------------- reading

create or replace function private.access_to_review()
returns table(job text, id uuid) language sql stable security definer set search_path to '' as $$
  select a.job, a.id
  from private.all_access a
  where a.revoked_at is null and (a.ends_at is null or a.ends_at > now())
    and a.given_from = any (array(select unnest(private.my_secretary_unit_ids())))
    and a.member_id <> private.my_member_id()
    and a.reviewed_by is distinct from private.my_member_id()
    and a.granted_by is distinct from private.my_member_id()
    and not exists (
      select 1 from public.seats s join public.units u on u.id = s.unit_id
      where s.member_id = a.granted_by and s.unit_id = a.given_from
        and (s.role = 'secretary' or (s.role = 'secretariat' and u.parent_id is null)))
$$;

-- The 4 jobs, which of them I can give, and how many wait for my answer.
create or replace function public.access_me()
returns jsonb language sql stable security definer set search_path to '' as $$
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
          else s.office or private.managed_unit_ids() <> '{}' or private.my_study_admin_unit_ids() <> '{}' end)
        order by r.sort)
      from public.access_roles r cross join s
      where r.code in ('branch_voter', 'electoral_admin', 'media_admin', 'study_admin')))
$$;

create or replace function public.access_list(
  p_job text default null, p_query text default '', p_member uuid default null, p_place text default null,
  p_review boolean default false, p_limit integer default 300)
returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare
  q text := lower(trim(coalesce(p_query, '')));
  kind text := case when p_place like 'ac:%' then 'assembly_constituency' when p_place like 'lb:%' then 'local_body' else 'unit' end;
  pid text := case when p_place like 'ac:%' or p_place like 'lb:%' then substr(p_place, 4) else p_place end;
  out jsonb;
begin
  if private.my_member_id() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  with live as materialized (
    select a.*, s.can_manage, m.full_name
    from private.access_seen_by_me() s
    join private.all_access a on a.job = s.job and a.id = s.id
    join public.members m on m.id = a.member_id
    where a.revoked_at is null and (a.ends_at is null or a.ends_at > now())
      and (p_member is null or a.member_id = p_member)
      and (p_place is null or private.access_covers(a.place_type, a.place_id, kind, pid)
                           or private.access_covers(kind, pid, a.place_type, a.place_id))
      and (q = '' or strpos(lower(m.full_name), q) > 0 or strpos(lower(a.place_name), q) > 0)
      and (not p_review or exists (select 1 from private.access_to_review() w where w.job = a.job and w.id = a.id))
  ), page as (
    select * from live where p_job is null or job = p_job
    order by full_name, member_id, job, place_name
    limit greatest(1, least(p_limit, 500))
  )
  select jsonb_build_object(
    'counts', (select coalesce(jsonb_object_agg(c.job, c.n), '{}') from (select job, count(distinct member_id) n from live group by job) c),
    'people', (select count(distinct member_id) from live),
    'rows', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id, 'job', p.job, 'job_name', r.name, 'module', r.module,
        'member_id', p.member_id, 'name', p.full_name,
        'place_id', case p.place_type when 'assembly_constituency' then 'ac:' when 'local_body' then 'lb:' else '' end || p.place_id,
        'place', p.place_name, 'kind', p.place_kind, 'detail', p.place_detail,
        'given_by', g.full_name, 'given_at', p.created_at, 'ends_at', p.ends_at,
        'can_remove', p.can_manage, 'me', p.member_id = private.my_member_id(),
        'updated', n.c, 'last_update', n.last_at)
        order by p.full_name, p.member_id, r.sort, p.place_name)
      from page p
      join public.access_roles r on r.code = p.job
      left join public.members g on g.id = p.granted_by
      left join lateral (
        select count(*) as c, max(f.updated_at) as last_at
        from public.voter_field_notes f
        join public.voters v on v.id = f.voter_id
        join public.members mm on mm.id = p.member_id and mm.user_id = f.updated_by
        where v.branch_id = p.place_id) n on p.job = 'branch_voter'), '[]'))
  into out;
  return out;
end $$;

create or replace function public.access_log(p_limit integer default 80, p_member uuid default null)
returns jsonb language sql stable security definer set search_path to '' as $$
  with seen as materialized (
    select a.*, r.name as job_name, r.module, m.full_name
    from private.access_seen_by_me() s
    join private.all_access a on a.job = s.job and a.id = s.id
    join public.access_roles r on r.code = a.job
    join public.members m on m.id = a.member_id
    where p_member is null or a.member_id = p_member
  ), h as (
    select created_at as at, 'given' as what, granted_by as who, null::text as reason, full_name, job_name, module, place_name, ends_at from seen
    union all
    select revoked_at, 'ended', revoked_by, coalesce(end_reason, 'removed'), full_name, job_name, module, place_name, ends_at
    from seen where revoked_at is not null
    order by 1 desc
    limit greatest(1, least(p_limit, 300))
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'at', h.at, 'what', h.what, 'reason', h.reason, 'by', b.full_name, 'name', h.full_name,
    'job', h.job_name, 'module', h.module, 'place', h.place_name) order by h.at desc, h.what desc), '[]')
  from h left join public.members b on b.id = h.who
$$;

-- Places I can give a job at, with who holds it there already.
create or replace function public.access_places(
  p_job text, p_query text default '', p_empty boolean default false, p_place text default null, p_limit integer default 60)
returns jsonb language plpgsql stable security definer set search_path to '' as $$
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
  elsif p_job = 'electoral_admin' then districts := private.my_secretary_district_ids(); end if;

  with places as materialized (
    select u.id, 'unit'::text as type, u.id as ref, u.name, u.level::text as kind, coalesce(p.name, '') as detail,
           case when p_job = 'branch_voter' then u.name else lpad(cardinality(u.ancestors)::text, 2, '0') || u.name end as ord
    from public.units u left join public.units p on p.id = u.parent_id
    where p_job in ('branch_voter', 'media_admin', 'study_admin')
      and (p_job <> 'branch_voter' or u.level = 'branch')
      and ((office and p_job <> 'media_admin') or u.id = any (mine))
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
end $$;

-- What the signed-in person was given, in full (Profile and the notice).
create or replace function public.my_jobs()
returns jsonb language sql stable security definer set search_path to '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'grant_id', a.id, 'role_code', r.code, 'role_name', r.name, 'role_description', r.description,
    'place_type', a.place_type, 'place_name', a.place_name,
    'permissions', (select coalesce(jsonb_agg(p.label order by p.label), '[]') from public.access_role_permissions rp
                    join public.access_permissions p on p.code = rp.permission_code where rp.role_code = r.code),
    'responsibilities', to_jsonb(r.responsibilities),
    'ends_at', a.ends_at, 'granted_at', a.created_at,
    'granted_by_id', a.granted_by, 'granted_by_name', b.full_name,
    'granted_by_role', case when a.granted_by is not null then (select u.name from public.units u where u.id = a.given_from) end,
    'note', case when a.granted_by is not null then nullif(a.note, '') end,
    'is_new', a.seen_at is null) order by r.sort, a.place_name), '[]')
  from private.all_access a
  join public.access_roles r on r.code = a.job
  left join public.members b on b.id = a.granted_by
  where a.member_id = (select private.my_member_id())
    and a.revoked_at is null and (a.ends_at is null or a.ends_at > now())
$$;

create or replace function public.my_jobs_seen(p_ids uuid[])
returns void language plpgsql security definer set search_path to '' as $$
declare
  me uuid := private.my_member_id();
begin
  update public.branch_voter_admins set seen_at = now() where id = any (p_ids) and member_id = me and seen_at is null;
  update public.media_admins set seen_at = now() where id = any (p_ids) and member_id = me and seen_at is null;
  update public.study_admins set seen_at = now() where id = any (p_ids) and member_id = me and seen_at is null;
  update public.access_grants set seen_at = now() where id = any (p_ids) and member_id = me and seen_at is null;
end $$;

revoke all on function public.access_give(uuid, text, text[], timestamptz, text) from public, anon;
revoke all on function public.access_remove(text, uuid) from public, anon;
revoke all on function public.access_keep(text, uuid) from public, anon;
revoke all on function public.access_me() from public, anon;
revoke all on function public.access_list(text, text, uuid, text, boolean, integer) from public, anon;
revoke all on function public.access_log(integer, uuid) from public, anon;
revoke all on function public.access_places(text, text, boolean, text, integer) from public, anon;
revoke all on function public.my_jobs() from public, anon;
revoke all on function public.my_jobs_seen(uuid[]) from public, anon;
grant execute on function public.access_give(uuid, text, text[], timestamptz, text) to authenticated;
grant execute on function public.access_remove(text, uuid) to authenticated;
grant execute on function public.access_keep(text, uuid) to authenticated;
grant execute on function public.access_me() to authenticated;
grant execute on function public.access_list(text, text, uuid, text, boolean, integer) to authenticated;
grant execute on function public.access_log(integer, uuid) to authenticated;
grant execute on function public.access_places(text, text, boolean, text, integer) to authenticated;
grant execute on function public.my_jobs() to authenticated;
grant execute on function public.my_jobs_seen(uuid[]) to authenticated;

revoke all on function private.my_secretary_district_ids() from public, anon, authenticated;
revoke all on function private.access_can_give(text, text, text) from public, anon, authenticated;
revoke all on function private.access_covers(text, text, text, text) from public, anon, authenticated;
revoke all on function private.access_seen_by_me() from public, anon, authenticated;
revoke all on function private.access_given_from(uuid, text[]) from public, anon, authenticated;
revoke all on function private.district_unit_path(uuid, uuid) from public, anon, authenticated;
revoke all on function private.set_given_from() from public, anon, authenticated;
revoke all on function private.set_given_from_unit() from public, anon, authenticated;
revoke all on function private.access_close(text, uuid, text, uuid, timestamptz) from public, anon, authenticated;
revoke all on function private.close_ended_access(uuid) from public, anon, authenticated;
revoke all on function private.member_access_ends() from public, anon, authenticated;
revoke all on function private.access_to_review() from public, anon, authenticated;

-- The old Booths & wards table gave access by a side door; nothing uses it now.
alter policy "State office assigns geography roles" on public.geo_admins using (false) with check (false);

-- ------------------------------ people with the older roles become Electoral admins

with old as (
  select g.*, r.name as role_name from public.access_grants g join public.access_roles r on r.code = g.role_code
  where g.role_code in ('voter_admin', 'voter_lead', 'voter_coordinator')
    and g.place_type in ('assembly_constituency', 'local_body')
    and g.revoked_at is null and (g.ends_at is null or g.ends_at > now())
)
insert into public.access_grants (member_id, role_code, place_type, ac_id, local_body_id, ends_at, note, given_from)
select o.member_id, 'electoral_admin', o.place_type, o.ac_id, o.local_body_id, o.ends_at, 'Changed from ' || o.role_name,
       (select u.id from public.units u where u.id = any (private.district_unit_path(o.ac_id, o.local_body_id)) and u.level = 'district')
from old o;

update public.access_grants set revoked_at = now(), end_reason = 'replaced'
where role_code in ('voter_admin', 'voter_lead', 'voter_coordinator') and revoked_at is null;
