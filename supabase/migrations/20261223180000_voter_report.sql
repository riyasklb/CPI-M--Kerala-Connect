-- The full report of a branch or booth: side by age, gender, job and street,
-- whole houses, groups to remember, and visits a week. Numbers only, for the
-- same voters as voter_dashboard. Side is never crossed with community.
create or replace function public.voter_report(p_branch_id text default null, p_part_id uuid default null)
 returns jsonb language plpgsql stable security definer set search_path to ''
as $function$
declare
  parts uuid[] := private.voter_part_ids();
  full_parts uuid[] := private.voter_full_part_ids();
  my_branches text[] := private.voter_branch_ids();
  open_parts uuid[] := private.voter_open_part_ids();
  jobs text[] := array['govt','private','daily_wage','gulf','farmer','fishing','business','homemaker','student','retired','no_job'];
  monday date := date_trunc('week', now() at time zone 'Asia/Kolkata')::date;
  r jsonb;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if p_branch_id is null and p_part_id is null then
    raise exception 'Choose a branch or a booth.' using errcode = '22023';
  end if;
  with vv as materialized (
    select v.ac_part_id, v.section_number, v.household_id, v.age, f.voter_id as noted, f.side, f.status, f.needs, f.updated_at,
           case when v.age between 18 and 25 then '18-25' when v.age between 26 and 40 then '26-40'
                when v.age between 41 and 55 then '41-55' when v.age between 56 and 70 then '56-70'
                when v.age >= 71 then '71+' end as band,
           v.gender, case when f.employment = any (jobs) then f.employment when f.employment is not null then 'other' end as job
    from public.voters v left join public.voter_field_notes f on f.voter_id = v.id
    where v.ac_part_id = any (parts)
      and (v.ac_part_id = any (full_parts) or v.branch_id = any (my_branches)
        or (v.branch_id is null and v.ac_part_id = any (open_parts)))
      and (p_part_id is null or v.ac_part_id = p_part_id)
      and (p_branch_id is null or v.branch_id = p_branch_id)
  ), cuts as (
    select x.kind, x.key, count(*) as voters, count(v.noted) as visited,
           count(*) filter (where v.side = 'ours') as ours, count(*) filter (where v.side = 'can_win') as can_win,
           count(*) filter (where v.side = 'neutral') as neutral, count(*) filter (where v.side = 'udf') as udf,
           count(*) filter (where v.side = 'bjp') as bjp, count(*) filter (where v.side = 'other') as other
    from vv v cross join lateral (values ('all', 'all'), ('age', v.band), ('gender', v.gender), ('job', v.job)) x(kind, key)
    where x.key is not null group by 1, 2
  ), house as (
    select v.household_id, v.ac_part_id, min(v.section_number) as section_number, count(*) > count(v.noted) as is_left,
           bool_or(coalesce(v.side in ('ours', 'can_win'), false)) as us,
           bool_or(coalesce(v.side in ('udf', 'bjp', 'other'), false)) as against,
           bool_or(coalesce(v.side = 'neutral', false)) as neutral
    from vv v where v.household_id is not null group by 1, 2
  ), street as (
    select v.ac_part_id, v.section_number, count(*) as voters, count(v.noted) as visited,
           count(*) filter (where v.side = 'ours') as ours, count(*) filter (where v.side = 'can_win') as can_win,
           count(*) filter (where v.side = 'neutral') as neutral, count(*) filter (where v.side = 'udf') as udf,
           count(*) filter (where v.side = 'bjp') as bjp, count(*) filter (where v.side = 'other') as other
    from vv v group by 1, 2
  ), street_house as (
    select h.ac_part_id, h.section_number, count(*) as houses, count(*) filter (where h.is_left) as houses_left
    from house h group by 1, 2
  )
  select jsonb_build_object(
    'all', coalesce((select to_jsonb(c) - 'kind' from cuts c where c.kind = 'all'), jsonb_build_object('key', 'all', 'voters', 0)),
    'age', coalesce((select jsonb_agg(to_jsonb(c) - 'kind' order by c.key) from cuts c where c.kind = 'age'), '[]'::jsonb),
    'gender', coalesce((select jsonb_agg(to_jsonb(c) - 'kind' order by c.key) from cuts c where c.kind = 'gender'), '[]'::jsonb),
    'job', coalesce((select jsonb_agg(to_jsonb(c) - 'kind' order by c.voters desc) from cuts c where c.kind = 'job'), '[]'::jsonb),
    'streets', coalesce((
      select jsonb_agg(jsonb_build_object('key', s.section_number, 'name_en', nullif(n.section_name_en, ''), 'name_ml', nullif(n.section_name_ml, ''),
               'part_number', p.part_number, 'houses', coalesce(h.houses, 0), 'houses_left', coalesce(h.houses_left, 0),
               'voters', s.voters, 'visited', s.visited, 'ours', s.ours, 'can_win', s.can_win, 'neutral', s.neutral,
               'udf', s.udf, 'bjp', s.bjp, 'other', s.other) order by p.part_number, s.section_number)
      from street s
      join public.ac_polling_parts p on p.id = s.ac_part_id
      left join public.ac_part_sections n on n.part_id = s.ac_part_id and n.section_number = s.section_number
      left join street_house h on h.ac_part_id = s.ac_part_id and h.section_number is not distinct from s.section_number
      -- The overseas list is not a street.
      where s.section_number < 900), '[]'::jsonb),
    'homes', (select jsonb_build_object(
        'ours', count(*) filter (where us and not against and not neutral),
        'mixed', count(*) filter (where us and (against or neutral)),
        'against', count(*) filter (where not us and against),
        'neutral', count(*) filter (where not us and not against and neutral),
        'none', count(*) filter (where not us and not against and not neutral)) from house),
    'groups', (select jsonb_build_object(
        'first_time', count(*) filter (where v.age between 18 and 21), 'seniors', count(*) filter (where v.age >= 71),
        'away', count(*) filter (where v.status in ('abroad', 'away')), 'died', count(*) filter (where v.status = 'died'),
        'transport', count(*) filter (where 'transport' = any (v.needs)), 'home_vote', count(*) filter (where 'home_vote' = any (v.needs)),
        'visit_again', count(*) filter (where 'follow_up' = any (v.needs))) from vv v),
    'weeks', (select jsonb_agg(jsonb_build_object('start', w.d, 'visits', (
        select count(*) from vv v where (v.updated_at at time zone 'Asia/Kolkata')::date >= w.d
          and (v.updated_at at time zone 'Asia/Kolkata')::date < w.d + 7)) order by w.d)
      from (select monday - 7 * g as d from generate_series(0, 7) g) w))
  into r;
  return r;
end $function$;
revoke all on function public.voter_report(text, uuid) from public, anon;
grant execute on function public.voter_report(text, uuid) to authenticated, service_role;
notify pgrst, 'reload schema';
