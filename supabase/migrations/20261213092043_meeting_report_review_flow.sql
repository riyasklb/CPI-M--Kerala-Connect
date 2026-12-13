-- Meeting reports go up to the committee directly above, which accepts
-- them or sends them back with a note. A sent or accepted report is locked.

alter table public.meetings
  add column if not exists report_status text
    check (report_status in ('sent', 'accepted', 'returned')),
  add column if not exists report_sent_at timestamptz,
  add column if not exists report_sent_by uuid references public.members (id) on delete set null,
  add column if not exists report_note text not null default '',
  add column if not exists report_reviewed_at timestamptz,
  add column if not exists report_reviewed_by uuid references public.members (id) on delete set null,
  add column if not exists report_review_note text not null default '';

create index if not exists meetings_report_status_idx on public.meetings (report_status)
  where report_status is not null;

-- Every step, kept: sent, withdrawn, accepted, returned.
create table if not exists public.meeting_report_log (
  id uuid primary key default gen_random_uuid(),
  meeting_id uuid not null references public.meetings (id) on delete cascade,
  action text not null check (action in ('sent', 'withdrawn', 'accepted', 'returned')),
  note text not null default '',
  by_member uuid references public.members (id) on delete set null,
  by_unit text references public.units (id) on delete set null,
  at timestamptz not null default now()
);
create index if not exists meeting_report_log_meeting_idx on public.meeting_report_log (meeting_id, at);

alter table public.meeting_report_log enable row level security;
revoke all on public.meeting_report_log from anon, authenticated;
grant select on public.meeting_report_log to authenticated;
create policy "Read the report history of meetings you can see"
  on public.meeting_report_log for select to authenticated
  using (exists (select 1 from public.meetings m where m.id = meeting_id));

-- Only these columns can be written from the app; attendance counts and the
-- report fields change only through the functions below.
revoke insert, update on public.meetings from authenticated;
grant insert (id, unit_id, title, starts_at, venue, agenda, kind, created_by) on public.meetings to authenticated;
grant update (title, starts_at, venue, agenda, agenda_notes, agenda_decisions, summary, status,
              minutes_recorded_at, kind) on public.meetings to authenticated;

-- A report that has gone up can't be quietly changed underneath.
create or replace function private.lock_sent_report()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if old.report_status in ('sent', 'accepted')
     and coalesce(current_setting('app.report_change', true), '') <> 'on'
     and (new.summary is distinct from old.summary
          or new.agenda is distinct from old.agenda
          or new.agenda_notes is distinct from old.agenda_notes
          or new.agenda_decisions is distinct from old.agenda_decisions
          or new.status is distinct from old.status
          or new.present_count is distinct from old.present_count
          or new.invited_count is distinct from old.invited_count
          or new.attendance_marked_at is distinct from old.attendance_marked_at
          or new.starts_at is distinct from old.starts_at
          or new.title is distinct from old.title) then
    if old.report_status = 'accepted' then
      raise exception 'This report was accepted by the committee above, so it can no longer be changed.'
        using errcode = 'P0001';
    end if;
    raise exception 'This report has been sent to the committee above. Take it back first to make changes.'
      using errcode = 'P0001';
  end if;
  return new;
end $$;

drop trigger if exists meetings_lock_report on public.meetings;
create trigger meetings_lock_report before update on public.meetings
  for each row execute function private.lock_sent_report();

-- Secretaries of a committee, as member ids.
create or replace function private.unit_secretaries(p_unit text)
returns uuid[]
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(array_agg(distinct s.member_id), '{}')
  from public.seats s where s.unit_id = p_unit and s.role = 'secretary'
$$;

-- Can I review reports of this committee? Only the secretary of the committee directly above.
create or replace function private.can_review_unit(p_unit text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.units u
    where u.id = p_unit and u.parent_id is not null
      and u.parent_id = any (private.my_secretary_unit_ids()))
$$;

create or replace function public.submit_meeting_report(p_meeting uuid, p_note text default '')
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_mt public.meetings;
  v_unit public.units;
  v_parent public.units;
  v_me uuid := private.my_member_id();
  v_to uuid[];
