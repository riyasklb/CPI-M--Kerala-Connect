-- With a whole constituency loaded (168,000 voters) the Voters tab read every
-- voter several times and passed the 8-second limit. Same answers, less
-- reading: an index with just what the counts need, and the visits (few)
-- counted apart from the voters (many).

create index if not exists voters_counts_idx on public.voters (ac_part_id, household_id)
  include (id, gender, age, branch_id);

create or replace function public.voter_overview()
 returns table(part_id uuid, district_id uuid, district_name text, ac_id uuid, ac_number integer, ac_name text, local_body_id uuid, local_body_name text, part_number integer, station_name text, total bigint, men bigint, women bigint, first_time bigint, seniors bigint, households bigint, updated bigint, supporter bigint, leaning_us bigint, undecided bigint, leaning_away bigint, opposed bigint, abroad bigint, away bigint, shifted bigint, died bigint, duplicate bigint, transport bigint, home_vote bigint, correction bigint, follow_up bigint, with_phone bigint, last_update timestamp with time zone, married bigint)
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  full_parts uuid[] := private.voter_full_part_ids();
  my_branches text[] := private.voter_branch_ids();
  open_parts uuid[] := private.voter_open_part_ids();
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  with roll as (
    select v.ac_part_id as part, count(*) as total,
           count(*) filter (where v.gender = 'male') as men, count(*) filter (where v.gender = 'female') as women,
           count(*) filter (where v.age <= 21) as first_time, count(*) filter (where v.age >= 60) as seniors,
           count(distinct v.household_id) as households
    from public.voters v
    where v.ac_part_id = any (full_parts) or v.branch_id = any (my_branches)
       or (v.branch_id is null and v.ac_part_id = any (open_parts))
    group by v.ac_part_id
  ), notes as (
    select v.ac_part_id as part, count(*) as updated,
           count(*) filter (where f.leaning = 'supporter') as supporter, count(*) filter (where f.leaning = 'leaning_us') as leaning_us,
           count(*) filter (where f.leaning = 'undecided') as undecided, count(*) filter (where f.leaning = 'leaning_away') as leaning_away,
           count(*) filter (where f.leaning = 'opposed') as opposed,
           count(*) filter (where f.status = 'abroad') as abroad, count(*) filter (where f.status = 'away') as away,
           count(*) filter (where f.status = 'shifted') as shifted, count(*) filter (where f.status = 'died') as died,
           count(*) filter (where f.status = 'duplicate') as duplicate,
           count(*) filter (where 'transport' = any (f.needs)) as transport, count(*) filter (where 'home_vote' = any (f.needs)) as home_vote,
           count(*) filter (where 'correction' = any (f.needs)) as correction, count(*) filter (where 'follow_up' = any (f.needs)) as follow_up,
           count(f.phone) as with_phone, max(f.updated_at) as last_update, count(*) filter (where f.status = 'married') as married
    from public.voter_field_notes f join public.voters v on v.id = f.voter_id
    where v.ac_part_id = any (full_parts) or v.branch_id = any (my_branches)
       or (v.branch_id is null and v.ac_part_id = any (open_parts))
    group by v.ac_part_id
  )
  select p.id, d.id, d.name, a.id, a.ac_number, a.name, lb.id, lb.name, p.part_number,
         coalesce(p.polling_station_name_en, p.polling_station_name_ml),
         r.total, r.men, r.women, r.first_time, r.seniors, r.households,
         coalesce(n.updated, 0), coalesce(n.supporter, 0), coalesce(n.leaning_us, 0), coalesce(n.undecided, 0),
         coalesce(n.leaning_away, 0), coalesce(n.opposed, 0), coalesce(n.abroad, 0), coalesce(n.away, 0),
         coalesce(n.shifted, 0), coalesce(n.died, 0), coalesce(n.duplicate, 0), coalesce(n.transport, 0),
         coalesce(n.home_vote, 0), coalesce(n.correction, 0), coalesce(n.follow_up, 0), coalesce(n.with_phone, 0),
         n.last_update, coalesce(n.married, 0)
  from roll r
  join public.ac_polling_parts p on p.id = r.part
  join public.assembly_constituencies a on a.id = p.ac_id
  left join public.districts d on d.id = a.district_id
  left join public.local_bodies lb on lb.id = p.local_body_id
  left join notes n on n.part = r.part
  order by a.ac_number, p.part_number;
