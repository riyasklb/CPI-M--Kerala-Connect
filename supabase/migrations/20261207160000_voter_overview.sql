-- Voter overview: field-work progress across every booth a person can see.
-- The State office sees all booths; area admins see their own. Counts per
-- booth, field workers' activity, and the latest updates (names included,
-- so each read of that list is logged).

-- 1. Per booth totals (counts only) ----------------------------------------
create or replace function public.voter_overview()
returns table (
  part_id uuid, ac_number int, ac_name text, local_body_id uuid, local_body_name text,
  part_number int, station_name text,
  total bigint, men bigint, women bigint, first_time bigint, seniors bigint, households bigint,
  updated bigint, supporter bigint, leaning_us bigint, undecided bigint, leaning_away bigint, opposed bigint,
  abroad bigint, away bigint, shifted bigint, died bigint, duplicate bigint,
  transport bigint, home_vote bigint, correction bigint, follow_up bigint, with_phone bigint,
  last_update timestamptz
)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  select p.id, a.ac_number, a.name, lb.id, lb.name, p.part_number,
         coalesce(p.polling_station_name_en, p.polling_station_name_ml),
         count(*), count(*) filter (where v.gender = 'male'), count(*) filter (where v.gender = 'female'),
         count(*) filter (where v.age <= 21), count(*) filter (where v.age >= 60),
         count(distinct v.household_id), count(f.voter_id),
         count(*) filter (where f.leaning = 'supporter'), count(*) filter (where f.leaning = 'leaning_us'),
         count(*) filter (where f.leaning = 'undecided'), count(*) filter (where f.leaning = 'leaning_away'),
         count(*) filter (where f.leaning = 'opposed'),
         count(*) filter (where f.status = 'abroad'), count(*) filter (where f.status = 'away'),
         count(*) filter (where f.status = 'shifted'), count(*) filter (where f.status = 'died'),
         count(*) filter (where f.status = 'duplicate'),
         count(*) filter (where 'transport' = any (f.needs)), count(*) filter (where 'home_vote' = any (f.needs)),
         count(*) filter (where 'correction' = any (f.needs)), count(*) filter (where 'follow_up' = any (f.needs)),
         count(f.phone), max(f.updated_at)
  from public.voters v
  join public.ac_polling_parts p on p.id = v.ac_part_id
  join public.assembly_constituencies a on a.id = p.ac_id
  left join public.local_bodies lb on lb.id = p.local_body_id
  left join public.voter_field_notes f on f.voter_id = v.id
  where v.ac_part_id = any (private.voter_part_ids())
  group by p.id, a.ac_number, a.name, lb.id, lb.name
  order by a.ac_number, p.part_number;
end $$;

-- 2. Field workers: who updated how many --------------------------------
create or replace function public.voter_workers()
returns table (member_name text, updated bigint, today bigint, this_week bigint, booths bigint, last_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  select coalesce(m.full_name, 'Unknown'), count(*),
         count(*) filter (where f.updated_at >= date_trunc('day', now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata'),
         count(*) filter (where f.updated_at >= now() - interval '7 days'),
         count(distinct v.ac_part_id), max(f.updated_at)
  from public.voter_field_notes f
  join public.voters v on v.id = f.voter_id
  left join public.members m on m.user_id = f.updated_by
  where v.ac_part_id = any (private.voter_part_ids())
  group by f.updated_by, m.full_name
  order by count(*) desc;
end $$;

-- 3. Latest updates (names: logged) --------------------------------------
create or replace function public.voter_recent_updates(p_limit int default 30)
returns table (
  voter_id uuid, part_id uuid, part_number int, serial_no int, name_ml text, name_en text,
  age int, gender text, leaning text, status text, needs text[], updated_by_name text, updated_at timestamptz
)
language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  select v.id, v.ac_part_id, p.part_number, v.serial_no, v.name_ml, v.name_en, v.age, v.gender,
         f.leaning, f.status, f.needs, m.full_name, f.updated_at
  from public.voter_field_notes f
  join public.voters v on v.id = f.voter_id
  join public.ac_polling_parts p on p.id = v.ac_part_id
  left join public.members m on m.user_id = f.updated_by
  where v.ac_part_id = any (private.voter_part_ids())
  order by f.updated_at desc
  limit least(coalesce(p_limit, 30), 100);
  get diagnostics n = row_count;
  insert into public.voter_access_log (action, filters, row_count)
  values ('recent_updates', jsonb_build_object('limit', p_limit), n);
end $$;

revoke execute on function public.voter_overview(), public.voter_workers(), public.voter_recent_updates(int)
  from public, anon;
grant execute on function public.voter_overview(), public.voter_workers(), public.voter_recent_updates(int)
  to authenticated;
