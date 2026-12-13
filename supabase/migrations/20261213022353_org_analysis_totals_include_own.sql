-- The totals at the top of the analysis count the committee's own meetings
-- too (its committee meetings and general bodies), not only those below.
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
  ), allm as (
    select mt.* from public.meetings mt join public.units u on u.id = mt.unit_id
    where p_unit = any (u.ancestors)
      and mt.starts_at >= v_from and mt.starts_at < v_to and mt.starts_at < now()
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
    'meetings', (select count(*) from allm where status = 'held'),
    'no_report', (select count(*) from allm where status = 'scheduled'),
    'late_tasks', (select count(*) from public.action_items a join public.units u on u.id = a.unit_id
                    where p_unit = any (u.ancestors) and a.status <> 'done' and a.due < current_date),
    'complaints', coalesce((select sum(complaints) from per_kid), 0),
    'attendance_pct', (select case when sum(invited_count) > 0
                              then round(100.0 * sum(present_count) / sum(invited_count))::int end
                       from allm where attendance_marked_at is not null)
  ) into v_out;
  return v_out;
end $$;
