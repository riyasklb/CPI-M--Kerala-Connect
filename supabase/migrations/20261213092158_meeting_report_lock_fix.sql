-- The lock lets a change through only when the report status itself moves
-- (only the report functions can change it, through column grants).
create or replace function private.lock_sent_report()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if old.report_status in ('sent', 'accepted')
     and new.report_status is not distinct from old.report_status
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


-- Reports waiting for my review come first.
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
    select m.*, p.name parent_name, sb.full_name sent_by_name, rb.full_name reviewed_by_name,
           coalesce(m.report_status = 'sent' and m.can_review, false) for_me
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
        order by for_me desc, starts_at desc) from all_rows), '[]'::jsonb),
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

