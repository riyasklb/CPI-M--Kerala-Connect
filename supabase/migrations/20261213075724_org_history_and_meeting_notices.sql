-- 1. A lasting record of each member's positions, transfers and status
--    changes (kept when seats change), plus history from before the app
--    entered by secretaries.
create table public.member_history (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references public.members(id) on delete cascade,
  kind text not null check (kind in ('position', 'transfer', 'status', 'responsibility', 'event')),
  unit_id text references public.units(id) on delete set null,
  title text not null default '',
  detail text not null default '',
  from_date date,
  to_date date,
  source text not null default 'app' check (source in ('app', 'entered')),
  added_by uuid references public.members(id) on delete set null,
  created_at timestamptz not null default now()
);
create index member_history_member_idx on public.member_history (member_id);
alter table public.member_history enable row level security;
-- No policies: read through member_journey, written by triggers and RPCs.

create or replace function private.log_seat_change()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_level public.org_level;
begin
  if tg_op in ('UPDATE', 'DELETE') then
    update public.member_history
       set to_date = current_date
     where member_id = old.member_id and unit_id = old.unit_id
       and kind = 'position' and source = 'app' and to_date is null;
  end if;
  if tg_op in ('INSERT', 'UPDATE') then
    select level into v_level from public.units where id = new.unit_id;
    if not (v_level = 'branch' and new.role = 'member') then
      insert into public.member_history (member_id, kind, unit_id, title, detail, from_date, added_by)
      values (new.member_id, 'position', new.unit_id,
              coalesce((select name from public.units where id = new.unit_id), ''),
              new.role::text, current_date, private.my_member_id());
    end if;
  end if;
  return null;
end $$;

create trigger seats_history_ins after insert on public.seats
  for each row execute function private.log_seat_change();
create trigger seats_history_upd after update of role on public.seats
  for each row when (old.role is distinct from new.role) execute function private.log_seat_change();
create trigger seats_history_del after delete on public.seats
  for each row execute function private.log_seat_change();

create or replace function private.log_member_change()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.home_branch_id is distinct from old.home_branch_id and old.home_branch_id is not null then
    insert into public.member_history (member_id, kind, unit_id, title, detail, from_date, added_by)
    values (new.id, 'transfer', new.home_branch_id,
            coalesce((select name from public.units where id = new.home_branch_id), ''),
            coalesce((select name from public.units where id = old.home_branch_id), ''),
            current_date, private.my_member_id());
  end if;
  if new.status is distinct from old.status then
    insert into public.member_history (member_id, kind, title, detail, from_date, added_by)
    values (new.id, 'status', new.status::text, coalesce(new.status_note, ''), current_date, private.my_member_id());
  end if;
  return null;
end $$;

create trigger members_history after update of home_branch_id, status on public.members
  for each row execute function private.log_member_change();

-- Positions already held, from the day the seat was recorded.
insert into public.member_history (member_id, kind, unit_id, title, detail, from_date)
select s.member_id, 'position', s.unit_id, u.name, s.role::text, s.created_at::date
from public.seats s join public.units u on u.id = s.unit_id
where not (u.level = 'branch' and s.role = 'member');

-- 2. History from before the app, entered once by a secretary.
create or replace function public.add_member_history(
  p_member uuid, p_kind text, p_title text, p_detail text, p_from_year int, p_to_year int)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid;
  v_now int := extract(year from now())::int;
begin
  if not (private.can_manage_member(p_member) or private.is_state_office()) then
    raise exception 'Only the member''s secretaries add to the party journey.' using errcode = 'P0001';
  end if;
  if p_kind not in ('position', 'responsibility', 'event') then
    raise exception 'Choose position, responsibility or event.' using errcode = 'P0001';
  end if;
  if coalesce(trim(p_title), '') = '' then
    raise exception 'Write what it was.' using errcode = 'P0001';
  end if;
  if p_from_year is null or p_from_year < 1920 or p_from_year > v_now then
    raise exception 'Give the year it started.' using errcode = 'P0001';
  end if;
  if p_to_year is not null and (p_to_year < p_from_year or p_to_year > v_now) then
    raise exception 'The end year must be after the start year.' using errcode = 'P0001';
  end if;
  insert into public.member_history (member_id, kind, title, detail, from_date, to_date, source, added_by)
  values (p_member, p_kind, left(trim(p_title), 120), left(coalesce(trim(p_detail), ''), 300),
          make_date(p_from_year, 1, 1),
          case when p_to_year is null then null else make_date(p_to_year, 12, 31) end,
          'entered', private.my_member_id())
  returning id into v_id;
  return v_id;
