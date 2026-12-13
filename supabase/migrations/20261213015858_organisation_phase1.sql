-- Party Organisation, phase 1 (see the concept note "Party Organisation").
--
--  * Meetings come back: committee/branch meetings and the general body (GB),
--    which only a local committee calls, for every branch under it.
--  * "Can't attend" with a reason; secretaries see it as leave.
--  * Attendance: everyone starts present, the secretary marks who was absent.
--    In a GB each branch secretary marks their own branch; the local
--    secretary can mark any branch still waiting.
--  * Minutes carry a decision per agenda point.
--  * Tasks get a type, details and a progress note; standing responsibilities.
--  * Complaints go straight to the district secretary, nobody in between.
--  * Reports, analysis and "needs attention" for every secretary's own tree.
--  * Party journey for each member, built from what happens in the app.
--  * Reminders the evening before (6 pm) and the morning of (7 am).

-- ------------------------------------------------------------ meetings

alter table public.meetings
  add column if not exists kind text not null default 'committee'
    check (kind in ('committee', 'general_body')),
  add column if not exists agenda_decisions text[] not null default '{}',
  add column if not exists invited_count integer not null default 0,
  add column if not exists present_count integer not null default 0,
  add column if not exists attendance_marked_at timestamptz,
  add column if not exists reminded_eve_at timestamptz,
  add column if not exists reminded_day_at timestamptz;

create index if not exists meetings_unit_starts_idx on public.meetings (unit_id, starts_at desc);

-- Only a local committee calls a general body.
drop policy if exists "Secretaries add meetings" on public.meetings;
create policy "Secretaries add meetings" on public.meetings
  for insert to authenticated with check (
    unit_id = any ((select private.my_secretary_unit_ids())::text[])
    and (kind = 'committee'
         or exists (select 1 from public.units u where u.id = unit_id and u.level = 'local'))
  );

-- Branch members are invited to their local committee's general body, so they
-- must see it too.
drop policy if exists "Members see general bodies they are called to" on public.meetings;
create policy "Members see general bodies they are called to" on public.meetings
  for select to authenticated using (
    kind = 'general_body' and unit_id = any ((select private.my_report_unit_ids())::text[])
  );

-- Who is called to a meeting. Committee (and branch) meetings: everyone on
-- that committee. General body: every active member of every branch under
-- the local committee. branch_id is only set for a general body.
create or replace function private.meeting_invitees(p_meeting uuid)
returns table (member_id uuid, branch_id text)
language sql stable security definer set search_path = '' as $$
  select s.member_id, null::text
  from public.meetings mt
  join public.seats s on s.unit_id = mt.unit_id
  join public.members m on m.id = s.member_id and m.status = 'active'
  where mt.id = p_meeting and mt.kind = 'committee'
  union
  select m.id, m.home_branch_id
  from public.meetings mt
  join public.units b on b.level = 'branch' and mt.unit_id = any (b.ancestors)
  join public.members m on m.home_branch_id = b.id and m.status = 'active'
  where mt.id = p_meeting and mt.kind = 'general_body'
$$;

-- ------------------------------------------------- "can't attend" replies

create table if not exists public.meeting_responses (
  meeting_id uuid not null references public.meetings (id) on delete cascade,
  member_id uuid not null references public.members (id) on delete cascade,
  response text not null check (response in ('coming', 'cant')),
  reason text not null default '' check (reason in ('', 'health', 'work', 'travel', 'family', 'other')),
  note text not null default '',
  updated_at timestamptz not null default now(),
  primary key (meeting_id, member_id)
);
create index if not exists meeting_responses_member_idx on public.meeting_responses (member_id);

alter table public.meeting_responses enable row level security;
drop policy if exists "Member and their secretaries read replies" on public.meeting_responses;
create policy "Member and their secretaries read replies" on public.meeting_responses
  for select to authenticated using (
    member_id = (select private.my_member_id())
    or exists (select 1 from public.meetings mt
               where mt.id = meeting_id
                 and mt.unit_id = any ((select private.managed_unit_ids())::text[]))
    or (select private.can_manage_member(member_id))
  );
revoke all on public.meeting_responses from anon;
revoke insert, update, delete on public.meeting_responses from authenticated;
grant select on public.meeting_responses to authenticated;