begin
  select * into v_mt from public.meetings where id = p_meeting for update;
  if v_mt.id is null then
    raise exception 'This meeting is no longer there.' using errcode = 'P0001';
  end if;
  if not (v_mt.unit_id = any (private.my_secretary_unit_ids())) then
    raise exception 'Only the committee''s secretary sends its report.' using errcode = 'P0001';
  end if;
  select * into v_unit from public.units where id = v_mt.unit_id;
  select * into v_parent from public.units where id = v_unit.parent_id;
  if v_parent.id is null then
    raise exception 'This committee has no committee above it.' using errcode = 'P0001';
  end if;
  if v_mt.status <> 'held' then
    raise exception 'Record the minutes before sending the report.' using errcode = 'P0001';
  end if;
  if v_mt.attendance_marked_at is null then
    raise exception 'Mark attendance before sending the report.' using errcode = 'P0001';
  end if;
  if v_mt.report_status in ('sent', 'accepted') then
    raise exception 'This report has already been sent.' using errcode = 'P0001';
  end if;

  perform set_config('app.report_change', 'on', true);
  update public.meetings
     set report_status = 'sent', report_sent_at = now(), report_sent_by = v_me,
         report_note = coalesce(trim(p_note), ''),
         report_reviewed_at = null, report_reviewed_by = null, report_review_note = ''
   where id = p_meeting;
  insert into public.meeting_report_log (meeting_id, action, note, by_member, by_unit)
  values (p_meeting, 'sent', coalesce(trim(p_note), ''), v_me, v_mt.unit_id);

  v_to := array(select x from unnest(private.unit_secretaries(v_parent.id)) x
                where v_me is null or x <> v_me);
  if cardinality(v_to) > 0 then
    perform private.notify_push(jsonb_build_object(
      'type', 'direct', 'member_ids', to_jsonb(v_to),
      'title', 'Report to review',
      'body', v_unit.name || ': ' || v_mt.title || ' · ' || private.meeting_when(v_mt.starts_at),
      'data', jsonb_build_object('type', 'meeting', 'meeting_id', p_meeting)));
  end if;
  return jsonb_build_object('status', 'sent', 'to', v_parent.name);
end $$;

