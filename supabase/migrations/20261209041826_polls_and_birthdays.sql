-- ============================================================ Quick polls
-- A secretary asks a question with 2-6 choices; it goes to every member of
-- that committee and the units below it. One vote each, changeable while
-- the poll is open. Votes are secret: only totals are ever returned, and
-- only to people who have voted, once it has closed, or to the secretaries
-- running that committee or above it.

create table public.polls (
  id uuid primary key default gen_random_uuid(),
  unit_id text not null references public.units (id) on delete cascade,
  question text not null check (length(trim(question)) between 3 and 300),
  options text[] not null check (array_length(options, 1) between 2 and 6),
  closes_at timestamptz not null,
  closed boolean not null default false,
  created_by uuid references public.members (id) on delete set null
    default private.my_member_id(),
  created_at timestamptz not null default now()
);
create index polls_unit_id_idx on public.polls (unit_id, created_at desc);
create index polls_created_by_idx on public.polls (created_by);

create table public.poll_votes (
  poll_id uuid not null references public.polls (id) on delete cascade,
  member_id uuid not null references public.members (id) on delete cascade,
  choice int not null check (choice >= 0),
  voted_at timestamptz not null default now(),
  primary key (poll_id, member_id)
);
create index poll_votes_member_id_idx on public.poll_votes (member_id);

alter table public.polls enable row level security;
alter table public.poll_votes enable row level security;

create policy "Members see polls for their units" on public.polls
  for select to authenticated
  using (unit_id = any ((select private.my_report_unit_ids())::text[])
         or unit_id = any ((select private.managed_unit_ids())::text[]));
create policy "Secretaries start polls" on public.polls
  for insert to authenticated
  with check (unit_id = any ((select private.my_secretary_unit_ids())::text[])
              and closes_at > now() and not closed);
create policy "Secretaries close polls" on public.polls
  for update to authenticated
  using (unit_id = any ((select private.managed_unit_ids())::text[]))
  with check (unit_id = any ((select private.managed_unit_ids())::text[]));

grant select, insert on public.polls to authenticated;
grant update (closed, closes_at) on public.polls to authenticated;
-- poll_votes: no direct access; vote_poll and my_polls below do the work.

create function public.vote_poll(p_poll_id uuid, p_choice int)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  p public.polls;
  me uuid := private.my_member_id();
begin
  if me is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  select * into p from public.polls where id = p_poll_id;
  if p.id is null or not (p.unit_id = any (private.my_report_unit_ids())) then
    raise exception 'This poll is not for you.' using errcode = '42501';
  end if;
  if p.closed or p.closes_at <= now() then
    raise exception 'This poll has closed.' using errcode = 'P0001';
  end if;
  if p_choice is null or p_choice < 0 or p_choice >= array_length(p.options, 1) then
    raise exception 'Choose one of the answers.' using errcode = '22023';
  end if;
  insert into public.poll_votes (poll_id, member_id, choice)
  values (p_poll_id, me, p_choice)
  on conflict (poll_id, member_id) do update set choice = excluded.choice, voted_at = now();
end $$;