create or replace function public.respond_to_meeting(
  p_meeting uuid, p_response text, p_reason text default '', p_note text default ''
) returns void language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := private.my_member_id();
  v_mt public.meetings;
begin
  select * into v_mt from public.meetings where id = p_meeting;
  if v_mt.id is null then
    raise exception 'This meeting is no longer there.' using errcode = 'P0001';
  end if;
  if not exists (select 1 from private.meeting_invitees(p_meeting) i where i.member_id = v_me) then
    raise exception 'You are not called to this meeting.' using errcode = 'P0001';
  end if;
  if v_mt.status = 'held' or v_mt.attendance_marked_at is not null then
    raise exception 'Attendance for this meeting is already marked.' using errcode = 'P0001';
  end if;
  if p_response not in ('coming', 'cant') then
    raise exception 'Choose coming or can''t attend.' using errcode = 'P0001';
  end if;
  insert into public.meeting_responses (meeting_id, member_id, response, reason, note, updated_at)
  values (p_meeting, v_me, p_response,
          case when p_response = 'cant' then coalesce(nullif(p_reason, ''), 'other') else '' end,
          case when p_response = 'cant' then left(coalesce(trim(p_note), ''), 300) else '' end,
          now())
  on conflict (meeting_id, member_id) do update
    set response = excluded.response, reason = excluded.reason, note = excluded.note, updated_at = now();
end $$;
revoke all on function public.respond_to_meeting(uuid, text, text, text) from public, anon;
grant execute on function public.respond_to_meeting(uuid, text, text, text) to authenticated;

-- --------------------------------------------------------------- attendance

create table if not exists public.meeting_attendance (
  meeting_id uuid not null references public.meetings (id) on delete cascade,
  member_id uuid not null references public.members (id) on delete cascade,
  branch_id text references public.units (id) on delete set null,
  status text not null check (status in ('present', 'leave', 'absent')),
  marked_by uuid references public.members (id) on delete set null,
  marked_at timestamptz not null default now(),
  primary key (meeting_id, member_id)
);
create index if not exists meeting_attendance_member_idx on public.meeting_attendance (member_id);

alter table public.meeting_attendance enable row level security;
drop policy if exists "Those who see the meeting see its attendance" on public.meeting_attendance;
create policy "Those who see the meeting see its attendance" on public.meeting_attendance
  for select to authenticated using (
    member_id = (select private.my_member_id())
    or exists (select 1 from public.meetings mt
               where mt.id = meeting_id
                 and mt.unit_id = any ((select private.visible_unit_ids())::text[]))
    or (branch_id is not null and branch_id = any ((select private.managed_unit_ids())::text[]))
  );
revoke all on public.meeting_attendance from anon;
revoke insert, update, delete on public.meeting_attendance from authenticated;
grant select on public.meeting_attendance to authenticated;

