-- The branch secretary and the branch's voter admins are told about events in
-- their families: a death at once; birthdays, weddings and turning 18 in one
-- message at 8 in the morning. A notification shows on a locked phone, so it
-- has no names: those are only inside the app (public.voter_life_events).

-- Who looks after a branch's voters.
create function private.branch_voter_people(p_branch text)
returns uuid[]
language sql stable security definer set search_path to ''
as $$
  select coalesce(array_agg(distinct m.id), '{}')
  from public.members m
  where m.status = 'active' and (
    exists (select 1 from public.seats s where s.member_id = m.id and s.unit_id = p_branch and s.role = 'secretary')
    or exists (select 1 from public.branch_voter_admins a
               where a.member_id = m.id and a.branch_id = p_branch and a.revoked_at is null))
$$;

-- The same day of the year; 29 February is kept on the 28th in other years.
create function private.same_day(p_date date, p_day date)
returns boolean
language sql immutable set search_path to ''
as $$
  select to_char(p_date, 'MMDD') = to_char(p_day, 'MMDD')
    or (to_char(p_date, 'MMDD') = '0229' and to_char(p_day, 'MMDD') = '0228'
        and to_char(p_day + 1, 'MMDD') = '0301')
$$;

-- Everything on the days asked for, for voters and for people not on the roll.
create function private.life_events(p_from date, p_to date)
returns table (kind text, on_date date, years int, voter_id uuid, person_id uuid, household_id uuid,
               ac_part_id uuid, branch_id text)
language sql stable security definer set search_path to ''
as $$
  with who as (
    select v.id as voter_id, null::uuid as person_id, v.household_id, v.ac_part_id, v.branch_id,
           f.born_on, f.wedding_on, f.status, f.status_on, f.updated_at, false as may_enrol
    from public.voter_field_notes f join public.voters v on v.id = f.voter_id
    where f.born_on is not null or f.wedding_on is not null or f.status = 'died'
    union all
    select null, x.id, x.household_id, h.ac_part_id,
           coalesce((select min(v.branch_id) from public.voters v where v.household_id = h.id), h.branch_id),
           x.born_on, x.wedding_on, x.status, x.status_on, x.updated_at,
           x.vote_place is distinct from 'elsewhere'
    from public.household_people x join public.households h on h.id = x.household_id
    where x.born_on is not null or x.wedding_on is not null or x.status = 'died'
  ), days as (
    select d::date as day from generate_series(p_from, p_to, interval '1 day') d
  ), here as (
    select * from who where status is null or status in ('abroad', 'away')
  )
  select case when h.may_enrol and extract(year from d.day) - extract(year from h.born_on) = 18 then 'turns18' else 'birthday' end,
         d.day, (extract(year from d.day) - extract(year from h.born_on))::int,
         h.voter_id, h.person_id, h.household_id, h.ac_part_id, h.branch_id
  from here h join days d on private.same_day(h.born_on, d.day) and d.day > h.born_on
  union all
  select case when h.wedding_on = d.day then 'wedding' else 'anniversary' end,
         d.day, (extract(year from d.day) - extract(year from h.wedding_on))::int,
         h.voter_id, h.person_id, h.household_id, h.ac_part_id, h.branch_id
  from here h join days d on private.same_day(h.wedding_on, d.day) and d.day >= h.wedding_on
  union all
  select 'death', coalesce(w.status_on, (w.updated_at at time zone 'Asia/Kolkata')::date), null,
         w.voter_id, w.person_id, w.household_id, w.ac_part_id, w.branch_id
  from who w
  where w.status = 'died'
    and coalesce(w.status_on, (w.updated_at at time zone 'Asia/Kolkata')::date) between p_from and p_to
$$;

-- A death, told at once to the others who look after the branch. Not for one
-- from long ago noted during a survey, and not when a newer roll is loaded.
create function private.death_notice()
returns trigger
language plpgsql security definer set search_path to ''
as $$
declare
  v_branch text;
  v_to uuid[];
begin
  if new.status is distinct from 'died' or auth.uid() is null then return new; end if;
  if tg_op = 'UPDATE' and old.status is not distinct from 'died' then return new; end if;
  if new.status_on < (now() at time zone 'Asia/Kolkata')::date - 30 then return new; end if;
  if tg_table_name = 'voter_field_notes' then
    select v.branch_id into v_branch from public.voters v where v.id = new.voter_id;
  else
    select coalesce((select min(v.branch_id) from public.voters v where v.household_id = h.id), h.branch_id)
    into v_branch from public.households h where h.id = new.household_id;
  end if;
  v_to := array_remove(private.branch_voter_people(v_branch), private.my_member_id());
  if cardinality(v_to) > 0 then
    perform private.notify_push(jsonb_build_object(
      'type', 'direct', 'member_ids', to_jsonb(v_to),
      'title', 'A death in ' || (select u.name from public.units u where u.id = v_branch),
      'body', 'Open the app to see the family.',
      'data', jsonb_build_object('type', 'voter_events')));
  end if;
  return new;
