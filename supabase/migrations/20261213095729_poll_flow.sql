-- Poll flow: secretaries see who on the committee hasn't voted, can send
-- them one reminder every 6 hours, and the committee is told the result
-- when a committee poll is closed.

alter table public.polls add column if not exists reminded_at timestamptz;

-- The app writes only these columns; who started it is set by the server.
revoke insert on public.polls from authenticated;
grant insert (unit_id, question, options, closes_at, audience, open_vote) on public.polls to authenticated;

-- A poll's winner: "Yes (7 of 12)", or a tie.
create or replace function private.poll_result_text(p_poll uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  with c as (
    select o.i, o.label, count(v.member_id)::int n
    from public.polls p
    cross join lateral unnest(p.options) with ordinality as o(label, i)
    left join public.poll_votes v on v.poll_id = p.id and v.choice = o.i - 1
    where p.id = p_poll
    group by o.i, o.label
  ), t as (select coalesce(sum(n), 0)::int total, max(n) top from c)
  select case
    when t.total = 0 then 'No votes'
    when (select count(*) from c where n = t.top) > 1 then 'Tie · ' || t.total || ' votes'
    else (select label from c where n = t.top) || ' · ' || t.top || ' of ' || t.total || ' votes'
  end
  from t
$$;
revoke all on function private.poll_result_text(uuid) from public, anon;

-- Committee members who haven't voted yet, for the secretaries running it.
create or replace function public.poll_pending(p_poll uuid)
returns table (member_id uuid, full_name text)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  p public.polls;
begin
  select * into p from public.polls where id = p_poll;
  if p.id is null or not (p.unit_id = any (private.managed_unit_ids())) then
    raise exception 'Only the secretaries running this poll see this.' using errcode = 'P0001';
  end if;
  if p.audience <> 'committee' then
    return;
  end if;
  return query
    select distinct m.id, m.full_name
    from public.seats s join public.members m on m.id = s.member_id
    where s.unit_id = p.unit_id and m.status = 'active'
      and not exists (select 1 from public.poll_votes v where v.poll_id = p.id and v.member_id = m.id)
    order by m.full_name;
end $$;

-- Remind those who haven't voted (committee polls; once every 6 hours).
create or replace function public.remind_poll(p_poll uuid)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  p public.polls;
  v_ids uuid[];
  v_unit text;
begin
  select * into p from public.polls where id = p_poll for update;
  if p.id is null or not (p.unit_id = any (private.managed_unit_ids())) then
    raise exception 'Only the secretaries running this poll can send reminders.' using errcode = 'P0001';
  end if;
  if p.closed or p.closes_at <= now() then
    raise exception 'This poll has closed.' using errcode = 'P0001';
  end if;
  if p.audience <> 'committee' then
    raise exception 'Reminders are for committee polls.' using errcode = 'P0001';
  end if;
  if p.reminded_at is not null and p.reminded_at > now() - interval '6 hours' then
    raise exception 'A reminder was sent less than 6 hours ago.' using errcode = 'P0001';
  end if;
  select array_agg(x.member_id) into v_ids from public.poll_pending(p_poll) x;
  if v_ids is null then
    return 0;
  end if;
  select name into v_unit from public.units where id = p.unit_id;
  perform private.notify_push(jsonb_build_object(
    'type', 'direct', 'member_ids', to_jsonb(v_ids),
    'title', 'Your vote is needed · ' || v_unit,
    'body', p.question,
    'data', jsonb_build_object('type', 'poll', 'poll_id', p.id)));
  update public.polls set reminded_at = now() where id = p.id;
  return cardinality(v_ids);
end $$;

-- When a committee poll is closed, tell the committee the result.
create or replace function private.poll_closed_notice()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_ids uuid[];
  v_unit text;
  v_me uuid := private.my_member_id();
begin
  if not (new.closed and not old.closed) or new.audience <> 'committee' then
    return new;
  end if;
  select array_agg(distinct s.member_id) into v_ids
  from public.seats s join public.members m on m.id = s.member_id
  where s.unit_id = new.unit_id and m.status = 'active' and (v_me is null or s.member_id <> v_me);
  select name into v_unit from public.units where id = new.unit_id;
  if v_ids is not null then
    perform private.notify_push(jsonb_build_object(
      'type', 'direct', 'member_ids', to_jsonb(v_ids),
      'title', 'Poll result · ' || v_unit,
      'body', new.question || ' — ' || private.poll_result_text(new.id),
      'data', jsonb_build_object('type', 'poll', 'poll_id', new.id)));
  end if;
  return new;
end $$;

drop trigger if exists polls_closed_notice on public.polls;
create trigger polls_closed_notice after update of closed on public.polls
  for each row execute function private.poll_closed_notice();

-- my_polls also says when the last reminder went out.
drop function if exists public.my_polls();
create function public.my_polls()
returns table (id uuid, unit_id text, question text, options text[], closes_at timestamptz,
               is_open boolean, created_at timestamptz, can_vote boolean, can_manage boolean,
               my_choice integer, total integer, counts integer[], eligible integer,
               audience text, open_vote boolean, voters jsonb, created_by_name text,
               reminded_at timestamptz)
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
         (select m.full_name from public.members m where m.id = q.created_by),
         case when q.manager then q.reminded_at end
  from q
  order by q.open_now desc, q.created_at desc
  limit 300
$$;

revoke all on function public.my_polls() from public, anon;
revoke all on function public.poll_pending(uuid) from public, anon;
revoke all on function public.remind_poll(uuid) from public, anon;
grant execute on function public.my_polls() to authenticated;
grant execute on function public.poll_pending(uuid) to authenticated;
grant execute on function public.remind_poll(uuid) to authenticated;