-- Marks one meeting (or, for a general body, one branch of it). Everyone
-- called is present except those listed as absent or on leave.
create or replace function public.save_attendance(
  p_meeting uuid, p_branch text, p_absent uuid[], p_leave uuid[]
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_mt public.meetings;
  v_me uuid := private.my_member_id();
  v_managed text[] := private.managed_unit_ids();
  v_present int; v_invited int;
begin
  select * into v_mt from public.meetings where id = p_meeting;
  if v_mt.id is null then
    raise exception 'This meeting is no longer there.' using errcode = 'P0001';
  end if;
  if v_mt.starts_at > now() + interval '2 hours' then
    raise exception 'Attendance can be marked once the meeting starts.' using errcode = 'P0001';
  end if;
  if v_mt.kind = 'general_body' then
    if p_branch is null then
      raise exception 'Choose the branch.' using errcode = 'P0001';
    end if;
    if not (p_branch = any (v_managed)) or not exists (
         select 1 from public.units b where b.id = p_branch and v_mt.unit_id = any (b.ancestors)) then
      raise exception 'You can mark attendance only for your own branch.' using errcode = 'P0001';
    end if;
  elsif not (v_mt.unit_id = any (v_managed)) then
    raise exception 'Only the committee''s secretary marks attendance.' using errcode = 'P0001';
  end if;

  delete from public.meeting_attendance a
  where a.meeting_id = p_meeting
    and (v_mt.kind = 'committee' or a.branch_id = p_branch);

  insert into public.meeting_attendance (meeting_id, member_id, branch_id, status, marked_by)
  select p_meeting, i.member_id, i.branch_id,
         case when i.member_id = any (coalesce(p_absent, '{}')) then 'absent'
              when i.member_id = any (coalesce(p_leave, '{}')) then 'leave'
              else 'present' end,
         v_me
  from private.meeting_invitees(p_meeting) i
  where v_mt.kind = 'committee' or i.branch_id = p_branch;

  select count(*) into v_invited from private.meeting_invitees(p_meeting);
  select count(*) filter (where status = 'present') into v_present
  from public.meeting_attendance where meeting_id = p_meeting;

  update public.meetings
     set invited_count = v_invited, present_count = v_present, attendance_marked_at = now()
   where id = p_meeting;

  return jsonb_build_object('present', v_present, 'invited', v_invited);
end $$;
revoke all on function public.save_attendance(uuid, text, uuid[], uuid[]) from public, anon;
grant execute on function public.save_attendance(uuid, text, uuid[], uuid[]) to authenticated;

-- Everyone called to a meeting with their reply and, once marked, their
-- attendance. For a general body, a branch secretary gets only their branch.
create or replace function public.meeting_roll(p_meeting uuid)
returns table (member_id uuid, full_name text, branch_id text, response text, reason text,
               note text, status text)
language plpgsql stable security definer set search_path = '' as $$
declare
  v_mt public.meetings;
  v_managed text[] := private.managed_unit_ids();
begin
  select * into v_mt from public.meetings where id = p_meeting;
  if v_mt.id is null then return; end if;
  if not (v_mt.unit_id = any (v_managed)
          or (v_mt.kind = 'general_body' and exists (
                select 1 from public.units b where b.id = any (v_managed) and b.level = 'branch'
                  and v_mt.unit_id = any (b.ancestors)))) then
    raise exception 'Only secretaries see the attendance list.' using errcode = 'P0001';
  end if;
  return query
    select i.member_id, m.full_name, i.branch_id, r.response, r.reason, r.note, a.status
    from private.meeting_invitees(p_meeting) i
    join public.members m on m.id = i.member_id
    left join public.meeting_responses r on r.meeting_id = p_meeting and r.member_id = i.member_id
    left join public.meeting_attendance a on a.meeting_id = p_meeting and a.member_id = i.member_id
    where v_mt.unit_id = any (v_managed) or i.branch_id = any (v_managed)
    order by m.full_name;
end $$;
revoke all on function public.meeting_roll(uuid) from public, anon;
grant execute on function public.meeting_roll(uuid) to authenticated;

-- General body, branch by branch: how many called, how many present, who
-- marked it. Anyone who sees the meeting may see these totals.
create or replace function public.general_body_branches(p_meeting uuid)
returns table (branch_id text, branch_name text, invited integer, present integer,
               marked_at timestamptz, marked_by_name text)
language sql stable security definer set search_path = '' as $$
  with mt as (
    select * from public.meetings
    where id = p_meeting and kind = 'general_body'
      and (unit_id = any ((select private.visible_unit_ids())::text[])
           or unit_id = any ((select private.my_report_unit_ids())::text[]))
  ), inv as (
    select i.branch_id, count(*)::int n from mt, private.meeting_invitees(mt.id) i group by 1
  ), att as (
    select a.branch_id, count(*) filter (where a.status = 'present')::int present,
           max(a.marked_at) marked_at, (array_agg(a.marked_by order by a.marked_at desc))[1] by_id
    from public.meeting_attendance a, mt where a.meeting_id = mt.id group by 1
  )
  select b.id, b.name, coalesce(inv.n, 0), coalesce(att.present, 0), att.marked_at, mb.full_name
  from mt join public.units b on b.level = 'branch' and mt.unit_id = any (b.ancestors)
  left join inv on inv.branch_id = b.id
  left join att on att.branch_id = b.id
  left join public.members mb on mb.id = att.by_id
  order by b.name
$$;
revoke all on function public.general_body_branches(uuid) from public, anon;
grant execute on function public.general_body_branches(uuid) to authenticated;

-- ------------------------------------------------------------------- tasks

alter table public.action_items
  add column if not exists kind text not null default 'other'
    check (kind in ('voter_update', 'house_visit', 'posters', 'fund', 'other')),
  add column if not exists details text not null default '',
  add column if not exists progress_note text not null default '',
  add column if not exists group_id uuid,
  add column if not exists reminded_at timestamptz;

create index if not exists action_items_assignee_idx on public.action_items (assignee_id);

-- ------------------------------------------------------- responsibilities

create table if not exists public.responsibilities (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references public.members (id) on delete cascade,
  unit_id text not null references public.units (id) on delete cascade,
  title text not null check (length(trim(title)) > 0),
  since date not null default current_date,
  ended_on date,
  created_by uuid references public.members (id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists responsibilities_member_idx on public.responsibilities (member_id);

alter table public.responsibilities enable row level security;
drop policy if exists "Members see responsibilities in their area" on public.responsibilities;
create policy "Members see responsibilities in their area" on public.responsibilities
  for select to authenticated using (
    member_id = (select private.my_member_id())
    or unit_id = any ((select private.visible_unit_ids())::text[])
  );
drop policy if exists "Secretaries give responsibilities" on public.responsibilities;
create policy "Secretaries give responsibilities" on public.responsibilities
  for insert to authenticated with check (unit_id = any ((select private.managed_unit_ids())::text[]));
drop policy if exists "Secretaries change responsibilities" on public.responsibilities;
create policy "Secretaries change responsibilities" on public.responsibilities
  for update to authenticated
  using (unit_id = any ((select private.managed_unit_ids())::text[]))
  with check (unit_id = any ((select private.managed_unit_ids())::text[]));
drop policy if exists "Secretaries remove responsibilities" on public.responsibilities;
create policy "Secretaries remove responsibilities" on public.responsibilities
  for delete to authenticated using (unit_id = any ((select private.managed_unit_ids())::text[]));
revoke all on public.responsibilities from anon;
grant select, insert, update, delete on public.responsibilities to authenticated;

-- -------------------------------------------------------------- complaints

create table if not exists public.complaints (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references public.members (id) on delete cascade,
  district_id text not null references public.units (id),
  branch_id text references public.units (id) on delete set null,
  subject text not null check (subject in ('organisation', 'work', 'other')),
  body text not null check (length(trim(body)) > 0),
  status text not null default 'new' check (status in ('new', 'in_review', 'closed')),
  reply text not null default '',
  replied_by uuid references public.members (id) on delete set null,
  replied_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists complaints_district_idx on public.complaints (district_id, created_at desc);
create index if not exists complaints_member_idx on public.complaints (member_id);

alter table public.complaints enable row level security;
-- Only the sender and their district secretary. Nobody in between.
drop policy if exists "Sender and district secretary read complaints" on public.complaints;
create policy "Sender and district secretary read complaints" on public.complaints
  for select to authenticated using (
    member_id = (select private.my_member_id())
    or district_id = any ((select private.my_secretary_unit_ids())::text[])
  );
revoke all on public.complaints from anon;
revoke insert, update, delete on public.complaints from authenticated;
grant select on public.complaints to authenticated;

create or replace function private.my_district_id()
returns text language sql stable security definer set search_path = '' as $$
  select u.id
  from public.members m
  join public.units b on b.id = m.home_branch_id
  join public.units u on u.id = any (b.ancestors) and u.level = 'district'
  where m.user_id = (select auth.uid())
  union all
  select u.id
  from public.members m
  join public.seats s on s.member_id = m.id
  join public.units x on x.id = s.unit_id
  join public.units u on u.id = any (x.ancestors) and u.level = 'district'
  where m.user_id = (select auth.uid())
  limit 1
$$;

create or replace function public.send_complaint(p_subject text, p_body text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := private.my_member_id();
  v_district text := private.my_district_id();
  v_id uuid;
  v_secs uuid[];
begin
  if v_me is null then
    raise exception 'Sign in as a party member to send a complaint.' using errcode = 'P0001';
  end if;
  if v_district is null then
    raise exception 'Your branch is not under a district committee.' using errcode = 'P0001';
  end if;
  if coalesce(trim(p_body), '') = '' then
    raise exception 'Write the complaint.' using errcode = 'P0001';
  end if;
  if (select count(*) from public.complaints
      where member_id = v_me and created_at > now() - interval '1 day') >= 5 then
    raise exception 'You have sent 5 complaints today. Please try tomorrow.' using errcode = 'P0001';
  end if;
  insert into public.complaints (member_id, district_id, branch_id, subject, body)
  values (v_me, v_district, (select home_branch_id from public.members where id = v_me),
          case when p_subject in ('organisation', 'work', 'other') then p_subject else 'other' end,
          left(trim(p_body), 4000))
  returning id into v_id;

  select array_agg(s.member_id) into v_secs
  from public.seats s where s.unit_id = v_district and s.role = 'secretary';
  if v_secs is not null then
    perform private.notify_push(jsonb_build_object(
      'type', 'direct', 'member_ids', to_jsonb(v_secs),
      'title', 'New complaint',
      'body', left(trim(p_body), 140),
      'data', jsonb_build_object('type', 'complaint', 'complaint_id', v_id)));
  end if;
  return v_id;
end $$;
revoke all on function public.send_complaint(text, text) from public, anon;
grant execute on function public.send_complaint(text, text) to authenticated;

create or replace function public.answer_complaint(p_id uuid, p_status text, p_reply text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_c public.complaints;
begin
  select * into v_c from public.complaints where id = p_id;
  if v_c.id is null or not (v_c.district_id = any (private.my_secretary_unit_ids())) then
    raise exception 'Only the district secretary answers this complaint.' using errcode = 'P0001';
  end if;
  if p_status not in ('new', 'in_review', 'closed') then
    raise exception 'Unknown status.' using errcode = 'P0001';
  end if;
  update public.complaints
     set status = p_status,
         reply = coalesce(trim(p_reply), ''),
         replied_by = case when coalesce(trim(p_reply), '') <> v_c.reply then private.my_member_id() else v_c.replied_by end,
         replied_at = case when coalesce(trim(p_reply), '') <> v_c.reply then now() else v_c.replied_at end,
         updated_at = now()
   where id = p_id;
  if coalesce(trim(p_reply), '') <> v_c.reply and coalesce(trim(p_reply), '') <> '' then
    perform private.notify_push(jsonb_build_object(
      'type', 'direct', 'member_ids', jsonb_build_array(v_c.member_id),
      'title', 'Reply to your complaint',
      'body', left(trim(p_reply), 140),
      'data', jsonb_build_object('type', 'complaint', 'complaint_id', v_c.id)));
  end if;
end $$;
revoke all on function public.answer_complaint(uuid, text, text) from public, anon;
grant execute on function public.answer_complaint(uuid, text, text) to authenticated;

-- ------------------------------------------------- reports up the tree

-- Every meeting in the tree under p_unit between two dates, with attendance
-- and decisions, and the committees directly below that gave no report.
create or replace function public.meeting_reports(p_unit text, p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_from timestamptz := (p_from::timestamp at time zone 'Asia/Kolkata');
  v_to timestamptz := ((p_to + 1)::timestamp at time zone 'Asia/Kolkata');
  v_out jsonb;
begin
  if not (p_unit = any (private.managed_unit_ids()) or private.is_state_office()) then
    raise exception 'Only secretaries see the reports of their area.' using errcode = 'P0001';
  end if;
  with tree as (
    select u.id, u.name, u.level, u.parent_id from public.units u where p_unit = any (u.ancestors)
  ), mts as (
    select mt.*, t.name unit_name, t.level::text unit_level,
           (select count(*) from unnest(mt.agenda_decisions) d where trim(d) <> '')::int decisions
    from public.meetings mt join tree t on t.id = mt.unit_id
    where mt.starts_at >= v_from and mt.starts_at < v_to and mt.starts_at < now()
  )
  select jsonb_build_object(
    'meetings', coalesce((select jsonb_agg(jsonb_build_object(
        'id', id, 'unit_id', unit_id, 'unit_name', unit_name, 'unit_level', unit_level,
        'title', title, 'kind', kind, 'starts_at', starts_at, 'status', status,
        'invited', invited_count, 'present', present_count,
        'attendance_marked', attendance_marked_at is not null,
        'decisions', decisions) order by starts_at desc) from mts), '[]'::jsonb),
    'held', (select count(*) from mts where status = 'held'),
    'no_report', (select count(*) from mts where status = 'scheduled'),
    'attendance_pct', (select case when sum(invited_count) > 0
                              then round(100.0 * sum(present_count) / sum(invited_count))::int end
                       from mts where attendance_marked_at is not null),
    'silent', coalesce((select jsonb_agg(jsonb_build_object('unit_id', c.id, 'name', c.name, 'level', c.level)
                                         order by c.name)
                        from tree c
                        where c.parent_id = p_unit
                          and not exists (select 1 from mts where mts.unit_id = c.id and mts.status = 'held')),
                       '[]'::jsonb)
  ) into v_out;
  return v_out;
end $$;
revoke all on function public.meeting_reports(text, date, date) from public, anon;
grant execute on function public.meeting_reports(text, date, date) to authenticated;

-- ------------------------------------------------------------- analysis

-- One row per committee directly below p_unit (or p_unit itself for a
-- branch): meetings, attendance, missing reports, late tasks, complaints.
-- Everything counts the whole tree under that committee.
create or replace function public.org_analysis(p_unit text, p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_from timestamptz := (p_from::timestamp at time zone 'Asia/Kolkata');
  v_to timestamptz := ((p_to + 1)::timestamp at time zone 'Asia/Kolkata');
  v_out jsonb;
begin
  if not (p_unit = any (private.managed_unit_ids()) or private.is_state_office()) then
    raise exception 'Only secretaries see the analysis of their area.' using errcode = 'P0001';
  end if;
  with kids as (
    select u.id, u.name, u.level from public.units u where u.parent_id = p_unit
  ), sub as (
    select k.id kid, u.id unit_id from kids k join public.units u on k.id = any (u.ancestors)
  ), mts as (
    select s.kid, mt.* from sub s join public.meetings mt on mt.unit_id = s.unit_id
    where mt.starts_at >= v_from and mt.starts_at < v_to and mt.starts_at < now()
  ), per_kid as (
    select k.id, k.name, k.level,
      (select count(*) from mts where mts.kid = k.id and mts.status = 'held')::int meetings,
      (select case when sum(invited_count) > 0 then round(100.0 * sum(present_count) / sum(invited_count))::int end
         from mts where mts.kid = k.id and attendance_marked_at is not null) attendance_pct,
      (select count(*) from mts where mts.kid = k.id and mts.status = 'scheduled')::int no_report,
      (select count(*) from public.action_items a join sub s on s.unit_id = a.unit_id
        where s.kid = k.id and a.status <> 'done' and a.due < current_date)::int late_tasks,
      (select count(*) from public.complaints c
        where c.status <> 'closed' and (c.district_id = k.id or c.branch_id in (select unit_id from sub where kid = k.id))
          and c.created_at >= v_from and c.created_at < v_to)::int complaints,
      (select count(*) from public.members m join sub s on s.unit_id = m.home_branch_id
        where s.kid = k.id and m.status = 'active')::int members
    from kids k
  )
  select jsonb_build_object(
    'rows', coalesce((select jsonb_agg(to_jsonb(r) order by r.name) from per_kid r), '[]'::jsonb),
    'meetings', coalesce((select sum(meetings) from per_kid), 0),
    'no_report', coalesce((select sum(no_report) from per_kid), 0),
    'late_tasks', coalesce((select sum(late_tasks) from per_kid), 0),
    'complaints', coalesce((select sum(complaints) from per_kid), 0),
    'attendance_pct', (select case when sum(invited_count) > 0
                              then round(100.0 * sum(present_count) / sum(invited_count))::int end
                       from mts where attendance_marked_at is not null)
  ) into v_out;
  return v_out;
end $$;
revoke all on function public.org_analysis(text, date, date) from public, anon;
grant execute on function public.org_analysis(text, date, date) to authenticated;

-- What needs attention anywhere under p_unit, worst first. Each item says
-- which committee and why; the app opens that committee from it.
create or replace function public.org_attention(p_unit text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_out jsonb;
begin
  if not (p_unit = any (private.managed_unit_ids()) or private.is_state_office()) then
    raise exception 'Only secretaries see their area.' using errcode = 'P0001';
  end if;
  with tree as (
    select u.id, u.name, u.level, u.parent_id from public.units u
    where p_unit = any (u.ancestors) and u.id <> p_unit
  ), parent_names as (
    select t.id, coalesce(p.name, '') parent_name from tree t left join public.units p on p.id = t.parent_id
  ), last_meeting as (
    select t.id, max(mt.starts_at) filter (where mt.status = 'held') last_held
    from tree t left join public.meetings mt on mt.unit_id = t.id and mt.kind = 'committee'
    group by t.id
  ), items as (
    -- No committee meeting held for two months (areas, locals, branches).
    select t.id unit_id, t.name, t.level::text, 'no_meeting' reason, 3 weight,
           coalesce(extract(day from now() - lm.last_held)::int, -1) value
    from tree t join last_meeting lm on lm.id = t.id
    where t.level in ('area', 'local', 'branch')
      and (lm.last_held is null or lm.last_held < now() - interval '60 days')
      and exists (select 1 from public.seats s where s.unit_id = t.id)
    union all
    -- Last general body with less than half present.
    select t.id, t.name, t.level::text, 'low_general_body', 2,
           round(100.0 * g.present_count / nullif(g.invited_count, 0))::int
    from tree t
    join lateral (select * from public.meetings mt
                  where mt.unit_id = t.id and mt.kind = 'general_body' and mt.attendance_marked_at is not null
                    and mt.starts_at < now() - interval '1 day'
                  order by mt.starts_at desc limit 1) g on true
    where g.invited_count > 0 and g.present_count * 2 < g.invited_count
    union all
    -- Five or more tasks past their date.
    select t.id, t.name, t.level::text, 'late_tasks', 2, count(*)::int
    from tree t join public.action_items a on a.unit_id = t.id
    where a.status <> 'done' and a.due < current_date
    group by t.id, t.name, t.level
    having count(*) >= 5
    union all
    -- Meetings over two days ago with no minutes.
    select t.id, t.name, t.level::text, 'no_report', 2, count(*)::int
    from tree t join public.meetings mt on mt.unit_id = t.id
    where mt.status = 'scheduled' and mt.starts_at < now() - interval '2 days'
      and mt.starts_at > now() - interval '90 days'
    group by t.id, t.name, t.level
    union all
    -- A branch that has not marked its general body attendance.
    select b.id, b.name, 'branch', 'attendance_missing', 1, 1
    from tree b
    join public.meetings g on g.kind = 'general_body' and g.unit_id = b.parent_id
      and g.starts_at < now() - interval '1 day' and g.starts_at > now() - interval '30 days'
    where b.level = 'branch'
      and not exists (select 1 from public.meeting_attendance a where a.meeting_id = g.id and a.branch_id = b.id)
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'unit_id', i.unit_id, 'name', i.name, 'level', i.level, 'parent_name', pn.parent_name,
           'reason', i.reason, 'value', i.value) order by i.weight desc, i.value desc, i.name), '[]'::jsonb)
  into v_out
  from (select * from items order by weight desc, value desc limit 60) i
  join parent_names pn on pn.id = i.unit_id;
  return v_out;
end $$;
revoke all on function public.org_attention(text) from public, anon;
grant execute on function public.org_attention(text) to authenticated;

-- ------------------------------------------------------- party journey

-- A member's party record, from what happens in the app: membership,
-- positions, responsibilities, tasks finished and attendance by year.
-- Seen by the member and the secretaries above them.
create or replace function public.member_journey(p_member uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_m public.members;
  v_out jsonb;
begin
  select * into v_m from public.members where id = p_member;
  if v_m.id is null then return null; end if;
  if not (v_m.user_id = auth.uid() or private.can_manage_member(p_member) or private.is_state_office()) then
    raise exception 'Only the member and their secretaries see this.' using errcode = 'P0001';
  end if;
  with ev as (
    select v_m.member_since::int yr, make_date(v_m.member_since::int, 1, 1) at_date, 'membership' kind,
           coalesce(b.name, '') title, '' detail
    from (select 1) x left join public.units b on b.id = v_m.home_branch_id
    where v_m.member_since > 1900
    union all
    select extract(year from s.created_at)::int, s.created_at::date, 'position',
           u.name, s.role::text
    from public.seats s join public.units u on u.id = s.unit_id
    where s.member_id = p_member and not (u.level = 'branch' and s.role = 'member')
    union all
    select extract(year from r.since)::int, r.since, 'responsibility', r.title,
           case when r.ended_on is null then '' else 'until ' || to_char(r.ended_on, 'YYYY-MM-DD') end
    from public.responsibilities r where r.member_id = p_member
    union all
    select extract(year from a.updated_at)::int, a.updated_at::date, 'task_done', a.title, a.kind
    from public.action_items a where a.assignee_id = p_member and a.status = 'done'
    union all
    select y.yr, make_date(y.yr, 12, 31), 'attendance', '',
           y.present || '/' || y.total
    from (select extract(year from mt.starts_at)::int yr,
                 count(*) filter (where a.status = 'present')::int present, count(*)::int total
          from public.meeting_attendance a join public.meetings mt on mt.id = a.meeting_id
          where a.member_id = p_member group by 1) y
  )
  select jsonb_build_object(
    'tasks_given', (select count(*) from public.action_items where assignee_id = p_member),
    'tasks_done', (select count(*) from public.action_items where assignee_id = p_member and status = 'done'),
    'meetings_called', (select count(*) from public.meeting_attendance where member_id = p_member),
    'meetings_present', (select count(*) from public.meeting_attendance where member_id = p_member and status = 'present'),
    'events', coalesce((select jsonb_agg(jsonb_build_object('year', yr, 'date', at_date, 'kind', kind,
                                                           'title', title, 'detail', detail)
                                         order by at_date desc, kind) from ev), '[]'::jsonb)
  ) into v_out;
  return v_out;
end $$;
revoke all on function public.member_journey(uuid) from public, anon;
grant execute on function public.member_journey(uuid) to authenticated;

-- -------------------------------------------------------------- reminders

-- 'eve' (6 pm): meetings tomorrow, and tasks due tomorrow.
-- 'day' (7 am): meetings today.
create or replace function private.send_reminders(p_which text)
returns integer language plpgsql security definer set search_path = '' as $$
declare
  v_today date := (now() at time zone 'Asia/Kolkata')::date;
  v_day date := case when p_which = 'eve' then v_today + 1 else v_today end;
  r record;
  v_ids uuid[];
  v_n int := 0;
begin
  for r in
    select mt.*, u.name unit_name from public.meetings mt join public.units u on u.id = mt.unit_id
    where mt.status = 'scheduled'
      and (mt.starts_at at time zone 'Asia/Kolkata')::date = v_day
      and case when p_which = 'eve' then mt.reminded_eve_at is null else mt.reminded_day_at is null end
  loop
    select array_agg(i.member_id) into v_ids
    from private.meeting_invitees(r.id) i
    where not exists (select 1 from public.meeting_responses x
                      where x.meeting_id = r.id and x.member_id = i.member_id and x.response = 'cant');
    if v_ids is not null then
      perform private.notify_push(jsonb_build_object(
        'type', 'direct', 'member_ids', to_jsonb(v_ids),
        'title', case when p_which = 'eve' then 'Tomorrow: ' else 'Today: ' end || r.title,
        'body', to_char(r.starts_at at time zone 'Asia/Kolkata', 'HH12:MI AM')
                || case when coalesce(r.venue, '') <> '' then ' · ' || r.venue else '' end
                || case when coalesce(array_length(r.agenda, 1), 0) > 0
                        then ' · ' || array_length(r.agenda, 1) || ' agenda' else '' end,
        'data', jsonb_build_object('type', 'meeting', 'meeting_id', r.id)));
      v_n := v_n + 1;
    end if;
    if p_which = 'eve' then
      update public.meetings set reminded_eve_at = now() where id = r.id;
    else
      update public.meetings set reminded_day_at = now() where id = r.id;
    end if;
  end loop;

  if p_which = 'eve' then
    for r in
      select a.* from public.action_items a
      where a.status <> 'done' and a.due = v_today + 1 and a.reminded_at is null and a.assignee_id is not null
    loop
      perform private.notify_push(jsonb_build_object(
        'type', 'direct', 'member_ids', jsonb_build_array(r.assignee_id),
        'title', 'Due tomorrow',
        'body', r.title,
        'data', jsonb_build_object('type', 'task', 'task_id', r.id)));
      update public.action_items set reminded_at = now() where id = r.id;
      v_n := v_n + 1;
    end loop;
  end if;
  return v_n;
end $$;
revoke all on function private.send_reminders(text) from public, anon, authenticated;

create extension if not exists pg_cron;

do $$
begin
  perform cron.unschedule(jobid) from cron.job where jobname in ('meeting-reminders-eve', 'meeting-reminders-day');
  -- 12:30 UTC = 6:00 pm IST, 01:30 UTC = 7:00 am IST.
  perform cron.schedule('meeting-reminders-eve', '30 12 * * *', $c$select private.send_reminders('eve')$c$);
  perform cron.schedule('meeting-reminders-day', '30 1 * * *', $c$select private.send_reminders('day')$c$);
end $$;
