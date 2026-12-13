-- Secretary's report after each meeting, read by every committee above,
-- with a rolled-up overview of the whole tree below. This replaces the
-- send / accept / send back flow, which is removed.

-- ---------------------------------------------------- remove approval flow
drop trigger if exists meetings_lock_report on public.meetings;
drop function if exists private.lock_sent_report();
drop function if exists public.submit_meeting_report(uuid, text);
drop function if exists public.withdraw_meeting_report(uuid);
drop function if exists public.review_meeting_report(uuid, boolean, text);
drop function if exists public.meeting_report_history(uuid);
drop function if exists public.reports_to_review_count();
drop function if exists private.can_review_unit(text);
drop function if exists private.unit_secretaries(text);
drop table if exists public.meeting_report_log;
drop index if exists public.meetings_report_status_idx;
alter table public.meetings
  drop column if exists report_status,
  drop column if exists report_sent_at,
  drop column if exists report_sent_by,
  drop column if exists report_note,
  drop column if exists report_reviewed_at,
  drop column if exists report_reviewed_by,
  drop column if exists report_review_note;

-- ------------------------------------------------------ secretary's report
create table if not exists public.meeting_overviews (
  meeting_id uuid primary key references public.meetings (id) on delete cascade,
  unit_id text not null references public.units (id) on delete cascade,
  health text not null check (health in ('good', 'watch', 'serious')),
  areas text[] not null default '{}'
    check (areas <@ array['organisation', 'members', 'public', 'elections',
                          'mass_orgs', 'funds', 'discipline', 'other']::text[]),
  work_done text not null default '',
  issues text not null default '',
  help_needed text not null default '',
  political text not null default '',
  written_by uuid references public.members (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists meeting_overviews_unit_idx on public.meeting_overviews (unit_id);

-- Units whose reports I read: my committees and everything below them.
create or replace function private.seat_tree_unit_ids()
returns text[]
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(array_agg(u.id), '{}')
  from public.units u
  where u.ancestors && (select private.my_seat_unit_ids())
$$;
revoke all on function private.seat_tree_unit_ids() from public, anon;
grant execute on function private.seat_tree_unit_ids() to authenticated;

alter table public.meeting_overviews enable row level security;
revoke all on public.meeting_overviews from anon, authenticated;
grant select on public.meeting_overviews to authenticated;
create policy "Committees read reports of their own and lower committees"
  on public.meeting_overviews for select to authenticated
  using (unit_id = any ((select private.seat_tree_unit_ids())::text[])
         or (select private.is_state_office()));

-- Write or update the report of a meeting (the committee's secretary).
-- The secretary above is told when it is serious or asks for help.
create or replace function public.save_meeting_overview(
  p_meeting uuid, p_health text, p_areas text[], p_work_done text,
  p_issues text, p_help_needed text, p_political text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_mt public.meetings;
  v_unit public.units;
  v_old public.meeting_overviews;
  v_me uuid := private.my_member_id();
  v_help text := coalesce(trim(p_help_needed), '');
  v_to uuid[];
  v_alert boolean;
begin
  select * into v_mt from public.meetings where id = p_meeting;
  if v_mt.id is null then
    raise exception 'This meeting is no longer there.' using errcode = 'P0001';
  end if;
  if not (v_mt.unit_id = any (private.my_secretary_unit_ids())) then
    raise exception 'Only the committee''s secretary writes its report.' using errcode = 'P0001';
  end if;
  if v_mt.starts_at > now() + interval '2 hours' then
    raise exception 'Write the report once the meeting has started.' using errcode = 'P0001';
  end if;
  if p_health is null or p_health not in ('good', 'watch', 'serious') then
    raise exception 'Choose how things are going.' using errcode = 'P0001';
  end if;
  if coalesce(trim(p_work_done), '') = '' and coalesce(trim(p_issues), '') = '' and v_help = '' then
    raise exception 'Write at least the work done or the issues.' using errcode = 'P0001';
  end if;

  select * into v_old from public.meeting_overviews where meeting_id = p_meeting;
  insert into public.meeting_overviews as o
    (meeting_id, unit_id, health, areas, work_done, issues, help_needed, political, written_by)
  values (p_meeting, v_mt.unit_id, p_health, coalesce(p_areas, '{}'),
          coalesce(trim(p_work_done), ''), coalesce(trim(p_issues), ''), v_help,
          coalesce(trim(p_political), ''), v_me)
  on conflict (meeting_id) do update
     set health = excluded.health, areas = excluded.areas, work_done = excluded.work_done,
         issues = excluded.issues, help_needed = excluded.help_needed,
         political = excluded.political, written_by = excluded.written_by, updated_at = now();

  -- Tell the secretary above when it newly turns serious or asks for help.
  v_alert := (p_health = 'serious' and v_old.health is distinct from 'serious')
          or (v_help <> '' and coalesce(v_old.help_needed, '') = '');
  select * into v_unit from public.units where id = v_mt.unit_id;
  if v_alert and v_unit.parent_id is not null then
    v_to := array(select s.member_id from public.seats s
                  where s.unit_id = v_unit.parent_id and s.role = 'secretary'
                    and (v_me is null or s.member_id <> v_me));
    if cardinality(v_to) > 0 then
      perform private.notify_push(jsonb_build_object(
        'type', 'direct', 'member_ids', to_jsonb(v_to),
        'title', case when p_health = 'serious' then v_unit.name || ': serious situation'
                      else v_unit.name || ' needs help' end,
        'body', case when v_help <> '' then v_help
                     else coalesce(nullif(trim(p_issues), ''), v_mt.title) end,
        'data', jsonb_build_object('type', 'meeting', 'meeting_id', p_meeting)));
    end if;
  end if;
  return jsonb_build_object('saved', true);
end $$;

-- One report, with who wrote it and the meeting's numbers.
create or replace function public.meeting_overview(p_meeting uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'meeting_id', o.meeting_id, 'unit_id', o.unit_id, 'unit_name', u.name,
    'health', o.health, 'areas', to_jsonb(o.areas), 'work_done', o.work_done,
    'issues', o.issues, 'help_needed', o.help_needed, 'political', o.political,
    'written_by', m.full_name, 'updated_at', o.updated_at,
    'title', mt.title, 'starts_at', mt.starts_at, 'kind', mt.kind,
    'invited', mt.invited_count, 'present', mt.present_count,
    'attendance_marked', mt.attendance_marked_at is not null,
    'decisions', (select count(*) from unnest(mt.agenda_decisions) d where trim(d) <> ''))
  from public.meeting_overviews o
  join public.meetings mt on mt.id = o.meeting_id
  join public.units u on u.id = o.unit_id
  left join public.members m on m.id = o.written_by
  where o.meeting_id = p_meeting
    and (o.unit_id = any (private.seat_tree_unit_ids()) or private.is_state_office())
$$;

-- The tree overview: for a committee, totals over everything below it,
-- each committee directly below with its own latest report and its
-- rolled-up subtree, what needs attention, and the latest reports.
create or replace function public.report_tree(p_unit text, p_from date, p_to date)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_from timestamptz := (p_from::timestamp at time zone 'Asia/Kolkata');
  v_to timestamptz := ((p_to + 1)::timestamp at time zone 'Asia/Kolkata');
  v_out jsonb;
begin
  if not (p_unit = any (private.seat_tree_unit_ids()) or private.is_state_office()) then
    raise exception 'You can see reports only for your own committees.' using errcode = 'P0001';
  end if;

  with tree as (
    select u.id, u.name, u.level::text level, u.parent_id, u.ancestors
    from public.units u where p_unit = any (u.ancestors) and u.id <> p_unit
  ), mts as (
    select mt.id, mt.unit_id, mt.starts_at, mt.status, mt.invited_count, mt.present_count,
           mt.attendance_marked_at
    from public.meetings mt join tree t on t.id = mt.unit_id
    where mt.starts_at >= v_from and mt.starts_at < v_to and mt.starts_at < now()
  ), reps as (
    select o.*, mt.starts_at, mt.title
    from public.meeting_overviews o
    join public.meetings mt on mt.id = o.meeting_id
    join tree t on t.id = o.unit_id
    where mt.starts_at >= v_from and mt.starts_at < v_to
  ), latest as (
    select distinct on (unit_id) * from reps order by unit_id, starts_at desc
  ), kids as (
    select t.* from tree t where t.parent_id = p_unit
  ), kid_stats as (
    select k.id,
           (select count(*) from tree d where k.id = any (d.ancestors)) units,
           (select count(*) from latest l join tree d on d.id = l.unit_id where k.id = any (d.ancestors)) reported,
           (select count(*) from latest l join tree d on d.id = l.unit_id where k.id = any (d.ancestors) and l.health = 'good') good,
           (select count(*) from latest l join tree d on d.id = l.unit_id where k.id = any (d.ancestors) and l.health = 'watch') watch,
           (select count(*) from latest l join tree d on d.id = l.unit_id where k.id = any (d.ancestors) and l.health = 'serious') serious,
           (select count(*) from latest l join tree d on d.id = l.unit_id where k.id = any (d.ancestors) and l.help_needed <> '') help,
           (select count(*) from mts m join tree d on d.id = m.unit_id where k.id = any (d.ancestors) and m.status = 'held') held,
           (select case when sum(m.invited_count) > 0 then round(100.0 * sum(m.present_count) / sum(m.invited_count))::int end
              from mts m join tree d on d.id = m.unit_id
              where k.id = any (d.ancestors) and m.attendance_marked_at is not null) attendance_pct
    from kids k
  )
  select jsonb_build_object(
    'units', (select count(*) from tree),
    'reported', (select count(*) from latest),
    'good', (select count(*) from latest where health = 'good'),
    'watch', (select count(*) from latest where health = 'watch'),
    'serious', (select count(*) from latest where health = 'serious'),
    'help', (select count(*) from latest where help_needed <> ''),
    'held', (select count(*) from mts where status = 'held'),
    'attendance_pct', (select case when sum(invited_count) > 0
                              then round(100.0 * sum(present_count) / sum(invited_count))::int end
                       from mts where attendance_marked_at is not null),
    'areas', coalesce((select jsonb_agg(jsonb_build_object('area', a, 'count', n) order by n desc, a)
                       from (select a, count(*) n from latest, unnest(areas) a group by a) x), '[]'::jsonb),
    'children', coalesce((select jsonb_agg(jsonb_build_object(
        'id', k.id, 'name', k.name, 'level', k.level,
        'units', s.units, 'reported', s.reported, 'good', s.good, 'watch', s.watch,
        'serious', s.serious, 'help', s.help, 'held', s.held, 'attendance_pct', s.attendance_pct,
        'own', (select jsonb_build_object('meeting_id', l.meeting_id, 'health', l.health,
                                          'starts_at', l.starts_at, 'help_needed', l.help_needed,
                                          'issues', l.issues, 'work_done', l.work_done)
                from latest l where l.unit_id = k.id))
        order by (s.serious > 0) desc, (s.help > 0) desc, (s.watch > 0) desc, k.name)
        from kids k join kid_stats s on s.id = k.id), '[]'::jsonb),
    'attention', coalesce((select jsonb_agg(x order by (x->>'health' = 'serious') desc, x->>'starts_at' desc)
        from (select jsonb_build_object(
                'meeting_id', l.meeting_id, 'unit_id', l.unit_id, 'unit_name', t.name, 'level', t.level,
                'parent_name', (select p.name from public.units p where p.id = t.parent_id),
                'health', l.health, 'starts_at', l.starts_at, 'help_needed', l.help_needed,
                'issues', l.issues, 'work_done', l.work_done, 'areas', to_jsonb(l.areas)) x
              from latest l join tree t on t.id = l.unit_id
              where l.health = 'serious' or l.help_needed <> ''
              order by l.starts_at desc limit 40) q), '[]'::jsonb),
    'recent', coalesce((select jsonb_agg(x order by x->>'starts_at' desc)
        from (select jsonb_build_object(
                'meeting_id', r.meeting_id, 'unit_id', r.unit_id, 'unit_name', t.name, 'level', t.level,
                'parent_name', (select p.name from public.units p where p.id = t.parent_id),
                'health', r.health, 'starts_at', r.starts_at, 'help_needed', r.help_needed,
                'issues', r.issues, 'work_done', r.work_done, 'areas', to_jsonb(r.areas)) x
              from reps r join tree t on t.id = r.unit_id
              order by r.starts_at desc limit 40) q), '[]'::jsonb)
  ) into v_out;
  return v_out;
end $$;

-- The meeting list keeps working, now with each meeting's report health.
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
  v_out jsonb;
begin
  if not (p_unit = any (private.managed_unit_ids()) or private.is_state_office()) then
    raise exception 'Only secretaries see the reports of their area.' using errcode = 'P0001';
  end if;
  with tree as (
    select u.id, u.name, u.level, u.parent_id from public.units u where p_unit = any (u.ancestors)
  ), mts as (
    select mt.*, t.name unit_name, t.level::text unit_level,
           (select count(*) from unnest(mt.agenda_decisions) d where trim(d) <> '')::int decisions,
           o.health
    from public.meetings mt join tree t on t.id = mt.unit_id
    left join public.meeting_overviews o on o.meeting_id = mt.id
    where mt.starts_at >= v_from and mt.starts_at < v_to and mt.starts_at < now()
  )
  select jsonb_build_object(
    'meetings', coalesce((select jsonb_agg(jsonb_build_object(
        'id', id, 'unit_id', unit_id, 'unit_name', unit_name, 'unit_level', unit_level,
        'title', title, 'kind', kind, 'starts_at', starts_at, 'status', status,
        'invited', invited_count, 'present', present_count,
        'attendance_marked', attendance_marked_at is not null,
        'decisions', decisions, 'health', health) order by starts_at desc) from mts), '[]'::jsonb),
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

revoke all on function public.save_meeting_overview(uuid, text, text[], text, text, text, text) from public, anon;
revoke all on function public.meeting_overview(uuid) from public, anon;
revoke all on function public.report_tree(text, date, date) from public, anon;
revoke all on function public.meeting_reports(text, date, date) from public, anon;
grant execute on function public.save_meeting_overview(uuid, text, text[], text, text, text, text) to authenticated;
grant execute on function public.meeting_overview(uuid) to authenticated;
grant execute on function public.report_tree(text, date, date) to authenticated;
grant execute on function public.meeting_reports(text, date, date) to authenticated;
