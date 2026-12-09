-- House numbers with many voters on them, in the rolls the caller may see.
-- A big joint family is normal; many voters under several different house
-- names on one number is worth checking on the ground (wrong number, or
-- people who do not live there). Entries without a house number ("0/",
-- blank) are left out.

create or replace function public.voter_crowded_houses(p_local_body_id uuid default null, p_min int default 6)
returns table (
  ac_part_id uuid,
  part_number int,
  house_no text,
  voter_count int,
  name_count int,
  family_count int,
  house_names text[],
  voters jsonb
)
language plpgsql security definer set search_path = '' as $$
declare
  parts uuid[] := private.voter_part_ids();
  n int;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  with v as (
    select v.*, p.part_number as pn,
           lower(regexp_replace(coalesce(v.house_no, ''), '\s', '', 'g')) as hk,
           nullif(regexp_replace(private.ml_norm(regexp_replace(coalesce(v.house_name_ml, ''), '(ഹൗസ്|ഹൌസ്|house)', '', 'gi')), '\s', '', 'g'), '') as nk
    from public.voters v
    join public.ac_polling_parts p on p.id = v.ac_part_id
    where v.ac_part_id = any (parts)
      and (p_local_body_id is null or p.local_body_id = p_local_body_id)
  ),
  numbered as (
    select * from v
    where (case when hk like '%/%' then split_part(hk, '/', 2) else hk end) ~ '[0-9]'
  )
  select x.ac_part_id, x.pn, min(x.house_no), count(*)::int,
         count(distinct x.nk)::int,
         count(distinct x.household_id)::int,
         array_agg(distinct x.house_name_ml) filter (where x.house_name_ml is not null and x.house_name_ml <> ''),
         jsonb_agg(jsonb_build_object(
           'id', x.id, 'serial', x.serial_no, 'name_ml', x.name_ml, 'name_en', x.name_en,
           'relation_type', x.relation_type, 'relation_ml', x.relation_name_ml,
           'house_name_ml', x.house_name_ml, 'age', x.age, 'gender', x.gender, 'epic', x.epic
         ) order by x.serial_no)
  from numbered x
  group by x.ac_part_id, x.pn, x.hk
  having count(*) >= greatest(coalesce(p_min, 6), 2)
  order by count(*) desc, count(distinct x.nk) desc, x.pn, min(x.house_no);
  get diagnostics n = row_count;
  insert into public.voter_access_log (action, local_body_id, filters, row_count)
  values ('crowded_houses', p_local_body_id, jsonb_build_object('min', p_min), n);
end $$;

revoke all on function public.voter_crowded_houses(uuid, int) from public, anon;
grant execute on function public.voter_crowded_houses(uuid, int) to authenticated;
