-- Possible duplicates: a person says "same" or "different", and checked ones
-- leave the list. Suspicious votes: a reason and a note (a photo for anything
-- about the house), then suspected, checked on the ground, Form 7 filed,
-- removed from the roll, or cleared as a genuine vote. Every step is kept.
-- Nothing is deleted from the roll here, and leaning is never shown.

-- A voter across rolls: booth and voter ID (the serial where there is no ID).
create function private.voter_key(p_part uuid, p_epic text, p_serial int)
returns text
language sql immutable set search_path to ''
as $$ select p_part || ':' || coalesce(nullif(upper(trim(p_epic)), ''), '#' || p_serial) $$;

create table public.voter_duplicate_checks (
  id uuid primary key default gen_random_uuid(),
  keys text[] not null check (cardinality(keys) >= 1),
  verdict text not null check (verdict in ('same', 'different')),
  note text not null default '' check (char_length(note) <= 500),
  checked_by uuid default auth.uid() references auth.users (id),
  checked_at timestamptz not null default now(),
  undone_by uuid references auth.users (id),
  undone_at timestamptz
);
create index voter_duplicate_checks_keys_idx on public.voter_duplicate_checks using gin (keys) where undone_at is null;
create index voter_duplicate_checks_checked_by_idx on public.voter_duplicate_checks (checked_by);
create index voter_duplicate_checks_undone_by_idx on public.voter_duplicate_checks (undone_by);

