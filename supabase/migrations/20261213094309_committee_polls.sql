-- Committee polls: a secretary can ask only the members of the committee
-- (everyone holding a seat on it) instead of every member below, and can
-- make it an open vote, where committee members see who voted for what.

alter table public.polls
  add column if not exists audience text not null default 'everyone'
    check (audience in ('everyone', 'committee')),
  add column if not exists open_vote boolean not null default false;
alter table public.polls drop constraint if exists polls_open_vote_committee_only;
alter table public.polls add constraint polls_open_vote_committee_only
  check (not open_vote or audience = 'committee');

-- Can I vote in this poll?
create or replace function private.can_vote_poll(p_unit text, p_audience text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case when p_audience = 'committee'
              then p_unit = any (private.my_seat_unit_ids())
              else p_unit = any (private.my_report_unit_ids()) end
$$;
revoke all on function private.can_vote_poll(text, text) from public, anon;
grant execute on function private.can_vote_poll(text, text) to authenticated;

drop policy if exists "Members see polls for their units" on public.polls;
create policy "Members see polls for their units"
  on public.polls for select to authenticated
  using ((select private.can_vote_poll(unit_id, audience))
         or unit_id = any ((select private.managed_unit_ids())::text[]));

create or replace function public.vote_poll(p_poll_id uuid, p_choice integer)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  p public.polls;
  me uuid := private.my_member_id();
begin
  if me is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  select * into p from public.polls where id = p_poll_id;
  if p.id is null or not private.can_vote_poll(p.unit_id, p.audience) then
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

drop function if exists public.my_polls();
create function public.my_polls()
returns table (id uuid, unit_id text, question text, options text[], closes_at timestamptz,
               is_open boolean, created_at timestamptz, can_vote boolean, can_manage boolean,
               my_choice integer, total integer, counts integer[], eligible integer,
               audience text, open_vote boolean, voters jsonb, created_by_name text)
language sql
stable
security definer
set search_path = ''
as $$
  with me as (
    select private.my_member_id() as mid,
           private.managed_unit_ids() as managed
  ),
  p as (
    select pl.*, (not pl.closed and pl.closes_at > now()) as open_now,
           private.can_vote_poll(pl.unit_id, pl.audience) as voter,
           pl.unit_id = any (me.managed) as manager,
           (select v.choice from public.poll_votes v where v.poll_id = pl.id and v.member_id = me.mid) as mine_choice
    from public.polls pl, me
    where private.can_vote_poll(pl.unit_id, pl.audience) or pl.unit_id = any (me.managed)
  ),
  q as (
    select p.*, (p.mine_choice is not null or not p.open_now or p.manager) as show_results from p
  )
  select q.id, q.unit_id, q.question, q.options, q.closes_at, q.open_now, q.created_at,
         q.voter and q.open_now, q.manager, q.mine_choice,
         case when q.show_results
              then (select count(*)::int from public.poll_votes v where v.poll_id = q.id) end,
         case when q.show_results
              then (select array_agg(coalesce(c.n, 0) order by o.i)
                    from generate_series(0, array_length(q.options, 1) - 1) o(i)
                    left join (select v.choice, count(*)::int n from public.poll_votes v
                               where v.poll_id = q.id group by v.choice) c on c.choice = o.i) end,
         case when q.manager or q.audience = 'committee'
              then case when q.audience = 'committee'
                        then (select count(distinct s.member_id)::int from public.seats s
                              join public.members m on m.id = s.member_id
                              where s.unit_id = q.unit_id and m.status = 'active')
                        else (select count(distinct m.id)::int from public.members m
                              where m.status = 'active'
                                and (exists (select 1 from public.units u
                                             where u.id = m.home_branch_id and q.unit_id = any (u.ancestors))
                                     or exists (select 1 from public.seats s join public.units u on u.id = s.unit_id
                                                where s.member_id = m.id and q.unit_id = any (u.ancestors)))) end end,
         q.audience, q.open_vote,
         case when q.open_vote and q.show_results
              then coalesce((select jsonb_agg(jsonb_build_object('name', m.full_name, 'choice', v.choice)
                                              order by v.choice, m.full_name)
                             from public.poll_votes v join public.members m on m.id = v.member_id
                             where v.poll_id = q.id), '[]'::jsonb) end,
         (select m.full_name from public.members m where m.id = q.created_by)
  from q
  order by q.open_now desc, q.created_at desc
  limit 300
$$;
revoke all on function public.my_polls() from public, anon;
grant execute on function public.my_polls() to authenticated;

-- Tell the committee when a committee poll starts.
create or replace function private.poll_notice()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_ids uuid[];
  v_unit text;
begin
  if new.audience <> 'committee' then return new; end if;
  select array_agg(distinct s.member_id) into v_ids
  from public.seats s join public.members m on m.id = s.member_id
  where s.unit_id = new.unit_id and m.status = 'active'
    and (new.created_by is null or s.member_id <> new.created_by);
  select name into v_unit from public.units where id = new.unit_id;
  if v_ids is not null then
    perform private.notify_push(jsonb_build_object(
      'type', 'direct', 'member_ids', to_jsonb(v_ids),
      'title', 'Committee poll · ' || v_unit,
      'body', new.question,
      'data', jsonb_build_object('type', 'poll', 'poll_id', new.id)));
  end if;
  return new;
end $$;

drop trigger if exists polls_notice on public.polls;
create trigger polls_notice after insert on public.polls
  for each row execute function private.poll_notice();