end $$;

create trigger voter_field_notes_death after insert or update of status on public.voter_field_notes
  for each row execute function private.death_notice();
create trigger household_people_death after insert or update of status on public.household_people
  for each row execute function private.death_notice();

-- 8 in the morning: one message a person, over all their branches.
create function private.family_events_digest()
returns integer
language plpgsql security definer set search_path to ''
as $$
declare
  v_today date := (now() at time zone 'Asia/Kolkata')::date;
  r record;
  n int := 0;
begin
  for r in
    with e as materialized (
      select kind, branch_id from private.life_events(v_today, v_today)
      where kind in ('birthday', 'turns18', 'wedding') and branch_id is not null
    ), b as (
      select branch_id, private.branch_voter_people(branch_id) as people from (select distinct branch_id from e) x
    ), m as (
      select p.member_id, count(*) filter (where e.kind = 'birthday') as births,
             count(*) filter (where e.kind = 'wedding') as weddings,
             count(*) filter (where e.kind = 'turns18') as turns
      from e join b using (branch_id) cross join lateral unnest(b.people) p(member_id)
      group by p.member_id
    )
    select births, weddings, turns, array_agg(member_id) as ids from m group by births, weddings, turns
  loop
    perform private.notify_push(jsonb_build_object(
      'type', 'direct', 'member_ids', to_jsonb(r.ids),
      'title', 'Today in your families',
      'body', concat_ws(' · ',
        case when r.births = 1 then '1 birthday' when r.births > 1 then r.births || ' birthdays' end,
        case when r.weddings = 1 then '1 wedding' when r.weddings > 1 then r.weddings || ' weddings' end,
        case when r.turns > 0 then r.turns || ' turning 18' end),
      'data', jsonb_build_object('type', 'voter_events')));
    n := n + cardinality(r.ids);
  end loop;
  return n;
end $$;

revoke all on function private.branch_voter_people(text) from public;
revoke all on function private.same_day(date, date) from public;
revoke all on function private.life_events(date, date) from public;
revoke all on function private.death_notice() from public;
revoke all on function private.family_events_digest() from public;

-- The page in the app: the next 7 days, turning 18 in the next 30, and deaths
-- of the last 14, for the families this person may see.
create function public.voter_life_events()
returns table (kind text, on_date date, years int, name text, phone text, off_roll boolean,
               household_id uuid, household_label text, part_id uuid, part_number int, branch_name text)
language plpgsql security definer set search_path to ''
as $$
declare
  v_today date := (now() at time zone 'Asia/Kolkata')::date;
  n int;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  select e.kind, e.on_date, e.years, coalesce(v.name_ml, x.name), coalesce(f.phone, x.phone), e.person_id is not null,
         e.household_id, h.label_ml, e.ac_part_id, p.part_number, u.name
  from private.life_events(v_today - 14, v_today + 30) e
  join public.ac_polling_parts p on p.id = e.ac_part_id
  left join public.households h on h.id = e.household_id
  left join public.units u on u.id = e.branch_id
  left join public.voters v on v.id = e.voter_id
  left join public.voter_field_notes f on f.voter_id = e.voter_id
  left join public.household_people x on x.id = e.person_id
  where (e.ac_part_id = any (array(select unnest(private.voter_full_part_ids())))
      or e.branch_id = any (array(select unnest(private.voter_branch_ids())))
      or (e.branch_id is null and e.ac_part_id = any (array(select unnest(private.voter_open_part_ids())))))
    and case e.kind when 'death' then e.on_date <= v_today
                    when 'turns18' then e.on_date >= v_today
                    else e.on_date between v_today and v_today + 7 end
  order by e.on_date, e.kind, p.part_number
  limit 300;
  get diagnostics n = row_count;
  insert into public.voter_access_log (action, row_count) values ('life_events', n);
end $$;
revoke all on function public.voter_life_events() from public, anon;
grant execute on function public.voter_life_events() to authenticated, service_role;

-- 02:30 UTC is 8:00 in Kerala.
select cron.schedule('family-events-morning', '30 2 * * *', 'select private.family_events_digest()');
