-- Analysis as a tree: members by gender and age, attendance (overall and by
-- gender and age), and work, for a committee and each one directly below.

-- Gender, kept by the member or their secretary. Like blood group, it is not
-- in the columns other members can read.
alter table public.members add column if not exists gender text
  check (gender in ('male', 'female', 'other'));

-- Where a member is counted: their home branch, or else the lowest committee
-- they sit on. Each member is counted once.
create or replace function private.member_places(p_unit text)
returns table (member_id uuid, unit_id text)
language sql stable security definer set search_path = '' as $$
  with tree as (
    select u.id from public.units u where u.ancestors @> array[p_unit]
  ), placed as (
    select m.id, m.home_branch_id place
    from public.members m
    where m.status = 'active' and m.home_branch_id in (select id from tree)
    union all
    select m.id, (select s.unit_id from public.seats s join public.units u on u.id = s.unit_id
                  where s.member_id = m.id order by cardinality(u.ancestors) desc, u.id limit 1)
    from public.members m
    where m.status = 'active' and m.home_branch_id is null
      and exists (select 1 from public.seats s where s.member_id = m.id and s.unit_id in (select id from tree))
  )
  select p.id, p.place from placed p where p.place in (select id from tree)
$$;

create or replace function private.require_analysis(p_unit text)
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if p_unit is null or not (p_unit = any (private.managed_unit_ids()) or private.is_state_office()) then
    raise exception 'Only secretaries see the analysis of their area.' using errcode = 'P0001';
  end if;
end $$;

-- One row for each committee directly below, and one ("own") for what
-- belongs to the committee itself. The rows add up to the whole.
create or replace function public.org_insights(p_unit text, p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_from timestamptz := (p_from::timestamp at time zone 'Asia/Kolkata');
  v_to timestamptz := ((p_to + 1)::timestamp at time zone 'Asia/Kolkata');
  v_complaints boolean;
  v_out jsonb;
begin
  perform private.require_analysis(p_unit);
  -- Complaints go past the area, local and branch secretaries: only the
  -- district secretary and the State office get their number.
  v_complaints := private.is_state_office() or exists (
    select 1 from public.units d, public.units u
    where u.id = p_unit and d.id = any (u.ancestors) and d.level = 'district'
      and d.id = any (private.my_secretary_unit_ids()));
  with tree as (
    select u.id, coalesce(u.ancestors[array_position(u.ancestors, p_unit) + 1], p_unit) k
    from public.units u where u.ancestors @> array[p_unit]
  ), un as (
    select k, count(*)::int units from tree group by k
  ), who as (
    select m.id, m.gender, extract(year from age(m.birth_date))::int age, m.member_since
    from public.members m
  ), pp as (
    select t.k, count(*)::int members,
      count(*) filter (where w.gender = 'male')::int men,
      count(*) filter (where w.gender = 'female')::int women,
      count(*) filter (where w.gender = 'other')::int other_gender,
      count(*) filter (where w.age < 30)::int u30,
      count(*) filter (where w.age between 30 and 44)::int a30,
      count(*) filter (where w.age between 45 and 59)::int a45,
      count(*) filter (where w.age >= 60)::int a60,
      coalesce(sum(w.age), 0)::int age_sum, count(w.age)::int age_n,
      count(*) filter (where w.member_since > extract(year from now()) - 5)::int recent
    from private.member_places(p_unit) p join tree t on t.id = p.unit_id join who w on w.id = p.member_id
    group by t.k
  ), mts as (
    select mt.unit_id, mt.status, mt.attendance_marked_at, t.k
    from public.meetings mt join tree t on t.id = mt.unit_id
    where mt.starts_at >= v_from and mt.starts_at < v_to and mt.starts_at < now()
  ), mm as (
    select k, count(*) filter (where status = 'held')::int meetings,
      count(*) filter (where status = 'scheduled')::int no_report,
      count(*) filter (where attendance_marked_at is null)::int unmarked,
      count(distinct unit_id) filter (where status = 'held')::int met
    from mts group by k
  ), att as (
    -- A general body is marked branch by branch, and counts for the branch.
    select t.k, a.meeting_id, (a.status = 'present') here, w.gender, w.age
    from public.meetings mt
    join public.meeting_attendance a on a.meeting_id = mt.id
    join tree t on t.id = case when mt.kind = 'general_body' then coalesce(a.branch_id, mt.unit_id) else mt.unit_id end
    join who w on w.id = a.member_id
    where mt.starts_at >= v_from and mt.starts_at < v_to
  ), aa as (
    select k, count(*)::int called, count(*) filter (where here)::int present,
      count(*) filter (where gender = 'male')::int men_called,
      count(*) filter (where gender = 'male' and here)::int men_present,
      count(*) filter (where gender = 'female')::int women_called,
      count(*) filter (where gender = 'female' and here)::int women_present,
      count(*) filter (where age < 30)::int u30_called,
      count(*) filter (where age < 30 and here)::int u30_present,
      count(*) filter (where age between 30 and 44)::int a30_called,
      count(*) filter (where age between 30 and 44 and here)::int a30_present,
      count(*) filter (where age between 45 and 59)::int a45_called,
      count(*) filter (where age between 45 and 59 and here)::int a45_present,
      count(*) filter (where age >= 60)::int a60_called,
      count(*) filter (where age >= 60 and here)::int a60_present
    from att group by k
  ), tk as (
    select t.k, count(*) filter (where a.status <> 'done')::int open_tasks,
      count(*) filter (where a.status <> 'done' and a.due < current_date)::int late_tasks,
      count(*) filter (where a.status = 'done')::int done_tasks
    from public.action_items a join tree t on t.id = a.unit_id group by t.k
  ), cc as (
    select t.k, count(*)::int complaints
    from public.complaints c join tree t on t.id = coalesce(c.branch_id, c.district_id)
    where v_complaints and c.status <> 'closed' group by t.k
  )
  select jsonb_build_object(
    'complaints_shown', v_complaints,
    'marked', (select count(distinct meeting_id) from att),
    'rows', coalesce(jsonb_agg(
      jsonb_build_object('id', u.id, 'name', u.name, 'level', u.level, 'own', u.id = p_unit, 'units', un.units)
      || coalesce(to_jsonb(pp) - 'k', '{}') || coalesce(to_jsonb(mm) - 'k', '{}') || coalesce(to_jsonb(aa) - 'k', '{}')
      || coalesce(to_jsonb(tk) - 'k', '{}') || coalesce(to_jsonb(cc) - 'k', '{}')
      order by (u.id = p_unit), u.name), '[]'::jsonb))
  into v_out
  from un join public.units u on u.id = un.k
  left join pp on pp.k = un.k left join mm on mm.k = un.k left join aa on aa.k = un.k
  left join tk on tk.k = un.k left join cc on cc.k = un.k;
  return v_out;
end $$;

-- The committee's own people and how often they came to the meetings they
-- were called to.
create or replace function public.org_member_attendance(p_unit text, p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_from timestamptz := (p_from::timestamp at time zone 'Asia/Kolkata');
  v_to timestamptz := ((p_to + 1)::timestamp at time zone 'Asia/Kolkata');
begin
  perform private.require_analysis(p_unit);
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', m.id, 'name', m.full_name, 'role', s.role,
        'called', coalesce(x.called, 0), 'present', coalesce(x.present, 0), 'leave', coalesce(x.leave, 0))
        order by m.full_name)
    from public.members m
    left join public.seats s on s.member_id = m.id and s.unit_id = p_unit
    left join lateral (
      select count(*) called, count(*) filter (where a.status = 'present') present,
             count(*) filter (where a.status = 'leave') leave
      from public.meeting_attendance a join public.meetings mt on mt.id = a.meeting_id
      where a.member_id = m.id and mt.starts_at >= v_from and mt.starts_at < v_to) x on true
    where m.status = 'active' and (s.id is not null or m.home_branch_id = p_unit)), '[]'::jsonb);
