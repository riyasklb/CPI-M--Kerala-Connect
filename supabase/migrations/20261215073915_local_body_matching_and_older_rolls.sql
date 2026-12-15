create extension if not exists fuzzystrmatch with schema extensions;

-- A corporation, or a town split between constituencies, is linked to each of
-- them. Someone who looks after one constituency must not see, or give access
-- to, the part of the town that lies in another one.
alter table public.local_body_constituencies
  add column if not exists part_only boolean not null default false;
comment on column public.local_body_constituencies.part_only is
  'True when only a part of the local body is in this constituency. Such a link shows where the body is; it gives no access.';

do $$
declare
  pair text[];
  src text;
begin
  foreach pair slice 1 in array array[
    ['private.geo_local_body_ids(boolean)',
     'where lbc.ac_id = any (private.geo_ac_ids(p_verify))',
     'where lbc.ac_id = any (private.geo_ac_ids(p_verify)) and not lbc.part_only'],
    ['private.place_covers(text,uuid,uuid,uuid,text,uuid)',
     'where x.local_body_id = t_id and x.ac_id = g_ac)',
     'where x.local_body_id = t_id and x.ac_id = g_ac and not x.part_only)'],
    ['public.my_manageable_places(text)',
     'where x.local_body_id = lb.id and x.ac_id = m.ac_id)',
     'where x.local_body_id = lb.id and x.ac_id = m.ac_id and not x.part_only)'],
    ['public.voter_overview_wards()',
     'where l.local_body_id = w.local_body_id and l.ac_id = any (private.geo_ac_ids(false))',
     'where l.local_body_id = w.local_body_id and not l.part_only and l.ac_id = any (private.geo_ac_ids(false))'],
    ['public.place_access(text,uuid)',
     'from public.local_body_constituencies lbc where lbc.local_body_id = p_place_id;',
     'from public.local_body_constituencies lbc where lbc.local_body_id = p_place_id and not lbc.part_only;'],
    ['public.place_access(text,uuid)',
     'where lbc.local_body_id = g.local_body_id and lbc.ac_id = p_place_id)',
     'where lbc.local_body_id = g.local_body_id and lbc.ac_id = p_place_id and not lbc.part_only)']]
  loop
    src := pg_get_functiondef(pair[1]::regprocedure);
    if (length(src) - length(replace(src, pair[2], ''))) / length(pair[2]) <> 1 then
      raise exception '% is not as expected; nothing changed.', pair[1];
    end if;
    execute replace(src, pair[2], pair[3]);
  end loop;
end $$;

-- How a place name sounds, without "grama panchayat", "municipality" and so on.
create or replace function private.place_key(t text)
returns text language sql immutable parallel safe set search_path to ''
as $function$
  select private.lat_key(private.ml_latin(trim(regexp_replace(private.ml_norm(t),
    '\s*(ഗ്രാമ\s*പഞ്ചായത്ത്|പഞ്ചായത്ത്|മുനിസിപ്പാലിറ്റി|മുനിസിപ്പൽ കോർപ്പറേഷൻ|കോർപ്പറേഷൻ|നഗരസഭ)\s*$', ''))))
$function$;

-- The local body of a booth, from what its roll prints. Looks only inside the
-- roll's own constituency, so a letter read wrongly still finds the place.
-- Returns null rather than a guess when it is not clear.
create or replace function private.match_local_body(p_ac uuid, p_panchayat text, p_town text, p_unclear boolean default false)
returns uuid language plpgsql stable security definer set search_path to ''
as $function$
declare
  blank boolean := nullif(trim(p_panchayat), '') is null;
  k text;
  found uuid;
  ids uuid[];
begin
  if blank and coalesce(p_unclear, false) then return null; end if;
  if blank then
    -- City and town booths have no panchayat printed.
    select array_agg(lb.id) into ids
    from public.local_body_constituencies x join public.local_bodies lb on lb.id = x.local_body_id
    where x.ac_id = p_ac and lb.body_type in ('Corporation', 'Municipality');
    if cardinality(ids) = 1 then return ids[1]; end if;
    if ids is null or nullif(trim(p_town), '') is null then return null; end if;
    k := private.place_key(p_town);
  else
    select array_agg(x.local_body_id) into ids from public.local_body_constituencies x where x.ac_id = p_ac;
    k := private.place_key(p_panchayat);
  end if;
  if char_length(k) < 3 then return null; end if;
  with d as (
    select lb.id, extensions.levenshtein(left(k, 200), left(private.place_key(lb.name_ml), 200)) as far
    from public.local_bodies lb where lb.id = any (ids) and lb.name_ml is not null
  ), r as (select d.id, d.far, lead(d.far) over (order by d.far) as next_far, row_number() over (order by d.far) as n from d)
  select r.id into found from r
  where r.n = 1 and r.far <= case when char_length(k) >= 10 then 2 when char_length(k) >= 5 then 1 else 0 end
    and (r.next_far is null or r.next_far > r.far);
  if found is null and not blank then
    -- The same name elsewhere in the district, when there is only one.
    select (array_agg(lb.id))[1] into found
    from public.local_bodies lb join public.assembly_constituencies a on a.id = p_ac and a.district_id = lb.district_id
    where private.place_key(lb.name_ml) = k having count(*) = 1;
  end if;
  return found;
