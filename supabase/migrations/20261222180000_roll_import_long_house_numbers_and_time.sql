-- On live since 22 December 2026, on dev since 23 December 2026.
-- A house line can hold a very long number (14 digits on booth 172 of
-- constituency 133): it is not a house number and no longer stops the roll.
create or replace function private.house_num(t text)
 returns text
 language sql
 immutable parallel safe
 set search_path to ''
as $function$
  with x as (
    select substring(t from '(?<![0-9])([0-9]{1,9})[^/0-9]*/')::int as a,
           substring(t from '/\s*([0-9]{1,9})(?![0-9])')::int as b,
           substring(t from '(?<![0-9])([0-9]{1,9})(?![0-9])')::int as c
  )
  select nullif(case
    when t not like '%/%' then c
    when b is null then null
    when a is null or a <= 25 then b
    when b <= 25 then a
    else b end, 0)::text
  from x
$function$;

-- Loading one booth takes about a second, but can take longer while the
-- database tidies up after many booths.
alter function public.import_roll(uuid, jsonb) set statement_timeout = '60s';
notify pgrst, 'reload schema';
