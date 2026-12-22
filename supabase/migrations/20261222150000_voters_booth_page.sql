-- Voters step 5: the booth page and polling day.
--
-- * On polling day the booth team ticks who has voted. A tick is kept for
--   that day only (India time), so the next election starts clean.
-- * Who may tick: the same people who update voters (booth secretary for the
--   whole booth, branch secretary and voter admin for their branch).
-- * booth_poll lists the booth's voters in roll order for the booth team:
--   ours, can win or everyone; not voted or voted; with counts.

create table public.voter_polls (
  voter_id uuid not null references public.voters(id) on delete cascade,
  poll_day date not null default ((now() at time zone 'Asia/Kolkata')::date),
  voted_at timestamptz not null default now(),
  marked_by uuid references public.members(id),
  primary key (voter_id, poll_day)
);
create index voter_polls_day on public.voter_polls (poll_day);
alter table public.voter_polls enable row level security;
comment on table public.voter_polls is 'Polling-day ticks: who has voted, per day. Read and changed only through functions.';

create or replace function private.poll_today()
returns date
language sql stable set search_path = ''
as $$ select (now() at time zone 'Asia/Kolkata')::date $$;

create or replace function public.booth_poll(p_part uuid, p_show text default 'ours', p_voted boolean default false,
                                             p_search text default null, p_limit integer default 200, p_offset integer default 0)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_day date := private.poll_today();
  q text := nullif(private.ml_norm(p_search), '');
  lq text := case when p_search ~ '[A-Za-z]' then nullif(private.lat_key(p_search), '') end;
  v_full boolean := p_part = any (private.voter_full_part_ids());
  v_mine text[] := private.voter_branch_ids('{branch}');
  v_out jsonb;
  n int;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if not (p_part = any (private.voter_part_ids())) then
    raise exception 'You can only open booths in your own area.' using errcode = '42501';
  end if;
  if p_show not in ('ours', 'can_win', 'all') then p_show := 'ours'; end if;

  with seen as materialized (
    select v.id, v.serial_no, v.name_ml, v.name_en, v.house_no, v.house_name_ml, v.age, v.gender, v.branch_id,
           v.name_key, v.other_key, f.side, pl.voted_at,
           (v_full or coalesce(v.branch_id = any (v_mine), false)) as can_mark
    from public.voters v
    left join public.voter_field_notes f on f.voter_id = v.id
    left join public.voter_polls pl on pl.voter_id = v.id and pl.poll_day = v_day
    where v.ac_part_id = p_part
      and (v.ac_part_id = any (array(select unnest(private.voter_full_part_ids())))
        or v.branch_id = any (array(select unnest(private.voter_branch_ids())))
        or (v.branch_id is null and v.ac_part_id = any (array(select unnest(private.voter_open_part_ids())))))
  ), pick as (
    select s.* from seen s
    where (p_show = 'all' or s.side = p_show)
      and (p_voted is null or (s.voted_at is not null) = p_voted)
      and (q is null
           or (p_search ~ '^\s*\d+\s*$' and s.serial_no = trim(p_search)::int)
           or (p_search !~ '^\s*\d+\s*$' and (private.ml_norm(s.name_ml) like '%' || q || '%'
           or private.ml_norm(coalesce(s.house_name_ml, '')) like '%' || q || '%'
           or (lq is not null and (s.name_key like '%' || lq || '%' or s.other_key like '%' || lq || '%')))))
  )
  select jsonb_build_object(
    'day', v_day,
    'can_mark', exists (select 1 from seen where seen.can_mark),
    'counts', jsonb_build_object(
      'voters', (select count(*) from seen),
      'voted', (select count(*) from seen where voted_at is not null),
      'ours', (select count(*) from seen where side = 'ours'),
      'ours_voted', (select count(*) from seen where side = 'ours' and voted_at is not null),
      'can_win', (select count(*) from seen where side = 'can_win'),
      'can_win_voted', (select count(*) from seen where side = 'can_win' and voted_at is not null)),
    'total', (select count(*) from pick),
    'rows', coalesce((select jsonb_agg(jsonb_build_object(
               'id', x.id, 'serial_no', x.serial_no, 'name', x.name_ml, 'name_en', x.name_en,
               'house', coalesce(nullif(x.house_no, ''), '') || coalesce(' · ' || nullif(x.house_name_ml, ''), ''),
               'age', x.age, 'gender', x.gender, 'side', x.side, 'voted_at', x.voted_at, 'can_mark', x.can_mark)
             order by x.serial_no)
             from (select * from pick order by pick.serial_no
                   limit least(greatest(coalesce(p_limit, 200), 0), 500) offset greatest(coalesce(p_offset, 0), 0)) x), '[]'))
  into v_out;

  n := jsonb_array_length(v_out->'rows');
  if n > 0 then
    insert into public.voter_access_log (action, ac_part_id, filters, row_count)
    values ('booth_poll', p_part, jsonb_strip_nulls(jsonb_build_object('show', p_show, 'voted', p_voted,
            'search', p_search, 'offset', p_offset)), n);
  end if;
  return v_out;
end $$;

create or replace function public.voter_mark_voted(p_voter_id uuid, p_voted boolean default true)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  perform private.require_voter_change(array[p_voter_id]);
  if p_voted then
    insert into public.voter_polls (voter_id, poll_day, marked_by)
    values (p_voter_id, private.poll_today(), private.my_member_id())
    on conflict (voter_id, poll_day) do nothing;
  else
    delete from public.voter_polls where voter_id = p_voter_id and poll_day = private.poll_today();
  end if;
end $$;

revoke all on function private.poll_today() from public, anon, authenticated;
revoke all on function public.booth_poll(uuid, text, boolean, text, integer, integer), public.voter_mark_voted(uuid, boolean) from public, anon;
grant execute on function public.booth_poll(uuid, text, boolean, text, integer, integer), public.voter_mark_voted(uuid, boolean) to authenticated;