end $function$;
revoke all on function private.match_local_body(uuid, text, text, boolean) from public, anon, authenticated;

do $$
declare
  src text := pg_get_functiondef('public.import_roll(uuid,jsonb)'::regprocedure);
  pair text[];
begin
  foreach pair slice 1 in array array[
    [$a$  select id into lb_id from public.local_bodies
  where private.ml_norm(name_ml) = private.ml_norm(c ->> 'panchayat_ml')
  order by (district_id = ac_row.district_id) desc limit 1;
  -- Nothing printed (and not just unreadable): a city or town booth.
  if lb_id is null and nullif(trim(c ->> 'panchayat_ml'), '') is null
     and not coalesce((c ->> 'panchayat_unclear')::boolean, false) then
    lb_id := ac_row.city_body_id;
  end if;
$a$,
     $b$  -- A booth keeps the newest roll: an older one, uploaded by mistake, is refused.
  select r.published_date, r.revision_year into loaded
  from public.ac_polling_parts p
  join public.voters v on v.ac_part_id = p.id
  join public.electoral_roll_documents r on r.id = v.roll_document_id
  where p.ac_id = ac_row.id and p.part_number = job.part_number limit 1;
  if loaded.published_date is not null and nullif(c ->> 'published_date', '') is not null then
    if (c ->> 'published_date')::date < loaded.published_date then
      raise exception 'Older roll, not loaded. This one was published on %. The booth already has the roll published on %.',
        to_char((c ->> 'published_date')::date, 'DD-MM-YYYY'), to_char(loaded.published_date, 'DD-MM-YYYY');
    end if;
  elsif (c ->> 'revision_year')::int < loaded.revision_year then
    raise exception 'Older roll, not loaded. This one is from %. The booth already has the roll of %.',
      c ->> 'revision_year', loaded.revision_year;
  end if;

  lb_id := private.match_local_body(ac_row.id, c ->> 'panchayat_ml', c ->> 'main_town_ml',
                                    coalesce((c ->> 'panchayat_unclear')::boolean, false));
$b$],
    [$a$  n_notes int;
begin
$a$, $b$  n_notes int;
  loaded record;
begin
$b$],
    [$a$ is not set up in the app yet.', c ->> 'panchayat_ml')$a$, $b$ was not found in this constituency.', c ->> 'panchayat_ml')$b$],
    [$a$ else ' No panchayat is printed on this roll: it is a city or town booth.' end,$a$,
     $b$ else ' City or town booth: the roll does not say which municipality.' end,$b$]]
  loop
    if (length(src) - length(replace(src, pair[1], ''))) / length(pair[1]) <> 1 then
      raise exception 'import_roll is not as expected; nothing changed: %', left(pair[1], 60);
    end if;
    src := replace(src, pair[1], pair[2]);
  end loop;
  execute src;
end $$;

-- The year is in the file name, so a clearly older roll is refused at upload.
create or replace function private.guard_roll_upload()
returns trigger language plpgsql security definer set search_path to ''
as $function$
declare v_part uuid;
begin
  if auth.uid() is null then return new; end if;
  select p.id into v_part from public.ac_polling_parts p
  join public.assembly_constituencies a on a.id = p.ac_id
  where a.ac_number = new.ac_number and p.part_number = new.part_number;
  if v_part is not null and new.revision_year < (
      select r.revision_year from public.voters v join public.electoral_roll_documents r on r.id = v.roll_document_id
      where v.ac_part_id = v_part limit 1) then
    raise exception 'A newer roll is already loaded for this booth. This older one was not added.' using errcode = 'P0001';
  end if;
  if new.ac_number = any (private.geo_ac_numbers()) then return new; end if;
  if v_part is not null and not (v_part = any (private.voter_part_ids()))
     and exists (select 1 from public.voters v where v.ac_part_id = v_part) then
    raise exception 'This booth is already loaded. Ask the committee above to link its houses to your branches.' using errcode = 'P0001';
  end if;
  return new;
end $function$;
