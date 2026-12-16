-- State, district and area pages: who is not on the voters list yet, who turns
-- 18, how many children, who died or moved but is still on it. Numbers only;
-- names stay on the family page.

create function private.off_roll_people()
returns table (ac_part_id uuid, branch_id text, adult boolean, turns18 boolean, child boolean, elsewhere boolean)
language sql stable security definer set search_path to ''
as $$
  with x as (
    select h.ac_part_id,
           coalesce((select min(v.branch_id) from public.voters v where v.household_id = h.id), h.branch_id) as branch_id,
           p.born_on, p.born_year, p.vote_place = 'elsewhere' or p.epic is not null as enrolled,
           (now() at time zone 'Asia/Kolkata')::date as today
    from public.household_people p join public.households h on h.id = p.household_id
    where p.status is null or p.status in ('abroad', 'away')
  ), y as (
    select x.ac_part_id, x.branch_id, coalesce(x.enrolled, false) as enrolled,
           -- Only the year known: 18 is counted from that year on.
           case when x.born_on is not null then x.born_on > (x.today - interval '18 years')::date
                else extract(year from x.today)::int - x.born_year < 18 end as minor,
           case when x.born_on is not null then x.born_on <= (x.today - interval '17 years')::date
                else extract(year from x.today)::int - x.born_year >= 17 end as from17
    from x
  )
  select y.ac_part_id, y.branch_id,
         not coalesce(y.minor, false) and not y.enrolled,
         coalesce(y.minor and y.from17, false) and not y.enrolled,
         coalesce(y.minor, false),
         not coalesce(y.minor, false) and y.enrolled
  from y
$$;
revoke all on function private.off_roll_people() from public, anon, authenticated;

create function public.voter_off_roll_counts()
returns table (part_id uuid, adults bigint, turning18 bigint, children bigint, elsewhere bigint)
language plpgsql stable security definer set search_path to ''
as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  select o.ac_part_id, count(*) filter (where o.adult), count(*) filter (where o.turns18),
         count(*) filter (where o.child), count(*) filter (where o.elsewhere)
  from private.off_roll_people() o
  where o.ac_part_id = any (array(select unnest(private.voter_full_part_ids())))
     or o.branch_id = any (array(select unnest(private.voter_branch_ids())))
     or (o.branch_id is null and o.ac_part_id = any (array(select unnest(private.voter_open_part_ids()))))
  group by o.ac_part_id;
end $$;
revoke all on function public.voter_off_roll_counts() from public, anon;
grant execute on function public.voter_off_roll_counts() to authenticated, service_role;

-- Two groups asked for as one: moved away for good, and away for now.
do $$
declare
  d text := pg_get_functiondef((select oid from pg_proc where proname = 'voter_list' and pronamespace = 'public'::regnamespace));
  a text := '(p_status = ''none'' and f.status is null) or f.status = p_status)';
begin
  if strpos(d, a) = 0 then raise exception 'voter_list is not as expected.'; end if;
  execute replace(d, a, '(p_status = ''none'' and f.status is null) or f.status = p_status
         or (p_status = ''moved'' and f.status in (''shifted'', ''married''))
         or (p_status = ''not_here'' and f.status in (''abroad'', ''away'')))');
end $$;

-- The committee tree shows the same groups.
do $$
declare
  d text := pg_get_functiondef('public.voter_tree(text)'::regprocedure);
  step record;
begin
  for step in select * from (values
    ('as gone,
', 'as gone,
           count(*) filter (where f.status = ''died'') as died,
           count(*) filter (where f.status in (''shifted'', ''married'')) as moved,
'),
    ('  ), totals as (
', '  ), off_roll as materialized (
    select o.branch_id as branch, count(*) filter (where o.adult) as adults,
           count(*) filter (where o.turns18) as turning18, count(*) filter (where o.child) as children
    from private.off_roll_people() o where o.branch_id in (select branch from under)
    group by o.branch_id
  ), totals as (
'),
    ('sum(p.gone) as gone,', 'sum(p.gone) as gone, sum(p.died) as died, sum(p.moved) as moved,
           sum(o.adults) as adults, sum(o.turning18) as turning18, sum(o.children) as children,'),
    ('left join per_branch p on p.branch = u.branch
', 'left join per_branch p on p.branch = u.branch left join off_roll o on o.branch = u.branch
'),
    ('''gone'', coalesce(t.gone, 0),', '''gone'', coalesce(t.gone, 0),
      ''died'', coalesce(t.died, 0), ''moved'', coalesce(t.moved, 0), ''not_on_list'', coalesce(t.adults, 0),
      ''turning18'', coalesce(t.turning18, 0), ''children'', coalesce(t.children, 0),')
  ) v(find, put) loop
    if (length(d) - length(replace(d, step.find, ''))) / length(step.find) <> 1 then
      raise exception 'voter_tree is not as expected: %', step.find;
    end if;
    d := replace(d, step.find, step.put);
  end loop;
  execute d;
end $$;
