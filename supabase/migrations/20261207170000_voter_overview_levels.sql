-- Voter overview by level: state → district → constituency → local body →
-- ward / booth. Booth rows carry their district and constituency so the app
-- can total them at any level; wards come from voters tagged with a ward
-- (SEC ward rolls) plus the booths linked to each ward.

drop function if exists public.voter_overview();

create function public.voter_overview()
returns table (
  part_id uuid, district_id uuid, district_name text, ac_id uuid, ac_number int, ac_name text,
  local_body_id uuid, local_body_name text, part_number int, station_name text,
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
  select p.id, d.id, d.name, a.id, a.ac_number, a.name, lb.id, lb.name, p.part_number,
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
  left join public.districts d on d.id = a.district_id
  left join public.local_bodies lb on lb.id = p.local_body_id
  left join public.voter_field_notes f on f.voter_id = v.id
  where v.ac_part_id = any (private.voter_part_ids())
  group by p.id, d.id, d.name, a.id, a.ac_number, a.name, lb.id, lb.name
  order by a.ac_number, p.part_number;
end $$;

create or replace function public.voter_overview_wards()
returns table (
  ward_id uuid, local_body_id uuid, ward_number int, ward_name text, ward_name_ml text,
  total bigint, updated bigint, with_us bigint, undecided bigint, against bigint,
  linked_booths jsonb
)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  select w.id, w.local_body_id, w.ward_number, w.ward_name, w.ward_name_ml,
         (select count(*) from public.voters v where v.ward_id = w.id),
         (select count(*) from public.voters v join public.voter_field_notes f on f.voter_id = v.id where v.ward_id = w.id),
         (select count(*) from public.voters v join public.voter_field_notes f on f.voter_id = v.id
            where v.ward_id = w.id and f.leaning in ('supporter', 'leaning_us')),
         (select count(*) from public.voters v join public.voter_field_notes f on f.voter_id = v.id
            where v.ward_id = w.id and f.leaning = 'undecided'),
         (select count(*) from public.voters v join public.voter_field_notes f on f.voter_id = v.id
            where v.ward_id = w.id and f.leaning in ('leaning_away', 'opposed')),
         coalesce((select jsonb_agg(jsonb_build_object('part_id', p.id, 'part_number', p.part_number,
                                                       'status', m.status) order by p.part_number)
                   from public.ward_polling_station_mappings m
                   join public.ac_polling_parts p on p.id = m.ac_part_id
                   where m.ward_id = w.id and m.status <> 'rejected'), '[]'::jsonb)
  from public.wards w
  where w.is_current
    and (private.is_state_office()
         or w.local_body_id = any (private.geo_local_body_ids(false))
         or exists (select 1 from public.local_body_constituencies l
                    where l.local_body_id = w.local_body_id and l.ac_id = any (private.geo_ac_ids(false))))
  order by w.local_body_id, w.ward_number;
end $$;

revoke execute on function public.voter_overview(), public.voter_overview_wards() from public, anon;
grant execute on function public.voter_overview(), public.voter_overview_wards() to authenticated;

-- Field workers: one row per worker and booth, so the app can total them
-- for any area.
drop function if exists public.voter_workers();

create function public.voter_workers()
returns table (member_name text, part_id uuid, updated bigint, today bigint, this_week bigint, last_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  select coalesce(m.full_name, 'Unknown'), v.ac_part_id, count(*),
         count(*) filter (where f.updated_at >= date_trunc('day', now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata'),
         count(*) filter (where f.updated_at >= now() - interval '7 days'),
         max(f.updated_at)
  from public.voter_field_notes f
  join public.voters v on v.id = f.voter_id
  left join public.members m on m.user_id = f.updated_by
  where v.ac_part_id = any (private.voter_part_ids())
  group by f.updated_by, m.full_name, v.ac_part_id;
end $$;

revoke execute on function public.voter_workers() from public, anon;
grant execute on function public.voter_workers() to authenticated;