end $$;

-- What needs attention below a committee, one entry for each reason with
-- how many there are, not one for each committee.
create or replace function public.org_attention_groups(p_unit text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.require_analysis(p_unit);
  return coalesce((
    with tree as (
      select u.id, u.name, u.level, u.parent_id from public.units u
      where u.ancestors @> array[p_unit] and u.id <> p_unit
    ), last_meeting as (
      select mt.unit_id, max(mt.starts_at) last_held
      from public.meetings mt where mt.kind = 'committee' and mt.status = 'held' group by mt.unit_id
    ), items as (
      select t.id, t.name, t.parent_id, 'no_meeting' reason, 1 ord,
             coalesce(extract(day from now() - lm.last_held)::int, -1) value,
             coalesce(extract(day from now() - lm.last_held)::int, 100000) weight
      from tree t left join last_meeting lm on lm.unit_id = t.id
      where t.level in ('area', 'local', 'branch')
        and (lm.last_held is null or lm.last_held < now() - interval '60 days')
        and exists (select 1 from public.seats s where s.unit_id = t.id)
      union all
      select t.id, t.name, t.parent_id, 'no_report', 2, count(*)::int, count(*)::int
      from tree t join public.meetings mt on mt.unit_id = t.id
      where mt.status = 'scheduled' and mt.starts_at < now() - interval '2 days'
        and mt.starts_at > now() - interval '90 days'
      group by t.id, t.name, t.parent_id
      union all
      select t.id, t.name, t.parent_id, 'late_tasks', 3, count(*)::int, count(*)::int
      from tree t join public.action_items a on a.unit_id = t.id
      where a.status <> 'done' and a.due < current_date
      group by t.id, t.name, t.parent_id
      union all
      select t.id, t.name, t.parent_id, 'low_general_body', 4, g.pct, 100 - g.pct
      from tree t join lateral (
        select (select round(100.0 * count(*) filter (where a.status = 'present') / nullif(count(*), 0))::int
                from public.meeting_attendance a where a.meeting_id = mt.id) pct
        from public.meetings mt
        where mt.unit_id = t.id and mt.kind = 'general_body' and mt.attendance_marked_at is not null
          and mt.starts_at < now() - interval '1 day'
        order by mt.starts_at desc limit 1) g on true
      where g.pct < 50
      union all
      select b.id, b.name, b.parent_id, 'attendance_missing', 5, 1, 1
      from tree b
      where b.level = 'branch' and exists (
        select 1 from public.meetings g
        where g.kind = 'general_body' and g.unit_id = b.parent_id
          and g.starts_at < now() - interval '1 day' and g.starts_at > now() - interval '30 days'
          and not exists (select 1 from public.meeting_attendance a where a.meeting_id = g.id and a.branch_id = b.id))
    ), ranked as (
      select i.*, count(*) over (partition by reason) n,
             row_number() over (partition by reason order by weight desc, name) rn
      from items i
    )
    select jsonb_agg(g order by (g->>'ord')::int) from (
      select jsonb_build_object('reason', reason, 'ord', ord, 'count', n,
        'items', jsonb_agg(jsonb_build_object('unit_id', r.id, 'name', r.name, 'value', r.value,
                   'parent_name', coalesce(p.name, '')) order by r.rn)) g
      from ranked r left join public.units p on p.id = r.parent_id
      where r.rn <= 100 group by reason, ord, n) q), '[]'::jsonb);
end $$;

revoke all on function public.org_insights(text, date, date) from public, anon;
revoke all on function public.org_member_attendance(text, date, date) from public, anon;
revoke all on function public.org_attention_groups(text) from public, anon;
grant execute on function public.org_insights(text, date, date) to authenticated;
grant execute on function public.org_member_attendance(text, date, date) to authenticated;
grant execute on function public.org_attention_groups(text) to authenticated;

-- Gender with the member's other details.
create or replace function public.member_details(p_member uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_m public.members;
begin
  if not (p_member = private.my_member_id() or private.can_manage_member(p_member) or private.is_state_office()) then
    return null;
  end if;
  select * into v_m from public.members where id = p_member;
  if v_m.id is null then return null; end if;
  return jsonb_build_object(
    'email', v_m.email, 'address', v_m.address, 'blood_group', v_m.blood_group,
    'education', v_m.education, 'birth_date', v_m.birth_date, 'gender', v_m.gender,
    'updated_at', v_m.updated_at);
end $$;

create or replace function private.save_gender(p_member uuid, p_gender text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if coalesce(p_gender, '') not in ('', 'male', 'female', 'other') then
    raise exception 'Choose the gender from the list.' using errcode = 'P0001';
  end if;
  update public.members set gender = nullif(p_gender, ''), updated_at = now() where id = p_member;
end $$;

create or replace function public.set_my_gender(p_gender text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if private.my_member_id() is null then
    raise exception 'Sign in as a party member to change your profile.' using errcode = 'P0001';
  end if;
  perform private.save_gender(private.my_member_id(), p_gender);
end $$;

create or replace function public.set_member_gender(p_member uuid, p_gender text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not (private.can_manage_member(p_member) or private.is_state_office()) then
    raise exception 'You can only change members in your own area.' using errcode = 'P0001';
  end if;
  perform private.save_gender(p_member, p_gender);
end $$;

revoke all on function private.save_gender(uuid, text) from public, anon, authenticated;
revoke all on function public.set_my_gender(text) from public, anon;
revoke all on function public.set_member_gender(uuid, text) from public, anon;
grant execute on function public.set_my_gender(text) to authenticated;
grant execute on function public.set_member_gender(uuid, text) to authenticated;

-- Community totals count the same members as the rest of the analysis.
do $$
declare v text := pg_get_functiondef('public.org_community_totals(text)'::regprocedure); n text;
begin
  n := regexp_replace(v,
    'select m\.id\s+from public\.members m join public\.units b on b\.id = m\.home_branch_id\s+where m\.status = ''active'' and p_unit = any \(b\.ancestors\)',
    'select p.member_id id from private.member_places(p_unit) p', 'g');
  if n = v then raise exception 'community totals not changed'; end if;
  execute n;
end $$;

-- Reports and Analysis show the same attendance: of the people marked. A
-- branch that has not marked a general body yet is not counted as absent.
do $$
declare f text; v text; n text;
begin
  foreach f in array array['public.report_tree(text,date,date)', 'public.meeting_reports(text,date,date)'] loop
    v := pg_get_functiondef(f::regprocedure);
    n := replace(v, 'sum(m.invited_count)', 'sum((select count(*) from public.meeting_attendance ma where ma.meeting_id = m.id))');
    n := replace(n, 'sum(invited_count)', 'sum((select count(*) from public.meeting_attendance ma where ma.meeting_id = mts.id))');
    if n = v then raise exception 'attendance not changed in %', f; end if;
    execute n;
  end loop;
end $$;