end $function$;

create or replace function public.voter_big_picture()
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  full_parts uuid[] := private.voter_full_part_ids();
  my_branches text[] := private.voter_branch_ids();
  open_parts uuid[] := private.voter_open_part_ids();
  jobs text[] := array['govt','private','daily_wage','gulf','farmer','fishing','business','homemaker','student','retired','no_job'];
  wk date := date_trunc('week', (now() at time zone 'Asia/Kolkata'))::date;
  r jsonb;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;

  with roll as materialized (
    -- One line per booth. A family belongs to one booth, so families add up.
    select v.ac_part_id, count(*) as n, count(distinct v.household_id) as houses,
           count(*) filter (where v.gender = 'male') as male, count(*) filter (where v.gender = 'female') as female,
           count(*) filter (where v.gender = 'third_gender') as third,
           count(*) filter (where v.age between 18 and 25) as a1, count(*) filter (where v.age between 26 and 40) as a2,
           count(*) filter (where v.age between 41 and 55) as a3, count(*) filter (where v.age between 56 and 70) as a4,
           count(*) filter (where v.age >= 71) as a5, count(*) filter (where v.branch_id is null) as no_branch
    from public.voters v
    where v.ac_part_id = any (full_parts) or v.branch_id = any (my_branches)
       or (v.branch_id is null and v.ac_part_id = any (open_parts))
    group by v.ac_part_id
  ), brs as materialized (
    select distinct v.branch_id from public.voters v
    where v.branch_id is not null and (v.ac_part_id = any (full_parts) or v.branch_id = any (my_branches))
  ), vn as materialized (
    select v.ac_part_id, v.branch_id, f.side, f.community, f.employment, f.status, f.needs, f.vote_plan, f.updated_at
    from public.voter_field_notes f join public.voters v on v.id = f.voter_id
    where v.ac_part_id = any (full_parts) or v.branch_id = any (my_branches)
       or (v.branch_id is null and v.ac_part_id = any (open_parts))
  ), t as (
    select coalesce(sum(n), 0) as n, coalesce(sum(houses), 0) as houses, coalesce(sum(male), 0) as male,
           coalesce(sum(female), 0) as female, coalesce(sum(third), 0) as third, coalesce(sum(a1), 0) as a1,
           coalesce(sum(a2), 0) as a2, coalesce(sum(a3), 0) as a3, coalesce(sum(a4), 0) as a4, coalesce(sum(a5), 0) as a5,
           coalesce(sum(no_branch), 0) as no_branch
    from roll
  )
  select jsonb_build_object(
    'voters', (select n from t),
    'houses', (select houses from t),
    'visited', count(*),
    'side', jsonb_build_object(
      'ours', count(*) filter (where side = 'ours'),
      'can_win', count(*) filter (where side = 'can_win'),
      'neutral', count(*) filter (where side = 'neutral'),
      'udf', count(*) filter (where side = 'udf'),
      'bjp', count(*) filter (where side = 'bjp'),
      'other', count(*) filter (where side = 'other'),
      'none', (select n from t) - count(side)),
    'gender', (select jsonb_build_object('male', male, 'female', female, 'third_gender', third) from t),
    'age', (select jsonb_build_object('18-25', a1, '26-40', a2, '41-55', a3, '56-70', a4, '71+', a5) from t),
    'community', jsonb_build_object(
      'hindu', count(*) filter (where community = 'hindu'),
      'muslim', count(*) filter (where community = 'muslim'),
      'christian', count(*) filter (where community = 'christian'),
      'other', count(*) filter (where community = 'other'),
      'not_told', count(*) filter (where community = 'not_told'),
      'none', (select n from t) - count(community)),
    'job', (select jsonb_object_agg(j, (select count(*) from vn x where x.employment = j)) from unnest(jobs) j)
           || jsonb_build_object(
             'other', count(*) filter (where employment is not null and not (employment = any (jobs))),
             'none', (select n from t) - count(employment)),
    'polling', jsonb_build_object(
      'will_vote', count(*) filter (where vote_plan = 'coming'),
      'transport', count(*) filter (where 'transport' = any (needs)),
      'home_vote', count(*) filter (where 'home_vote' = any (needs)),
      'abroad_coming', count(*) filter (where status in ('abroad', 'away') and vote_plan = 'coming'),
      'died', count(*) filter (where status = 'died'),
      'visit_again', count(*) filter (where 'follow_up' = any (needs))),
    'weeks', (select jsonb_agg(jsonb_build_object('start', w.d, 'visits',
                     (select count(*) from vn x where x.updated_at >= w.d and x.updated_at < w.d + 7)) order by w.d)
              from generate_series(wk - 49, wk, interval '7 days') w0(t), lateral (select w0.t::date as d) w),
    'booths', jsonb_build_object(
      'total', (select count(*) from roll),
      'picked', (select count(distinct c.ac_part_id) from public.branch_booths c
                 where c.ended_at is null and c.ac_part_id in (select ac_part_id from roll)),
      'shared', (select count(*) from (select c.ac_part_id from public.branch_booths c
                 where c.ended_at is null and c.ac_part_id in (select ac_part_id from roll)
                 group by c.ac_part_id having count(*) > 1) s),
      'to_settle', (select count(*) from private.booth_section_map(array(
                       select distinct c.ac_part_id from public.branch_booths c
                       where c.ended_at is null and c.ac_part_id in (select ac_part_id from roll))) m where m.settle),
      'with_secretary', (select count(distinct s.ac_part_id) from public.booth_secretaries s
                         where s.revoked_at is null and s.ac_part_id in (select ac_part_id from roll)),
      'no_branch_voters', (select no_branch from t)),
    'branches', jsonb_build_object(
      'started', (select count(*) from brs),
      'active_week', count(distinct branch_id) filter (where updated_at >= now() - interval '7 days'),
      'voter_admins', (select count(*) from public.branch_voter_admins a
                       where a.revoked_at is null and a.branch_id in (select branch_id from brs))),
    'districts', coalesce((
      select jsonb_agg(jsonb_build_object('id', d.id, 'name', d.name, 'voters', x.n, 'visited', x.visited,
               'ours', x.ours, 'can_win', x.can_win, 'noted', x.noted, 'booths', x.booths) order by d.name)
      from (select a.district_id, sum(q.n) as n, coalesce(sum(z.visited), 0) as visited, coalesce(sum(z.ours), 0) as ours,
                   coalesce(sum(z.can_win), 0) as can_win, coalesce(sum(z.noted), 0) as noted, count(*) as booths
            from roll q
            join public.ac_polling_parts p on p.id = q.ac_part_id
            join public.assembly_constituencies a on a.id = p.ac_id
            left join (select ac_part_id, count(*) as visited, count(*) filter (where side = 'ours') as ours,
                              count(*) filter (where side = 'can_win') as can_win, count(side) as noted
                       from vn group by ac_part_id) z on z.ac_part_id = q.ac_part_id
            group by a.district_id) x
      join public.districts d on d.id = x.district_id), '[]'::jsonb))
  into r from vn;
  return r;
end $function$;

-- Plan for the real number of booths every time, not a guess kept from before.
alter function public.voter_overview() set plan_cache_mode = 'force_custom_plan';
alter function public.voter_big_picture() set plan_cache_mode = 'force_custom_plan';