create table public.voter_flags (
  id uuid primary key default gen_random_uuid(),
  ac_part_id uuid not null references public.ac_polling_parts (id) on delete cascade,
  epic text not null,
  -- As on the roll when reported, for when the entry is gone.
  serial_no int not null,
  name_ml text not null,
  branch_id text references public.units (id) on delete set null,
  reason text not null check (reason in ('duplicate', 'empty_house', 'not_a_home', 'no_such_house', 'not_seen', 'too_many', 'other')),
  stage text not null default 'suspected' check (stage in ('suspected', 'checked', 'filed', 'removed', 'cleared')),
  created_by uuid default auth.uid() references auth.users (id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index voter_flags_open_uq on public.voter_flags (ac_part_id, epic) where stage in ('suspected', 'checked', 'filed');
create index voter_flags_branch_idx on public.voter_flags (branch_id);
create index voter_flags_created_by_idx on public.voter_flags (created_by);

create table public.voter_flag_steps (
  id uuid primary key default gen_random_uuid(),
  flag_id uuid not null references public.voter_flags (id) on delete cascade,
  stage text not null,
  note text not null default '' check (char_length(note) <= 500),
  photo_path text,
  by_user uuid default auth.uid() references auth.users (id),
  at timestamptz not null default now()
);
create index voter_flag_steps_flag_idx on public.voter_flag_steps (flag_id);
create index voter_flag_steps_by_idx on public.voter_flag_steps (by_user);
create index voter_flag_steps_photo_idx on public.voter_flag_steps (photo_path) where photo_path is not null;

-- Read and written only through the functions below.
alter table public.voter_duplicate_checks enable row level security;
alter table public.voter_flags enable row level security;
alter table public.voter_flag_steps enable row level security;
revoke all on public.voter_duplicate_checks, public.voter_flags, public.voter_flag_steps from anon, authenticated;

-- Duplicates ----------------------------------------------------------------

-- The possible duplicates with what was decided. p_show: 'check' (default),
-- 'same' or 'different'.
create function public.voter_duplicate_list(p_local_body_id uuid default null, p_show text default 'check')
returns jsonb
language plpgsql security definer set search_path to ''
as $$
declare v_out jsonb;
begin
  with d as materialized (
    select * from public.voter_duplicates(p_local_body_id)
  ), g as (
    select d.group_no, min(d.reason) as reason, bool_and(d.same_house) as same_house,
           array_agg(private.voter_key(d.ac_part_id, d.epic, d.serial_no)) as keys,
           jsonb_agg(to_jsonb(d) - 'group_no' - 'reason' - 'same_house'
             || jsonb_build_object('flag', (select f.stage from public.voter_flags f
                  where f.ac_part_id = d.ac_part_id and f.epic = upper(trim(d.epic)) order by f.created_at desc limit 1))
             order by d.part_number, d.serial_no) as voters
    from d group by d.group_no
  ), c as (
    select g.*, k.id as check_id, k.verdict, k.note, k.checked_at, m.full_name as checked_by
    from g
    left join lateral (
      select * from public.voter_duplicate_checks k
      where k.undone_at is null and k.keys @> g.keys
      order by k.checked_at desc limit 1) k on true
    left join public.members m on m.user_id = k.checked_by
  )
  select jsonb_build_object(
    'to_check', count(*) filter (where c.verdict is null),
    'same', count(*) filter (where c.verdict = 'same'),
    'different', count(*) filter (where c.verdict = 'different'),
    'groups', coalesce(jsonb_agg(jsonb_build_object('group_no', c.group_no, 'reason', c.reason, 'same_house', c.same_house,
        'voters', c.voters, 'check_id', c.check_id, 'verdict', c.verdict, 'note', c.note,
        'checked_at', c.checked_at, 'checked_by', c.checked_by) order by c.group_no)
      filter (where coalesce(c.verdict, 'check') = coalesce(p_show, 'check')), '[]'::jsonb))
  into v_out from c;
  return v_out;
end $$;

-- p_remove: which entries are the extra ones; each starts as suspected.
create function public.voter_duplicate_check(p_voter_ids uuid[], p_verdict text, p_note text default '', p_remove uuid[] default '{}')
returns void
language plpgsql security definer set search_path to ''
as $$
declare
  v_remove uuid[] := coalesce(p_remove, '{}');
  v_kept text;
  v_id uuid;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if cardinality(array(select distinct unnest(p_voter_ids))) < 2 or p_verdict not in ('same', 'different') then
    raise exception 'Choose at least two entries.' using errcode = 'P0001';
  end if;
  if exists (select 1 from unnest(p_voter_ids) x where not private.voter_visible(x)) then
    raise exception 'You can only change records in your own area.' using errcode = '42501';
  end if;
  perform private.require_voter_change(p_voter_ids);
  if p_verdict = 'same' and (cardinality(v_remove) = 0 or not (v_remove <@ p_voter_ids) or v_remove @> p_voter_ids) then
    raise exception 'Choose which entry is the extra one, and keep one.' using errcode = 'P0001';
  end if;

  insert into public.voter_duplicate_checks (keys, verdict, note)
  select array_agg(distinct private.voter_key(v.ac_part_id, v.epic, v.serial_no)), p_verdict, left(trim(coalesce(p_note, '')), 500)
  from public.voters v where v.id = any (p_voter_ids);

  if p_verdict = 'same' then
    select 'Same person as booth ' || p.part_number || ', serial ' || v.serial_no into v_kept
    from public.voters v join public.ac_polling_parts p on p.id = v.ac_part_id
    where v.id = any (p_voter_ids) and not (v.id = any (v_remove)) order by p.part_number, v.serial_no limit 1;
    foreach v_id in array v_remove loop
      insert into public.voter_flags (ac_part_id, epic, serial_no, name_ml, branch_id, reason)
      select v.ac_part_id, upper(trim(v.epic)), v.serial_no, v.name_ml, v.branch_id, 'duplicate'
      from public.voters v where v.id = v_id and nullif(trim(v.epic), '') is not null
      on conflict (ac_part_id, epic) where stage in ('suspected', 'checked', 'filed') do nothing;
      insert into public.voter_flag_steps (flag_id, stage, note)
      select f.id, 'suspected', left(concat_ws('. ', v_kept, nullif(trim(coalesce(p_note, '')), '')), 500)
      from public.voters v join public.voter_flags f on f.ac_part_id = v.ac_part_id and f.epic = upper(trim(v.epic))
      where v.id = v_id and f.stage = 'suspected'
        and not exists (select 1 from public.voter_flag_steps s where s.flag_id = f.id);
    end loop;
  end if;
  insert into public.voter_access_log (action, filters, row_count)
  values ('duplicate_' || p_verdict, jsonb_build_object('voters', to_jsonb(p_voter_ids)), cardinality(p_voter_ids));
end $$;

-- "Check again": the group is back on the list. A report it started goes too,
-- unless someone has taken it further.
create function public.voter_duplicate_undo(p_check_id uuid)
returns void
language plpgsql security definer set search_path to ''
as $$
declare k public.voter_duplicate_checks; v_ids uuid[]; f record;
begin
  select * into k from public.voter_duplicate_checks where id = p_check_id and undone_at is null for update;
  if k.id is null then return; end if;
  select array_agg(v.id) into v_ids from public.voters v
  where v.ac_part_id in (select split_part(x, ':', 1)::uuid from unnest(k.keys) x)
    and private.voter_key(v.ac_part_id, v.epic, v.serial_no) = any (k.keys);
  if v_ids is null or exists (select 1 from unnest(v_ids) x where not private.voter_visible(x)) then
    raise exception 'You can only change records in your own area.' using errcode = '42501';
  end if;
  perform private.require_voter_change(v_ids);
  update public.voter_duplicate_checks set undone_at = now(), undone_by = auth.uid() where id = k.id;
  if k.verdict = 'same' then
    for f in update public.voter_flags x set stage = 'cleared', updated_at = now()
             where x.reason = 'duplicate' and x.stage = 'suspected' and x.created_at >= k.checked_at
               and x.ac_part_id || ':' || x.epic = any (k.keys) returning x.id
    loop
      insert into public.voter_flag_steps (flag_id, stage, note) values (f.id, 'cleared', 'To be checked again');
    end loop;
  end if;
end $$;

-- Suspicious votes ----------------------------------------------------------

create function private.flag_visible(p_flag uuid)
returns boolean
language sql stable security definer set search_path to ''
as $$
  select exists (
    select 1 from public.voter_flags f
    left join lateral (select v.branch_id from public.voters v where v.ac_part_id = f.ac_part_id and v.epic = f.epic limit 1) v on true
    where f.id = p_flag and (
      f.ac_part_id = any (array(select unnest(private.voter_full_part_ids())))
      or coalesce(v.branch_id, f.branch_id) = any (array(select unnest(private.voter_branch_ids())))
      or (coalesce(v.branch_id, f.branch_id) is null and f.ac_part_id = any (array(select unnest(private.voter_open_part_ids()))))))
$$;

create function private.flag_photo_ok(p_path text, p_part uuid)
returns boolean
language sql stable security definer set search_path to ''
as $$
  select exists (select 1 from storage.objects o where o.bucket_id = 'voter-evidence' and o.name = p_path
                   and o.owner_id = auth.uid()::text and split_part(p_path, '/', 1) = p_part::text)
$$;

-- One voter, or everyone on the roll in the same house.
create function public.voter_flag_add(p_voter_ids uuid[], p_reason text, p_note text, p_photo text default null)
returns integer
language plpgsql security definer set search_path to ''
as $$
declare
  v_note text := left(trim(coalesce(p_note, '')), 500);
  v public.voters;
  v_flag uuid;
  n int := 0;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if coalesce(cardinality(p_voter_ids), 0) = 0
     or exists (select 1 from unnest(p_voter_ids) x where not private.voter_visible(x)) then
    raise exception 'You can only change records in your own area.' using errcode = '42501';
  end if;
  perform private.require_voter_change(p_voter_ids);
  if (select count(distinct coalesce(x.household_id, x.id)) from public.voters x where x.id = any (p_voter_ids)) > 1 then
    raise exception 'Report one house at a time.' using errcode = 'P0001';
  end if;
  if char_length(v_note) < 5 then
    raise exception 'Write what you saw or heard.' using errcode = 'P0001';
  end if;
  if p_photo is not null and not private.flag_photo_ok(p_photo, (select x.ac_part_id from public.voters x where x.id = p_voter_ids[1])) then
    raise exception 'The photo was not saved. Add it again.' using errcode = 'P0001';
  end if;
  for v in select x.* from public.voters x where x.id = any (p_voter_ids) order by x.serial_no loop
    if nullif(trim(v.epic), '') is null then
      if cardinality(p_voter_ids) = 1 then
        raise exception 'This entry has no voter ID on the roll, so it cannot be followed.' using errcode = 'P0001';
      end if;
      continue;
    end if;
    v_flag := null;
    insert into public.voter_flags (ac_part_id, epic, serial_no, name_ml, branch_id, reason)
    values (v.ac_part_id, upper(trim(v.epic)), v.serial_no, v.name_ml, v.branch_id, p_reason)
    on conflict (ac_part_id, epic) where stage in ('suspected', 'checked', 'filed') do nothing
    returning id into v_flag;
    if v_flag is null then
      if cardinality(p_voter_ids) = 1 then
        raise exception 'This voter is already reported.' using errcode = 'P0001';
      end if;
      continue;
    end if;
    insert into public.voter_flag_steps (flag_id, stage, note, photo_path) values (v_flag, 'suspected', v_note, p_photo);
    n := n + 1;
  end loop;
  insert into public.voter_access_log (action, filters, row_count)
  values ('flag_add', jsonb_build_object('reason', p_reason, 'voters', to_jsonb(p_voter_ids)), n);
  return n;
end $$;

-- The next step: checked on the ground, Form 7 filed, removed, or cleared.
create function public.voter_flag_step(p_flag_id uuid, p_stage text, p_note text default '', p_photo text default null)
returns void
language plpgsql security definer set search_path to ''
as $$
declare
  f public.voter_flags;
  v public.voters;
  v_note text := left(trim(coalesce(p_note, '')), 500);
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  select * into f from public.voter_flags where id = p_flag_id for update;
  if f.id is null or not private.flag_visible(f.id) then
    raise exception 'You can only change records in your own area.' using errcode = '42501';
  end if;
  select * into v from public.voters x where x.ac_part_id = f.ac_part_id and x.epic = f.epic limit 1;
  if v.id is not null then
    perform private.require_voter_change(array[v.id]);
  elsif not (f.ac_part_id = any (private.voter_full_part_ids())
             or coalesce(f.branch_id = any (private.voter_branch_ids('{branch,local}')), false)) then
    raise exception 'You can only change records in your own area.' using errcode = '42501';
  end if;
  if not ((f.stage = 'suspected' and p_stage in ('checked', 'cleared'))
       or (f.stage = 'checked' and p_stage in ('filed', 'cleared'))
       or (f.stage = 'filed' and p_stage in ('removed', 'cleared'))) then
    raise exception 'Someone has already changed this. Open it again.' using errcode = 'P0001';
  end if;
  if p_stage in ('checked', 'cleared') and char_length(v_note) < 5 then
    raise exception 'Write what you saw or heard.' using errcode = 'P0001';
  end if;
  if p_photo is not null and not private.flag_photo_ok(p_photo, f.ac_part_id) then
    raise exception 'The photo was not saved. Add it again.' using errcode = 'P0001';
  end if;
  if p_stage = 'checked' and f.reason in ('empty_house', 'not_a_home', 'no_such_house') and p_photo is null
     and not exists (select 1 from public.voter_flag_steps s where s.flag_id = f.id and s.photo_path is not null) then
    raise exception 'Add a photo of the place first.' using errcode = 'P0001';
  end if;
  update public.voter_flags set stage = p_stage, branch_id = coalesce(v.branch_id, branch_id), updated_at = now() where id = f.id;
  insert into public.voter_flag_steps (flag_id, stage, note, photo_path) values (f.id, p_stage, v_note, p_photo);
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values ('flag_' || p_stage, f.ac_part_id, jsonb_build_object('flag', f.id), 1);
end $$;

create function public.voter_flag_list(p_local_body_id uuid default null, p_voter_id uuid default null)
returns jsonb
language plpgsql security definer set search_path to ''
as $$
declare v_out jsonb;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  select coalesce(jsonb_agg(x.j order by x.updated_at desc), '[]'::jsonb) into v_out
  from (
    select f.updated_at, jsonb_build_object(
      'id', f.id, 'reason', f.reason, 'stage', f.stage, 'part_id', f.ac_part_id, 'part_number', p.part_number,
      'epic', f.epic, 'serial', coalesce(v.serial_no, f.serial_no), 'name', coalesce(v.name_ml, f.name_ml),
      'age', v.age, 'gender', v.gender, 'house', v.house_raw, 'relation_name', v.relation_name_ml,
      'on_roll', v.id is not null, 'branch_name', u.name, 'updated_at', f.updated_at,
      'steps', (select jsonb_agg(jsonb_build_object('stage', s.stage, 'note', s.note, 'photo', s.photo_path, 'at', s.at,
                  'by', m.full_name) order by s.at)
                from public.voter_flag_steps s left join public.members m on m.user_id = s.by_user where s.flag_id = f.id)) as j
    from public.voter_flags f
    join public.ac_polling_parts p on p.id = f.ac_part_id
    left join lateral (select * from public.voters v where v.ac_part_id = f.ac_part_id and v.epic = f.epic
                       order by (v.serial_no = f.serial_no) desc limit 1) v on true
    left join public.units u on u.id = coalesce(v.branch_id, f.branch_id)
    where (p_local_body_id is null or p.local_body_id = p_local_body_id)
      and (p_voter_id is null or v.id = p_voter_id)
      and (f.ac_part_id = any (array(select unnest(private.voter_full_part_ids())))
        or coalesce(v.branch_id, f.branch_id) = any (array(select unnest(private.voter_branch_ids())))
        or (coalesce(v.branch_id, f.branch_id) is null and f.ac_part_id = any (array(select unnest(private.voter_open_part_ids())))))
    order by f.updated_at desc limit 500) x;
  insert into public.voter_access_log (action, local_body_id, row_count) values ('flags', p_local_body_id, jsonb_array_length(v_out));
  return v_out;
end $$;

-- A newer roll without the entry: it is removed, the goal is reached.
create function private.flags_after_import()
returns trigger
language plpgsql security definer set search_path to ''
as $$
declare f record;
begin
  for f in
    update public.voter_flags x set stage = 'removed', updated_at = now()
    from public.ac_polling_parts p join public.assembly_constituencies a on a.id = p.ac_id
    where a.ac_number = new.ac_number and p.part_number = new.part_number and x.ac_part_id = p.id
      and x.stage in ('suspected', 'checked', 'filed')
      and exists (select 1 from public.voters v where v.ac_part_id = p.id)
      and not exists (select 1 from public.voters v where v.ac_part_id = p.id and upper(trim(v.epic)) = x.epic)
    returning x.id
  loop
    insert into public.voter_flag_steps (flag_id, stage, note, by_user) values (f.id, 'removed', 'Not on the newer roll', null);
  end loop;
  return new;
end $$;
create trigger roll_import_jobs_flags after update of status on public.roll_import_jobs
  for each row when (new.status = 'done' and old.status is distinct from 'done') execute function private.flags_after_import();

-- Photos of the place: private, seen by those who can see the report.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('voter-evidence', 'voter-evidence', false, 5242880, '{image/jpeg,image/png,image/webp,image/heic}')
on conflict (id) do nothing;

create function private.can_see_evidence(p_path text)
returns boolean
language sql stable security definer set search_path to ''
as $$
  select exists (select 1 from public.voter_flag_steps s where s.photo_path = p_path and private.flag_visible(s.flag_id))
$$;

create policy "Voter workers add photos of suspicious votes" on storage.objects for insert to authenticated
  with check (bucket_id = 'voter-evidence'
    and (storage.foldername(name))[1] in (select x::text from unnest((select private.voter_part_ids())) x));
create policy "See photos of suspicious votes in my area" on storage.objects for select to authenticated
  using (bucket_id = 'voter-evidence' and (owner_id = (select auth.uid())::text or private.can_see_evidence(name)));

do $$
declare f text;
begin
  foreach f in array array['private.voter_key(uuid,text,integer)', 'private.flag_visible(uuid)', 'private.flag_photo_ok(text,uuid)',
                           'private.flags_after_import()', 'private.can_see_evidence(text)'] loop
    execute 'revoke all on function ' || f || ' from public';
  end loop;
  -- Used inside the photo rule, which runs as the person.
  grant execute on function private.can_see_evidence(text) to authenticated;
  foreach f in array array['public.voter_duplicate_list(uuid,text)', 'public.voter_duplicate_check(uuid[],text,text,uuid[])',
                           'public.voter_duplicate_undo(uuid)', 'public.voter_flag_add(uuid[],text,text,text)',
                           'public.voter_flag_step(uuid,text,text,text)', 'public.voter_flag_list(uuid,uuid)'] loop
    execute 'revoke all on function ' || f || ' from public, anon';
    execute 'grant execute on function ' || f || ' to authenticated, service_role';
  end loop;
end $$;
