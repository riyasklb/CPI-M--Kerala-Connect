-- Voters plan, step 3: the branch dashboard (22 Dec 2026).
-- * voter_dashboard: counts only (no names) for a branch or a booth: side,
--   gender, age groups, community, job, visited, and booth by booth.
-- * voter_list gets three more filters (side, community, job) so a tap on a
--   chart opens exactly those voters.

create or replace function public.voter_dashboard(p_branch_id text default null, p_part_id uuid default null)
 returns jsonb language plpgsql stable security definer set search_path to ''
as $$
declare
  parts uuid[] := private.voter_part_ids();
  r jsonb;
  jobs text[] := array['govt','private','daily_wage','gulf','farmer','fishing','business','homemaker','student','retired','no_job'];
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if p_branch_id is null and p_part_id is null then
    raise exception 'Choose a branch or a booth.' using errcode = '22023';
  end if;
  with vv as (
    select v.id, v.ac_part_id, v.household_id, v.gender, v.age,
           f.voter_id as noted, f.side, f.community, f.employment, f.status, f.needs, f.vote_plan
    from public.voters v
    left join public.voter_field_notes f on f.voter_id = v.id
    where v.ac_part_id = any (parts)
      and (v.ac_part_id = any (array(select unnest(private.voter_full_part_ids())))
        or v.branch_id = any (array(select unnest(private.voter_branch_ids())))
        or (v.branch_id is null and v.ac_part_id = any (array(select unnest(private.voter_open_part_ids())))))
      and (p_part_id is null or v.ac_part_id = p_part_id)
      and (p_branch_id is null or v.branch_id = p_branch_id)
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
      'third_gender', count(*) filter (where gender = 'third_gender'),
      'none', count(*) filter (where gender is null)),
    'age', jsonb_build_object(
      '18-25', count(*) filter (where age between 18 and 25),
      '26-40', count(*) filter (where age between 26 and 40),
      '41-55', count(*) filter (where age between 41 and 55),
      '56-70', count(*) filter (where age between 56 and 70),
      '71+', count(*) filter (where age >= 71),
      'none', count(*) filter (where age is null or age < 18)),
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
    'booths', coalesce((
      select jsonb_agg(jsonb_build_object('part_id', b.ac_part_id, 'part_number', p.part_number,
               'ac_number', a.ac_number, 'voters', b.n, 'visited', b.visited, 'ours', b.ours, 'noted', b.noted)
             order by a.ac_number, p.part_number)
      from (select ac_part_id, count(*) n, count(noted) visited,
                   count(*) filter (where side = 'ours') ours, count(side) noted
            from vv group by ac_part_id) b
      join public.ac_polling_parts p on p.id = b.ac_part_id
      join public.assembly_constituencies a on a.id = p.ac_id), '[]'::jsonb))
  into r from vv;
  return r;
end $$;
revoke execute on function public.voter_dashboard(text, uuid) from public, anon;
grant execute on function public.voter_dashboard(text, uuid) to authenticated;

do $do$
declare d text;
begin
  d := pg_get_functiondef('public.voter_list'::regproc);
  if position('p_job text' in d) > 0 then return; end if;
  d := replace(d, 'p_branch_id text DEFAULT NULL::text)' || chr(10) || ' RETURNS TABLE',
                  'p_branch_id text DEFAULT NULL::text, p_side text DEFAULT NULL::text, p_community text DEFAULT NULL::text, p_job text DEFAULT NULL::text)'
                  || chr(10) || ' RETURNS TABLE');
  d := replace(d, '    and (p_has_phone is null or (f.phone is not null) = p_has_phone)' || chr(10),
    '    and (p_has_phone is null or (f.phone is not null) = p_has_phone)' || chr(10) ||
    '    and (p_side is null or (p_side = ''none'' and f.side is null) or f.side = p_side)' || chr(10) ||
    '    and (p_community is null or (p_community = ''none'' and f.community is null) or f.community = p_community)' || chr(10) ||
    '    and (p_job is null or (p_job = ''none'' and f.employment is null) or f.employment = p_job' || chr(10) ||
    '         or (p_job = ''other'' and f.employment is not null and f.employment not in' || chr(10) ||
    '             (''govt'', ''private'', ''daily_wage'', ''gulf'', ''farmer'', ''fishing'', ''business'', ''homemaker'', ''student'', ''retired'', ''no_job'')))' || chr(10));
  if position('p_job text' in d) = 0 or position('p_side = ''none''' in d) = 0 then
    raise exception 'voter_list did not look as expected';
  end if;
  drop function public.voter_list(uuid, uuid, uuid, text, text, integer, integer, integer, uuid, text, text, text, boolean, boolean, integer, integer, text);
  execute d;
end $do$;
revoke execute on function public.voter_list(uuid, uuid, uuid, text, text, integer, integer, integer, uuid, text, text, text, boolean, boolean, integer, integer, text, text, text, text) from public, anon;
grant execute on function public.voter_list(uuid, uuid, uuid, text, text, integer, integer, integer, uuid, text, text, text, boolean, boolean, integer, integer, text, text, text, text) to authenticated;