create or replace function public.withdraw_meeting_report(p_meeting uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_mt public.meetings;
begin
  select * into v_mt from public.meetings where id = p_meeting for update;
  if v_mt.id is null or not (v_mt.unit_id = any (private.my_secretary_unit_ids())) then
    raise exception 'Only the committee''s secretary can take its report back.' using errcode = 'P0001';
  end if;
  if v_mt.report_status is distinct from 'sent' then
    raise exception 'This report has already been reviewed, so it can''t be taken back.' using errcode = 'P0001';
  end if;
  perform set_config('app.report_change', 'on', true);
  update public.meetings set report_status = null where id = p_meeting;
  insert into public.meeting_report_log (meeting_id, action, by_member, by_unit)
  values (p_meeting, 'withdrawn', private.my_member_id(), v_mt.unit_id);
  return jsonb_build_object('status', null);
end $$;

create or replace function public.review_meeting_report(p_meeting uuid, p_accept boolean, p_note text default '')
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_mt public.meetings;
  v_unit public.units;
  v_me uuid := private.my_member_id();
  v_note text := coalesce(trim(p_note), '');
  v_to uuid[];
  v_reviewer text;
begin
  select * into v_mt from public.meetings where id = p_meeting for update;
  if v_mt.id is null then
    raise exception 'This meeting is no longer there.' using errcode = 'P0001';
  end if;
  if not private.can_review_unit(v_mt.unit_id) then
    raise exception 'Only the secretary of the committee above reviews this report.' using errcode = 'P0001';
  end if;
  if v_mt.report_status is distinct from 'sent' then
    raise exception 'This report is not waiting for review.' using errcode = 'P0001';
  end if;
  if not p_accept and v_note = '' then
    raise exception 'Say what needs to be corrected.' using errcode = 'P0001';
  end if;
  select * into v_unit from public.units where id = v_mt.unit_id;

  perform set_config('app.report_change', 'on', true);
  update public.meetings
     set report_status = case when p_accept then 'accepted' else 'returned' end,
         report_reviewed_at = now(), report_reviewed_by = v_me, report_review_note = v_note
   where id = p_meeting;
  insert into public.meeting_report_log (meeting_id, action, note, by_member, by_unit)
  values (p_meeting, case when p_accept then 'accepted' else 'returned' end, v_note, v_me, v_unit.parent_id);

  select name into v_reviewer from public.units where id = v_unit.parent_id;
  v_to := array(select x from unnest(private.unit_secretaries(v_mt.unit_id)) x
                where v_me is null or x <> v_me);
  if cardinality(v_to) > 0 then
    perform private.notify_push(jsonb_build_object(
      'type', 'direct', 'member_ids', to_jsonb(v_to),
      'title', case when p_accept then 'Report accepted' else 'Report sent back' end,
      'body', v_mt.title || ' · ' || private.meeting_when(v_mt.starts_at) || ' · ' || v_reviewer
              || case when v_note <> '' then ': ' || v_note else '' end,
      'data', jsonb_build_object('type', 'meeting', 'meeting_id', p_meeting)));
  end if;
  return jsonb_build_object('status', case when p_accept then 'accepted' else 'returned' end);
end $$;

-- Who sent it and who reviewed it, step by step.
create or replace function public.meeting_report_history(p_meeting uuid)
returns table (action text, note text, at timestamptz, by_name text, by_unit_name text)
language sql
stable
security definer
set search_path = ''
as $$
  select l.action, l.note, l.at, m.full_name, u.name
  from public.meeting_report_log l
  left join public.members m on m.id = l.by_member
  left join public.units u on u.id = l.by_unit
  where l.meeting_id = p_meeting
    and exists (select 1 from public.meetings mt
                where mt.id = p_meeting
                  and (mt.unit_id = any (private.visible_unit_ids()) or private.is_state_office()))
  order by l.at
$$;

-- How many reports are waiting for me.
create or replace function public.reports_to_review_count()
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::int
  from public.meetings mt join public.units u on u.id = mt.unit_id
  where mt.report_status = 'sent'
    and (u.parent_id = any (private.my_secretary_unit_ids()))
$$;

-- The reports overview: meetings in the period, plus everything waiting
-- for my review whatever its date.
create or replace function public.meeting_reports(p_unit text, p_from date, p_to date)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_from timestamptz := (p_from::timestamp at time zone 'Asia/Kolkata');
  v_to timestamptz := ((p_to + 1)::timestamp at time zone 'Asia/Kolkata');
  v_mine text[] := private.my_secretary_unit_ids();
  v_state boolean := private.is_state_office();
  v_out jsonb;
begin
  if not (p_unit = any (private.managed_unit_ids()) or v_state) then
    raise exception 'Only secretaries see the reports of their area.' using errcode = 'P0001';
  end if;
  with tree as (
    select u.id, u.name, u.level, u.parent_id from public.units u where p_unit = any (u.ancestors)
  ), base as (
    select mt.*, t.name unit_name, t.level::text unit_level, t.parent_id,
           (select count(*) from unnest(mt.agenda_decisions) d where trim(d) <> '')::int decisions,
           coalesce(t.parent_id = any (v_mine), false) can_review
    from public.meetings mt join tree t on t.id = mt.unit_id
  ), mts as (
    select * from base
    where (starts_at >= v_from and starts_at < v_to and starts_at < now())
       or (report_status = 'sent' and can_review)
  ), all_rows as (
    select m.*, p.name parent_name, sb.full_name sent_by_name, rb.full_name reviewed_by_name
    from mts m
    left join public.units p on p.id = m.parent_id
    left join public.members sb on sb.id = m.report_sent_by
    left join public.members rb on rb.id = m.report_reviewed_by
  ), period as (
    select * from mts where starts_at >= v_from and starts_at < v_to and starts_at < now()
  )
  select jsonb_build_object(
    'meetings', coalesce((select jsonb_agg(jsonb_build_object(
        'id', id, 'unit_id', unit_id, 'unit_name', unit_name, 'unit_level', unit_level,
        'title', title, 'kind', kind, 'starts_at', starts_at, 'status', status, 'venue', venue,
        'invited', invited_count, 'present', present_count,
        'attendance_marked', attendance_marked_at is not null,
        'decisions', decisions,
        'agenda', to_jsonb(agenda), 'agenda_notes', to_jsonb(agenda_notes),
        'agenda_decisions', to_jsonb(agenda_decisions), 'summary', summary,
        'report_status', report_status, 'report_sent_at', report_sent_at,
        'report_note', report_note, 'sent_by', sent_by_name,
        'reviewed_at', report_reviewed_at, 'reviewed_by', reviewed_by_name,
        'review_note', report_review_note,
        'parent_name', parent_name, 'can_review', can_review)
        order by (report_status = 'sent' and can_review) desc, starts_at desc) from all_rows), '[]'::jsonb),
    'held', (select count(*) from period where status = 'held'),
    'no_report', (select count(*) from period where status = 'scheduled'),
    'to_review', (select count(*) from mts where report_status = 'sent' and can_review),
    'waiting', (select count(*) from period where report_status = 'sent'),
    'accepted', (select count(*) from period where report_status = 'accepted'),
    'returned', (select count(*) from period where report_status = 'returned'),
    'not_sent', (select count(*) from period where status = 'held' and report_status is null and parent_id is not null),
    'attendance_pct', (select case when sum(invited_count) > 0
                              then round(100.0 * sum(present_count) / sum(invited_count))::int end
                       from period where attendance_marked_at is not null),
    'silent', coalesce((select jsonb_agg(jsonb_build_object('unit_id', c.id, 'name', c.name, 'level', c.level)
                                         order by c.name)
                        from tree c
                        where c.parent_id = p_unit
                          and not exists (select 1 from period where period.unit_id = c.id and period.status = 'held')),
                       '[]'::jsonb)
  ) into v_out;
  return v_out;
end $$;

revoke all on function public.submit_meeting_report(uuid, text) from public, anon;
revoke all on function public.withdraw_meeting_report(uuid) from public, anon;
revoke all on function public.review_meeting_report(uuid, boolean, text) from public, anon;
revoke all on function public.meeting_report_history(uuid) from public, anon;
revoke all on function public.reports_to_review_count() from public, anon;
revoke all on function public.meeting_reports(text, date, date) from public, anon;
grant execute on function public.submit_meeting_report(uuid, text) to authenticated;
grant execute on function public.withdraw_meeting_report(uuid) to authenticated;
grant execute on function public.review_meeting_report(uuid, boolean, text) to authenticated;
grant execute on function public.meeting_report_history(uuid) to authenticated;
grant execute on function public.reports_to_review_count() to authenticated;
grant execute on function public.meeting_reports(text, date, date) to authenticated;
revoke all on function private.unit_secretaries(text) from public, anon;
revoke all on function private.can_review_unit(text) from public, anon;
