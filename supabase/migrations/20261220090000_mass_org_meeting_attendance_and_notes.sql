-- DYFI / SFI work the party way: no monthly report to send. Meetings get
-- attendance (everyone starts present, the secretary taps absentees) and a
-- short note after the meeting (how things are going, issues, help needed).
-- Figures are worked out from what is logged; committees above read them.

alter table public.mass_org_programmes
  add column if not exists expected integer,
  add column if not exists attendance_at timestamptz;

create table if not exists public.mass_org_attendance (
  programme_id uuid not null references public.mass_org_programmes(id) on delete cascade,
  person_id uuid not null references public.mass_org_people(id),
  status text not null check (status in ('absent', 'leave')),
  marked_by uuid references public.mass_org_people(id),
  marked_at timestamptz not null default now(),
  primary key (programme_id, person_id)
);
alter table public.mass_org_attendance enable row level security;
create index if not exists mass_org_attendance_person on public.mass_org_attendance(person_id);
create index if not exists mass_org_attendance_marked_by on public.mass_org_attendance(marked_by);

create table if not exists public.mass_org_notes (
  id uuid primary key default gen_random_uuid(),
  programme_id uuid not null unique references public.mass_org_programmes(id) on delete cascade,
  org_id text not null references public.mass_orgs(id),
  unit_id text not null references public.mass_org_units(id),
  mood text not null check (mood in ('good', 'attention', 'serious')),
  work_done text not null default '',
  issues text not null default '',
  help_needed text not null default '',
  written_by uuid references public.mass_org_people(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  is_demo boolean not null default false
);
alter table public.mass_org_notes enable row level security;
create index if not exists mass_org_notes_unit on public.mass_org_notes(unit_id, created_at desc);
create index if not exists mass_org_notes_org on public.mass_org_notes(org_id);
create index if not exists mass_org_notes_written_by on public.mass_org_notes(written_by);

-- Who is expected at a meeting.
-- A unit's meeting: everyone in the unit (members and office-bearers).
-- A committee's meeting: its office-bearers and the secretaries of the
-- committees directly below it.
create or replace function private.mo_meeting_people(p_programme uuid)
returns table (person_id uuid, name text, role text, unit_id text)
language sql stable security definer set search_path = ''
as $$
  with p as (
    select pr.unit_id, u.level_key from public.mass_org_programmes pr
      join public.mass_org_units u on u.id = pr.unit_id where pr.id = p_programme
  ), people as (
    select r.person_id, r.role, r.unit_id from public.mass_org_roles r, p
     where r.ended_on is null and r.unit_id = p.unit_id
       and (p.level_key = 'unit' or r.role <> 'member')
    union all
    select r.person_id, r.role, r.unit_id from public.mass_org_roles r
      join public.mass_org_units c on c.id = r.unit_id, p
     where p.level_key <> 'unit' and r.ended_on is null
       and c.parent_id = p.unit_id and r.role = 'secretary'
  )
  select distinct on (x.person_id) x.person_id, pe.full_name, x.role, x.unit_id
    from people x join public.mass_org_people pe on pe.id = x.person_id
   order by x.person_id,
            case x.role when 'secretary' then 0 when 'president' then 1 when 'reporter' then 2 else 3 end
$$;

-- Marking attendance and reading the names: the meeting's own committee and
-- the committee directly above (the same people who may see a unit's members).
create or replace function private.mo_can_mark(p_unit text)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.mass_org_roles r
      join public.mass_org_units u on u.id = p_unit
     where r.person_id = (select private.mo_my_person_id())
       and r.ended_on is null and r.role <> 'member'
       and (r.unit_id = u.id or r.unit_id = u.parent_id))
$$;

create or replace function public.mo_meeting_attendance(p_id uuid)
returns table (person_id uuid, name text, role text, unit_id text, status text)
language plpgsql stable security definer set search_path = ''
as $$
declare p public.mass_org_programmes;
begin
  select * into p from public.mass_org_programmes where id = p_id;
  if p.id is null or not private.mo_can_mark(p.unit_id) then
    raise exception 'Only the committee''s office-bearers can see attendance.' using errcode = 'P0001';
  end if;
  return query
    select m.person_id, m.name, m.role, m.unit_id, coalesce(a.status, 'present')
      from private.mo_meeting_people(p_id) m
      left join public.mass_org_attendance a on a.programme_id = p_id and a.person_id = m.person_id
     order by case m.role when 'secretary' then 0 when 'president' then 1 when 'reporter' then 2 else 3 end, m.name;
end $$;

create or replace function public.mo_mark_attendance(p_id uuid, p_absent uuid[] default '{}', p_leave uuid[] default '{}')
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  p public.mass_org_programmes;
  v_expected int;
  v_away int;
begin
  select * into p from public.mass_org_programmes where id = p_id;
  if p.id is null or not private.mo_can_mark(p.unit_id) then
    raise exception 'Only the committee''s office-bearers can mark attendance.' using errcode = 'P0001';
  end if;
  if p.kind <> 'meeting' then raise exception 'Attendance is marked for meetings only.' using errcode = 'P0001'; end if;
  if p.status = 'cancelled' then raise exception 'This meeting was cancelled.' using errcode = 'P0001'; end if;
  if p.starts_at > now() + interval '2 hours' then
    raise exception 'Mark attendance once the meeting has started.' using errcode = 'P0001';
  end if;
  if p.attendance_at is not null and p.attendance_at < now() - interval '7 days' then
    raise exception 'Attendance was marked more than 7 days ago and can no longer be changed.' using errcode = 'P0001';
  end if;

  delete from public.mass_org_attendance where programme_id = p_id;
  insert into public.mass_org_attendance (programme_id, person_id, status, marked_by)
  select p_id, m.person_id,
         case when m.person_id = any (coalesce(p_leave, '{}')) then 'leave' else 'absent' end,
         private.mo_my_person_id()
    from private.mo_meeting_people(p_id) m
   where m.person_id = any (coalesce(p_absent, '{}') || coalesce(p_leave, '{}'));

  select count(*) into v_expected from private.mo_meeting_people(p_id);
  select count(*) into v_away from public.mass_org_attendance where programme_id = p_id;

  update public.mass_org_programmes
     set status = 'held', expected = v_expected, attended = v_expected - v_away,
         attendance_at = coalesce(attendance_at, now()),
         logged_at = coalesce(logged_at, now()), logged_by = coalesce(logged_by, private.mo_my_person_id()),
         updated_at = now()
   where id = p_id;
end $$;

-- The note after a meeting: the committee's secretary or president.
create or replace function public.mo_save_note(p_id uuid, p_mood text, p_work text default '', p_issues text default '', p_help text default '')
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  p public.mass_org_programmes;
  u public.mass_org_units;
  old public.mass_org_notes;
  v_id uuid;
  v_help text := btrim(coalesce(p_help, ''));
  v_title text;
  v_issue text := coalesce(nullif(btrim(coalesce(p_issues, '')), ''), 'Their meeting says things are serious.');
  v_above uuid[];
  v_parent uuid[];
begin
  select * into p from public.mass_org_programmes where id = p_id;
  if p.id is null then raise exception 'Meeting not found.' using errcode = 'P0001'; end if;
  select * into u from public.mass_org_units where id = p.unit_id;
  if not exists (select 1 from public.mass_org_roles r
                  where r.person_id = private.mo_my_person_id() and r.ended_on is null
                    and r.unit_id = p.unit_id and r.role in ('secretary', 'president')) then
    raise exception 'Only the committee''s secretary or president writes this note.' using errcode = 'P0001';
  end if;
  if p.kind <> 'meeting' then raise exception 'A note is written after a meeting.' using errcode = 'P0001'; end if;
  if p.status = 'cancelled' then raise exception 'This meeting was cancelled.' using errcode = 'P0001'; end if;
  if p.starts_at > now() + interval '2 hours' then
    raise exception 'Write the note once the meeting has started.' using errcode = 'P0001';
  end if;
  if p_mood is null or p_mood not in ('good', 'attention', 'serious') then
    raise exception 'Choose how things are going.' using errcode = 'P0001';
  end if;
  select * into old from public.mass_org_notes where programme_id = p_id;
  if old.id is not null and old.created_at < now() - interval '7 days' then
    raise exception 'This note was written more than 7 days ago and can no longer be changed.' using errcode = 'P0001';
  end if;

  insert into public.mass_org_notes (programme_id, org_id, unit_id, mood, work_done, issues, help_needed, written_by)
  values (p_id, p.org_id, p.unit_id, p_mood, btrim(coalesce(p_work, '')), btrim(coalesce(p_issues, '')), v_help,
          private.mo_my_person_id())
  on conflict (programme_id) do update
     set mood = excluded.mood, work_done = excluded.work_done, issues = excluded.issues,
         help_needed = excluded.help_needed, updated_at = now()
  returning id into v_id;

  if p.status = 'planned' then
    update public.mass_org_programmes set status = 'held', logged_at = coalesce(logged_at, now()),
           logged_by = coalesce(logged_by, private.mo_my_person_id()), updated_at = now()
     where id = p_id;
  end if;

  v_title := (select short_name from public.mass_orgs where id = p.org_id) || ' · ' || u.name;

  -- Serious (newly): office-bearers of every committee above, and the party
  -- area's secretary and in-charge.
  if p_mood = 'serious' and (old.id is null or old.mood <> 'serious') then
    select coalesce(array_agg(distinct r.person_id), '{}') into v_above
      from public.mass_org_roles r
     where r.ended_on is null and r.role in ('secretary', 'president')
       and r.unit_id = any (u.ancestors) and r.unit_id <> u.id;
    perform private.mo_push_people(v_above, 'Serious: ' || v_title, v_issue,
      jsonb_build_object('type', 'mo_note', 'programme_id', p_id));
    if u.party_unit_id is not null then
      perform private.mo_push_members(private.mo_area_readers(u.party_unit_id, p.org_id), 'Serious: ' || v_title, v_issue,
        jsonb_build_object('type', 'mo_note', 'programme_id', p_id));
    end if;
  end if;

  -- Help asked (newly): the committee directly above; for a block / area,
  -- also the party area's secretary and in-charge.
  if v_help <> '' and (old.id is null or old.help_needed = '') then
    select coalesce(array_agg(distinct r.person_id), '{}') into v_parent
      from public.mass_org_roles r
     where r.ended_on is null and r.role in ('secretary', 'president') and r.unit_id = u.parent_id;
    perform private.mo_push_people(v_parent, 'Help needed: ' || v_title, v_help,
      jsonb_build_object('type', 'mo_note', 'programme_id', p_id));
    if private.mo_is_reporting_unit(u.id) and u.party_unit_id is not null then
      perform private.mo_push_members(private.mo_area_readers(u.party_unit_id, p.org_id), 'Help needed: ' || v_title, v_help,
        jsonb_build_object('type', 'mo_note', 'programme_id', p_id));
    end if;
  end if;
  return v_id;
end $$;

-- Notes this person may read. Own side: office-bearers of the committee and
-- of every committee above. Party side: full for the area secretary, those
-- above and the in-charge; others on the Area Committee see the mood only.
create or replace function public.mo_notes(p_days integer default 200)
returns table (id uuid, programme_id uuid, org_id text, unit_id text, mood text,
               work_done text, issues text, help_needed text, written_by text,
               created_at timestamptz, updated_at timestamptz, full_access boolean)
language sql stable security definer set search_path = ''
as $$
  with mine as (select private.mo_my_office_unit_ids() ids),
  party as (select * from private.mo_party_area_access())
  select n.id, n.programme_id, n.org_id, n.unit_id, n.mood,
         case when f.full_access then n.work_done else '' end,
         case when f.full_access then n.issues else '' end,
         case when f.full_access then n.help_needed else '' end,
         case when f.full_access then coalesce(pe.full_name, '') else '' end,
         n.created_at, n.updated_at, f.full_access
    from public.mass_org_notes n
    join public.mass_org_units u on u.id = n.unit_id
    left join public.mass_org_people pe on pe.id = n.written_by
    cross join lateral (
      select bool_or(x) as full_access from (
        select true x from mine where u.ancestors && mine.ids
        union all
        select a.full_access from party a where a.area_id = u.party_unit_id and a.org_id = n.org_id
      ) s
    ) f
   where n.created_at > now() - make_interval(days => p_days)
     and f.full_access is not null
   order by n.created_at desc
   limit 2000
$$;

-- The party side gets "expected" too, to work out attendance.
drop function if exists public.mo_party_programmes(timestamptz, timestamptz);
create function public.mo_party_programmes(p_from timestamptz default now() - interval '120 days',
                                           p_to timestamptz default now() + interval '365 days')
returns table (id uuid, org_id text, unit_id text, area_id text, kind text, title text,
               starts_at timestamptz, venue text, campaign text, status text, going integer,
               attended integer, kind_count integer, outcome text, photos text[],
               logged_at timestamptz, full_access boolean, expected integer)
language sql stable security definer set search_path = ''
as $$
  select p.id, p.org_id, p.unit_id, u.party_unit_id, p.kind, p.title,
         p.starts_at, p.venue, p.campaign, p.status,
         p.going, p.attended, p.kind_count,
         case when a.full_access then p.outcome end,
         case when a.full_access then p.photos else '{}'::text[] end,
         p.logged_at, a.full_access, p.expected
    from public.mass_org_programmes p
    join public.mass_org_units u on u.id = p.unit_id
    join private.mo_party_area_access() a
      on a.area_id = u.party_unit_id and a.org_id = p.org_id
   where p.starts_at >= p_from and p.starts_at < p_to
   order by p.starts_at
   limit 3000
$$;

revoke all on function public.mo_meeting_attendance(uuid) from public, anon;
revoke all on function public.mo_mark_attendance(uuid, uuid[], uuid[]) from public, anon;
revoke all on function public.mo_save_note(uuid, text, text, text, text) from public, anon;
revoke all on function public.mo_notes(integer) from public, anon;
revoke all on function public.mo_party_programmes(timestamptz, timestamptz) from public, anon;
grant execute on function public.mo_meeting_attendance(uuid) to authenticated;
grant execute on function public.mo_mark_attendance(uuid, uuid[], uuid[]) to authenticated;
grant execute on function public.mo_save_note(uuid, text, text, text, text) to authenticated;
grant execute on function public.mo_notes(integer) to authenticated;
grant execute on function public.mo_party_programmes(timestamptz, timestamptz) to authenticated;
revoke all on function private.mo_meeting_people(uuid) from public, anon, authenticated;
revoke all on function private.mo_can_mark(text) from public, anon, authenticated;

-- The monthly report is no longer used: stop its reminders. The table and
-- the sent reports stay as history.
do $$ begin
  perform cron.unschedule(j.jobid) from cron.job j
   where j.jobname in ('mo-report-reminder-first', 'mo-report-reminder-last', 'mo-report-reminder-late');
end $$;