end $$;

create or replace function public.delete_member_history(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_h public.member_history;
begin
  select * into v_h from public.member_history where id = p_id;
  if v_h.id is null then return; end if;
  if v_h.source <> 'entered' then
    raise exception 'Only history added by hand can be removed.' using errcode = 'P0001';
  end if;
  if not (private.can_manage_member(v_h.member_id) or private.is_state_office()) then
    raise exception 'Only the member''s secretaries change the party journey.' using errcode = 'P0001';
  end if;
  delete from public.member_history where id = p_id;
end $$;

revoke all on function public.add_member_history(uuid, text, text, text, int, int) from public, anon;
revoke all on function public.delete_member_history(uuid) from public, anon;
grant execute on function public.add_member_history(uuid, text, text, text, int, int) to authenticated;
grant execute on function public.delete_member_history(uuid) to authenticated;

-- 3. The journey reads positions, transfers, status and entered history
--    from the record.
create or replace function public.member_journey(p_member uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_m public.members;
  v_out jsonb;
  v_edit boolean;
begin
  select * into v_m from public.members where id = p_member;
  if v_m.id is null then return null; end if;
  if not (v_m.user_id = auth.uid() or private.can_manage_member(p_member) or private.is_state_office()) then
    raise exception 'Only the member and their secretaries see this.' using errcode = 'P0001';
  end if;
  v_edit := private.can_manage_member(p_member) or private.is_state_office();
  with ev as (
    select v_m.member_since::int yr, make_date(v_m.member_since::int, 1, 1) at_date, 'membership' kind,
           coalesce(b.name, '') title, '' detail, null::date until, null::uuid hid, false entered
    from (select 1) x left join public.units b on b.id = v_m.home_branch_id
    where v_m.member_since > 1900
    union all
    select extract(year from h.from_date)::int, h.from_date, h.kind, h.title, h.detail, h.to_date,
           h.id, h.source = 'entered'
    from public.member_history h
    where h.member_id = p_member and h.from_date is not null
    union all
    select extract(year from r.since)::int, r.since, 'responsibility', r.title, '', r.ended_on, null, false
    from public.responsibilities r where r.member_id = p_member
    union all
    select extract(year from a.updated_at)::int, a.updated_at::date, 'task_done', a.title, a.kind, null, null, false
    from public.action_items a where a.assignee_id = p_member and a.status = 'done'
    union all
    select y.yr, make_date(y.yr, 12, 31), 'attendance', '', y.present || '/' || y.total, null, null, false
    from (select extract(year from mt.starts_at)::int yr,
                 count(*) filter (where a.status = 'present')::int present, count(*)::int total
          from public.meeting_attendance a join public.meetings mt on mt.id = a.meeting_id
          where a.member_id = p_member group by 1) y
  )
  select jsonb_build_object(
    'can_edit', v_edit,
    'tasks_given', (select count(*) from public.action_items where assignee_id = p_member),
    'tasks_done', (select count(*) from public.action_items where assignee_id = p_member and status = 'done'),
    'meetings_called', (select count(*) from public.meeting_attendance where member_id = p_member),
    'meetings_present', (select count(*) from public.meeting_attendance where member_id = p_member and status = 'present'),
    'events', coalesce((select jsonb_agg(jsonb_build_object(
                          'year', yr, 'date', at_date, 'kind', kind, 'title', title, 'detail', detail,
                          'until', until, 'id', hid, 'entered', entered)
                        order by at_date desc, kind) from ev), '[]'::jsonb)
  ) into v_out;
  return v_out;
end $$;

-- 4. Transfers: keep the old branch's secretary in place, and tell the
--    new branch's secretary.
create or replace function public.transfer_member(p_member_id uuid, p_to_branch_id text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_from text;
  v_name text;
  v_secs uuid[];
begin
  if not private.can_manage_member(p_member_id) then
    raise exception 'You can only transfer members in your own area.' using errcode = 'P0001';
  end if;
  perform private.require_branch(p_to_branch_id);
  select home_branch_id, full_name into v_from, v_name from public.members where id = p_member_id;
  if v_from = p_to_branch_id then
    raise exception 'The member is already in this branch.' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.seats where unit_id = v_from and member_id = p_member_id and role = 'secretary') then
    raise exception 'This member is the branch secretary. Record the new secretary for the branch first.'
      using errcode = 'P0001';
  end if;
  delete from public.seats where unit_id = v_from and member_id = p_member_id;
  update public.members set home_branch_id = p_to_branch_id, updated_at = now()
   where id = p_member_id;
  insert into public.seats (unit_id, member_id, role) values (p_to_branch_id, p_member_id, 'member')
  on conflict (unit_id, member_id) do nothing;

  select array_agg(s.member_id) into v_secs
  from public.seats s where s.unit_id = p_to_branch_id and s.role = 'secretary' and s.member_id <> private.my_member_id();
  if v_secs is not null then
    perform private.notify_push(jsonb_build_object(
      'type', 'direct', 'member_ids', to_jsonb(v_secs),
      'title', 'Member transferred to your branch',
      'body', v_name || ' has joined ' || coalesce((select name from public.units where id = p_to_branch_id), 'your branch'),
      'data', jsonb_build_object('type', 'member', 'member_id', p_member_id)));
  end if;
end $$;

-- 5. Meetings: tell those called when a meeting is called, moved or
--    cancelled; keep meetings that already have attendance or minutes.
create or replace function private.meeting_when(p_at timestamptz)
returns text language sql immutable set search_path = '' as $$
  select to_char(p_at at time zone 'Asia/Kolkata', 'Dy DD Mon, HH12:MI AM')
$$;

create or replace function private.meeting_notice()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_ids uuid[];
  v_me uuid := private.my_member_id();
  v_title text;
  v_body text;
  v_m public.meetings;
begin
  v_m := case when tg_op = 'DELETE' then old else new end;
  if tg_op = 'DELETE' then
    if old.attendance_marked_at is not null or old.minutes_recorded_at is not null
       or exists (select 1 from public.meeting_attendance where meeting_id = old.id) then
      raise exception 'This meeting has attendance or minutes, so it stays in the record.' using errcode = 'P0001';
    end if;
    if old.starts_at < now() then
      return old;
    end if;
    v_title := 'Meeting cancelled';
    v_body := old.title || ' · ' || private.meeting_when(old.starts_at);
  elsif tg_op = 'INSERT' then
    if new.starts_at < now() then return new; end if;
    v_title := case when new.kind = 'general_body' then 'General body called' else 'Meeting called' end;
    v_body := new.title || ' · ' || private.meeting_when(new.starts_at)
              || case when coalesce(new.venue, '') <> '' then ' · ' || new.venue else '' end;
  else
    if new.starts_at < now()
       or (new.starts_at is not distinct from old.starts_at and new.venue is not distinct from old.venue) then
      return new;
    end if;
    v_title := 'Meeting changed';
    v_body := new.title || ' · now ' || private.meeting_when(new.starts_at)
              || case when coalesce(new.venue, '') <> '' then ' · ' || new.venue else '' end;
  end if;

  select array_agg(i.member_id) into v_ids
  from private.meeting_invitees(v_m.id) i
  where v_me is null or i.member_id <> v_me;

  if v_ids is not null then
    perform private.notify_push(jsonb_build_object(
      'type', 'direct', 'member_ids', to_jsonb(v_ids),
      'title', v_title, 'body', v_body,
      'data', case when tg_op = 'DELETE' then jsonb_build_object('type', 'notice')
                   else jsonb_build_object('type', 'meeting', 'meeting_id', v_m.id) end));
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;

create trigger meetings_notice_ins after insert on public.meetings
  for each row execute function private.meeting_notice();
create trigger meetings_notice_upd after update of starts_at, venue on public.meetings
  for each row execute function private.meeting_notice();
create trigger meetings_notice_del before delete on public.meetings
  for each row execute function private.meeting_notice();
