-- Voters: the big picture for the State Committee (and any committee above
-- the branch): numbers only, over every voter the person may count.
-- Side, gender, age, community, job, polling day, house visits week by week,
-- how booths are organised (branch picked, shared, to settle, booth
-- secretary), how many branches are at work, and each district.

create or replace function public.voter_big_picture()
returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare
  parts uuid[] := private.voter_part_ids();
  jobs text[] := array['govt','private','daily_wage','gulf','farmer','fishing','business','homemaker','student','retired','no_job'];
  wk date := date_trunc('week', (now() at time zone 'Asia/Kolkata'))::date;
  r jsonb;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;

  with vv as materialized (
    select v.id, v.ac_part_id, v.household_id, v.gender, v.age, v.branch_id,
           f.voter_id as noted, f.side, f.community, f.employment, f.status, f.needs, f.vote_plan, f.updated_at
    from public.voters v
    left join public.voter_field_notes f on f.voter_id = v.id
    where v.ac_part_id = any (parts)
      and (v.ac_part_id = any (array(select unnest(private.voter_full_part_ids())))
        or v.branch_id = any (array(select unnest(private.voter_branch_ids())))
        or (v.branch_id is null and v.ac_part_id = any (array(select unnest(private.voter_open_part_ids())))))
  ), bp as (
    select distinct ac_part_id from vv
  )
  select jsonb_build_object(
    'voters', count(*),
    'houses', count(distinct household_id),
    'visited', count(noted),
    'side', jsonb_build_object(
      'ours', count(*) filter (where side = 'ours'),
      'can_win', count(*) filter (where side = 'can_win'),
      'neutral', count(*) filter (where side = 'neutral'),
      'udf', count(*) filter (where side = 'udf'),
      'bjp', count(*) filter (where side = 'bjp'),
      'other', count(*) filter (where side = 'other'),
      'none', count(*) filter (where side is null)),
    'gender', jsonb_build_object(
      'male', count(*) filter (where gender = 'male'),
      'female', count(*) filter (where gender = 'female'),
      'third_gender', count(*) filter (where gender = 'third_gender')),
    'age', jsonb_build_object(
      '18-25', count(*) filter (where age between 18 and 25),
      '26-40', count(*) filter (where age between 26 and 40),
      '41-55', count(*) filter (where age between 41 and 55),
      '56-70', count(*) filter (where age between 56 and 70),
      '71+', count(*) filter (where age >= 71)),
    'community', jsonb_build_object(
      'hindu', count(*) filter (where community = 'hindu'),
      'muslim', count(*) filter (where community = 'muslim'),
      'christian', count(*) filter (where community = 'christian'),
      'other', count(*) filter (where community = 'other'),
      'not_told', count(*) filter (where community = 'not_told'),
      'none', count(*) filter (where community is null)),
    'job', (select jsonb_object_agg(j, (select count(*) from vv x where x.employment = j)) from unnest(jobs) j)
           || jsonb_build_object(
             'other', count(*) filter (where employment is not null and not (employment = any (jobs))),
             'none', count(*) filter (where employment is null)),
    'polling', jsonb_build_object(
      'will_vote', count(*) filter (where vote_plan = 'coming'),
      'transport', count(*) filter (where 'transport' = any (needs)),
      'home_vote', count(*) filter (where 'home_vote' = any (needs)),
      'abroad_coming', count(*) filter (where status in ('abroad', 'away') and vote_plan = 'coming'),
      'died', count(*) filter (where status = 'died'),
      'visit_again', count(*) filter (where 'follow_up' = any (needs))),
    -- Voters whose latest note falls in each of the last 8 weeks (oldest first).
    'weeks', (select jsonb_agg(jsonb_build_object('start', w.d, 'visits',
                     (select count(*) from vv x where x.updated_at >= w.d and x.updated_at < w.d + 7)) order by w.d)
              from generate_series(wk - 49, wk, interval '7 days') w0(t), lateral (select w0.t::date as d) w),
    'booths', jsonb_build_object(
      'total', (select count(*) from bp),
      'picked', (select count(distinct c.ac_part_id) from public.branch_booths c
                 where c.ended_at is null and c.ac_part_id in (select ac_part_id from bp)),
      'shared', (select count(*) from (select c.ac_part_id from public.branch_booths c
                 where c.ended_at is null and c.ac_part_id in (select ac_part_id from bp)
                 group by c.ac_part_id having count(*) > 1) s),
      'to_settle', (select count(*) from private.booth_section_map(array(select ac_part_id from bp)) m where m.settle),
      'with_secretary', (select count(distinct s.ac_part_id) from public.booth_secretaries s
                         where s.revoked_at is null and s.ac_part_id in (select ac_part_id from bp)),
      'no_branch_voters', count(*) filter (where branch_id is null)),
    'branches', jsonb_build_object(
      'started', count(distinct branch_id),
      'active_week', count(distinct branch_id) filter (where updated_at >= now() - interval '7 days'),
      'voter_admins', (select count(*) from public.branch_voter_admins a
                       where a.revoked_at is null and a.branch_id in (select distinct branch_id from vv where branch_id is not null))),
    'districts', coalesce((
      select jsonb_agg(jsonb_build_object('id', d.id, 'name', d.name, 'voters', x.n, 'visited', x.visited,
               'ours', x.ours, 'can_win', x.can_win, 'noted', x.noted, 'booths', x.booths) order by d.name)
      from (select a.district_id, count(*) n, count(vv.noted) visited,
                   count(*) filter (where vv.side = 'ours') ours,
                   count(*) filter (where vv.side = 'can_win') can_win,
                   count(vv.side) noted, count(distinct vv.ac_part_id) booths
            from vv join public.ac_polling_parts p on p.id = vv.ac_part_id
            join public.assembly_constituencies a on a.id = p.ac_id
            group by a.district_id) x
      join public.districts d on d.id = x.district_id), '[]'::jsonb))
  into r from vv;
  return r;
end $$;

revoke all on function public.voter_big_picture() from public, anon;
grant execute on function public.voter_big_picture() to authenticated;