-- Polls the caller can see, newest first, with their own vote and (when
-- allowed) the totals per choice.
create function public.my_polls()
returns table (
  id uuid, unit_id text, question text, options text[], closes_at timestamptz,
  is_open boolean, created_at timestamptz, can_vote boolean, can_manage boolean,
  my_choice int, total int, counts int[], eligible int
)
language sql stable security definer set search_path = '' as $$
  with me as (
    select private.my_member_id() as mid,
           private.my_report_unit_ids() as mine,
           private.managed_unit_ids() as managed
  ),
  p as (
    select pl.*, (not pl.closed and pl.closes_at > now()) as open_now,
           pl.unit_id = any (me.mine) as voter,
           pl.unit_id = any (me.managed) as manager,
           (select v.choice from public.poll_votes v where v.poll_id = pl.id and v.member_id = me.mid) as mine_choice
    from public.polls pl, me
    where pl.unit_id = any (me.mine) or pl.unit_id = any (me.managed)
  )
  select p.id, p.unit_id, p.question, p.options, p.closes_at, p.open_now, p.created_at,
         p.voter and p.open_now, p.manager, p.mine_choice,
         case when p.mine_choice is not null or not p.open_now or p.manager
              then (select count(*)::int from public.poll_votes v where v.poll_id = p.id) end,
         case when p.mine_choice is not null or not p.open_now or p.manager
              then (select array_agg(coalesce(c.n, 0) order by o.i)
                    from generate_series(0, array_length(p.options, 1) - 1) o(i)
                    left join (select v.choice, count(*)::int n from public.poll_votes v
                               where v.poll_id = p.id group by v.choice) c on c.choice = o.i) end,
         case when p.manager
              then (select count(*)::int from public.members m
                    join public.units u on u.id = m.home_branch_id
                    where p.unit_id = any (u.ancestors) and m.status = 'active') end
  from p
  order by p.open_now desc, p.created_at desc
  limit 200
$$;

revoke all on function public.vote_poll(uuid, int) from public, anon;
revoke all on function public.my_polls() from public, anon;
grant execute on function public.vote_poll(uuid, int) to authenticated;
grant execute on function public.my_polls() to authenticated;

-- ============================================================= Birthdays

alter table public.members add column birth_date date
  check (birth_date is null or birth_date between date '1900-01-01' and current_date);

-- A member sets (or clears) their own birthday.
create function public.set_my_birth_date(p_date date)
returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if p_date is not null and p_date > current_date - interval '15 years' then
    raise exception 'Check the date of birth.' using errcode = '22023';
  end if;
  update public.members set birth_date = p_date where user_id = auth.uid();
end $$;

-- Birthdays in the next p_days days (0 = today) among members the caller
-- can see: their own branch, or everything under the committees they sit
-- on. Only day and month are shown, with the age they turn.
create function public.upcoming_birthdays(p_days int default 7)
returns table (member_id uuid, full_name text, unit_id text, birth_day date, days_away int, turns int, is_me boolean)
language sql stable security definer set search_path = '' as $$
  with m as (
    select mb.id, mb.full_name, mb.home_branch_id, mb.birth_date, mb.user_id,
           make_date(extract(year from current_date)::int, extract(month from mb.birth_date)::int,
                     least(extract(day from mb.birth_date)::int,
                           case when extract(month from mb.birth_date) = 2
                                 and not (extract(year from current_date)::int % 4 = 0
                                          and (extract(year from current_date)::int % 100 <> 0
                                               or extract(year from current_date)::int % 400 = 0))
                                then 28 else 31 end)) as this_year
    from public.members mb
    where mb.birth_date is not null and mb.status = 'active'
      and (mb.home_branch_id = any (private.visible_unit_ids()) or mb.user_id = auth.uid())
  ),
  n as (
    select m.*, case when m.this_year < current_date then (m.this_year + interval '1 year')::date
                     else m.this_year end as next_day
    from m
  )
  select n.id, n.full_name, n.home_branch_id, n.next_day, (n.next_day - current_date)::int,
         (extract(year from n.next_day) - extract(year from n.birth_date))::int,
         n.user_id = auth.uid()
  from n
  where n.next_day - current_date between 0 and greatest(least(coalesce(p_days, 7), 60), 0)
  order by n.next_day, n.full_name
  limit 300
$$;

revoke all on function public.set_my_birth_date(date) from public, anon;
revoke all on function public.upcoming_birthdays(int) from public, anon;
grant execute on function public.set_my_birth_date(date) to authenticated;
grant execute on function public.upcoming_birthdays(int) to authenticated;

-- Sample birthdays for the sample members only (is_demo), so the list has
-- something to show. Real members add their own in Profile.
update public.members
set birth_date = date '1950-01-01'
  + ((('x' || substr(md5(id::text), 1, 8))::bit(32)::int & 2147483647) % 18250)
where is_demo and birth_date is null;
