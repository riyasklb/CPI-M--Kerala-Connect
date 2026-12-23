-- Searching voters across a whole city (168,000 voters) took 25 seconds. Now
-- the matching voters are found first, from a few columns, and the full lines
-- are read only for the page shown. Same answers.

-- No "set search_path" here: with it the database cannot fold this small
-- function into a query and pays for every call. Everything in it is
-- pg_catalog, named in full.
create or replace function private.ml_norm(t text)
 returns text
 language sql
 immutable parallel safe
as $function$
  select pg_catalog.lower(pg_catalog.replace(pg_catalog.replace(
    pg_catalog.replace(pg_catalog.replace(pg_catalog.replace(pg_catalog.replace(pg_catalog.replace(pg_catalog.replace(pg_catalog.normalize(coalesce(t, ''), 'NFC'),
      'ല്' || pg_catalog.chr(8205), 'ൽ'), 'ന്' || pg_catalog.chr(8205), 'ൻ'), 'ര്' || pg_catalog.chr(8205), 'ർ'),
      'ള്' || pg_catalog.chr(8205), 'ൾ'), 'ണ്' || pg_catalog.chr(8205), 'ൺ'), 'ക്' || pg_catalog.chr(8205), 'ൿ'),
    pg_catalog.chr(8205), ''), pg_catalog.chr(8204), ''))
$function$;
alter function private.ml_norm(text) reset search_path;

create or replace function public.voter_list(p_part_id uuid default null::uuid, p_local_body_id uuid default null::uuid, p_ward_id uuid default null::uuid, p_search text default null::text, p_gender text default null::text, p_age_min integer default null::integer, p_age_max integer default null::integer, p_section integer default null::integer, p_household_id uuid default null::uuid, p_status text default null::text, p_leaning text default null::text, p_need text default null::text, p_updated boolean default null::boolean, p_has_phone boolean default null::boolean, p_limit integer default 200, p_offset integer default 0, p_branch_id text default null::text, p_side text default null::text, p_community text default null::text, p_job text default null::text)
 returns table(id uuid, ac_part_id uuid, part_number integer, section_number integer, serial_no integer, epic text, name_ml text, name_en text, relation_type text, relation_name_ml text, house_raw text, house_no text, house_name_ml text, age integer, gender text, is_overseas boolean, household_id uuid, household_label text, ward_id uuid, ward_source text, leaning text, status text, needs text[], phone text, employment text, remark text, updated_at timestamp with time zone, updated_by_name text, total_count bigint, branch_id text, branch_name text, status_on date, status_place text, vote_plan text, born_on date, wedding_on date, side text, community text)
 language plpgsql
 security definer
 set search_path to ''
 set plan_cache_mode to 'force_custom_plan'
as $function$
declare
  parts uuid[] := private.voter_part_ids();
  full_parts uuid[] := private.voter_full_part_ids();
  my_branches text[] := private.voter_name_branch_ids();
  open_parts uuid[] := private.voter_name_open_part_ids();
  q text := nullif(private.ml_norm(p_search), '');
  lq text := case when p_search ~ '[A-Za-z]' then nullif(private.lat_key(p_search), '') end;
  ls text := case when p_search ~ '[A-Za-z]' then private.lat_skel(private.lat_key(p_search)) end;
  skel_ok boolean;
  n int;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if p_part_id is null and p_local_body_id is null and p_ward_id is null and p_branch_id is null then
    raise exception 'Choose a booth, local body or ward.' using errcode = '22023';
  end if;
  skel_ok := length(replace(coalesce(ls, ''), ' ', '')) >= 3;
  if p_part_id is not null then
    parts := case when p_part_id = any (parts) then array[p_part_id] else '{}' end;
  elsif p_local_body_id is not null then
    parts := array(select b.id from public.ac_polling_parts b where b.local_body_id = p_local_body_id and b.id = any (parts));
  end if;
  return query
  with hit as (
    select v.id as vid, p.part_number as pn, v.serial_no as sn,
           case
             when lq is null then 0
             when (' ' || v.name_key) like '% ' || lq || '%' then 0
             when v.name_key like '%' || lq || '%' then 1
             when skel_ok and v.name_skel like '%' || ls || '%' then 2
             else 3
           end as rk
    from public.voters v
    join public.ac_polling_parts p on p.id = v.ac_part_id
    left join public.voter_field_notes f on f.voter_id = v.id
    where v.ac_part_id = any (parts)
      and (v.ac_part_id = any (full_parts)
        or v.branch_id = any (my_branches)
        or (v.branch_id is null and v.ac_part_id = any (open_parts)))
      and (p_local_body_id is null or p.local_body_id = p_local_body_id)
      and (p_ward_id is null or v.ward_id = p_ward_id)
      and (p_branch_id is null or v.branch_id = p_branch_id or (p_branch_id = 'none' and v.branch_id is null))
      and (p_gender is null or v.gender = p_gender)
      and (p_age_min is null or v.age >= p_age_min)
      and (p_age_max is null or v.age <= p_age_max)
      and (p_section is null or v.section_number = p_section)
      and (p_household_id is null or v.household_id = p_household_id)
      and (p_status is null or (p_status = 'none' and f.status is null) or f.status = p_status
           or (p_status = 'moved' and f.status in ('shifted', 'married'))
           or (p_status = 'not_here' and f.status in ('abroad', 'away')))
      and (p_leaning is null or (p_leaning = 'none' and f.leaning is null) or f.leaning = p_leaning)
      and (p_need is null or p_need = any (f.needs))
      and (p_updated is null or (f.voter_id is not null) = p_updated)
      and (p_has_phone is null or (f.phone is not null) = p_has_phone)
      and (p_side is null or (p_side = 'none' and f.side is null) or f.side = p_side)
      and (p_community is null or (p_community = 'none' and f.community is null) or f.community = p_community)
      and (p_job is null or (p_job = 'none' and f.employment is null) or f.employment = p_job
           or (p_job = 'other' and f.employment is not null and f.employment not in
               ('govt', 'private', 'daily_wage', 'gulf', 'farmer', 'fishing', 'business', 'homemaker', 'student', 'retired', 'no_job')))
      and (q is null
           or (lq is not null and (v.name_key like '%' || lq || '%' or v.other_key like '%' || lq || '%'))
           or (skel_ok and (v.name_skel like '%' || ls || '%' or v.other_skel like '%' || ls || '%'))
           or v.serial_no::text = q or lower(v.epic) like q || '%' or f.phone like q || '%'
           -- Name, relative and house in one go; the line break keeps them apart.
           or private.ml_norm(concat_ws(E'\n', v.name_ml, v.relation_name_ml, v.house_raw)) like '%' || q || '%')
  ), page as (
    select hit.*, count(*) over () as tc
    from hit
    order by hit.rk, hit.pn, hit.sn
    limit least(coalesce(p_limit, 200), 500) offset coalesce(p_offset, 0)
  )
  select v.id, v.ac_part_id, page.pn, v.section_number, v.serial_no, v.epic,
         v.name_ml, v.name_en, v.relation_type, v.relation_name_ml, v.house_raw, v.house_no,
         v.house_name_ml, v.age, v.gender, v.is_overseas, v.household_id,
         h.label_ml, v.ward_id, v.ward_source,
         f.leaning, f.status, coalesce(f.needs, '{}'), f.phone, f.employment, f.remark,
         f.updated_at, m.full_name, page.tc, v.branch_id, bu.name, f.status_on, f.status_place, f.vote_plan, f.born_on, f.wedding_on, f.side, f.community
  from page
  join public.voters v on v.id = page.vid
  left join public.households h on h.id = v.household_id
  left join public.voter_field_notes f on f.voter_id = v.id
  left join public.members m on m.user_id = f.updated_by
  left join public.units bu on bu.id = v.branch_id
  order by page.rk, page.pn, page.sn;
  get diagnostics n = row_count;
  insert into public.voter_access_log (action, ac_part_id, local_body_id, ward_id, filters, row_count)
  values ('list', p_part_id, p_local_body_id, p_ward_id, jsonb_strip_nulls(jsonb_build_object(
    'search', p_search, 'gender', p_gender, 'age_min', p_age_min, 'age_max', p_age_max,
    'section', p_section, 'household', p_household_id, 'status', p_status, 'leaning', p_leaning,
    'need', p_need, 'updated', p_updated, 'has_phone', p_has_phone, 'offset', p_offset, 'branch', p_branch_id)), n);
end $function$;

-- Families: at most 1,000 at a time, which is all the app was ever sent.
create or replace function public.voter_households(p_part_id uuid default null::uuid, p_local_body_id uuid default null::uuid, p_search text default null::text, p_branch_id text default null::text)
 returns table(id uuid, ac_part_id uuid, part_number integer, label_ml text, house_no text, is_guess boolean, members bigint, men bigint, women bigint, first_time bigint, oldest integer, updated bigint, with_us bigint, undecided bigint, against bigint, follow_up bigint, member_names text, checked_by_name text, checked_at timestamp with time zone, tharavad_id uuid, tharavad_name text, key_name text, influencer_count bigint, others bigint, maybe_on_roll bigint)
 language plpgsql
 security definer
 set search_path to ''
 set plan_cache_mode to 'force_custom_plan'
as $function$
declare
  parts uuid[] := private.voter_part_ids();
  full_parts uuid[] := private.voter_full_part_ids();
  my_branches text[] := private.voter_name_branch_ids();
  open_parts uuid[] := private.voter_name_open_part_ids();
  q text := nullif(private.ml_norm(p_search), '');
  lq text := case when p_search ~ '[A-Za-z]' then nullif(private.lat_key(p_search), '') end;
  found uuid[];
  n int;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if p_part_id is not null then
    parts := case when p_part_id = any (parts) then array[p_part_id] else '{}' end;
  elsif p_local_body_id is not null then
    parts := array(select b.id from public.ac_polling_parts b where b.local_body_id = p_local_body_id and b.id = any (parts));
  end if;
  if q is not null then
    found := array(
      select h.id from public.households h
      where h.ac_part_id = any (parts)
        and (private.ml_norm(h.label_ml) like '%' || q || '%' or (lq is not null and h.label_key like '%' || lq || '%'))
      union
      select x.household_id from public.voters x
      where x.ac_part_id = any (parts) and x.household_id is not null
        and ((lq is not null and x.name_key like '%' || lq || '%') or private.ml_norm(x.name_ml) like '%' || q || '%')
      union
      select x.household_id from public.household_people x
      where private.ml_norm(x.name) like '%' || q || '%'
         or (lq is not null and private.lat_key(private.ml_latin(x.name)) like '%' || lq || '%')
      union
      select h.id from public.tharavads t join public.households h on h.tharavad_id = t.id
      where private.ml_norm(t.name_ml) like '%' || q || '%');
  end if;
  return query
  with pick as materialized (
    select h.id as hid, p.part_number as pn, min(v.serial_no) as sn
    from public.households h
    join public.ac_polling_parts p on p.id = h.ac_part_id
    left join public.voters v on v.household_id = h.id
    where h.ac_part_id = any (parts)
      and (h.ac_part_id = any (full_parts)
        or coalesce(v.branch_id, case when v.id is null then h.branch_id end) = any (my_branches)
        or (coalesce(v.branch_id, case when v.id is null then h.branch_id end) is null
            and h.ac_part_id = any (open_parts)))
      and (p_local_body_id is null or p.local_body_id = p_local_body_id)
      and (p_branch_id is null or coalesce(v.branch_id, case when v.id is null then h.branch_id end) = p_branch_id
           or (p_branch_id = 'none' and coalesce(v.branch_id, case when v.id is null then h.branch_id end) is null))
      and (p_part_id is not null or p_local_body_id is not null or p_branch_id is not null)
      and (found is null or h.id = any (found))
    group by h.id, p.part_number
    order by p.part_number, min(v.serial_no)
    limit 1000
  )
  select h.id, h.ac_part_id, pick.pn, h.label_ml, h.house_no, h.is_guess,
         count(v.id), count(v.id) filter (where v.gender = 'male'),
         count(v.id) filter (where v.gender = 'female'),
         count(v.id) filter (where v.age <= 21), max(v.age),
         count(f.voter_id),
         count(f.voter_id) filter (where f.leaning in ('supporter', 'leaning_us')),
         count(f.voter_id) filter (where f.leaning = 'undecided'),
         count(f.voter_id) filter (where f.leaning in ('leaning_away', 'opposed')),
         count(f.voter_id) filter (where 'follow_up' = any (f.needs)),
         case when count(v.id) > 0 then array_to_string((array_agg(v.name_ml order by v.age desc nulls last, v.serial_no))[1:4], ', ')
              else (select array_to_string((array_agg(x.name order by x.born_year))[1:4], ', ') from public.household_people x where x.household_id = h.id) end,
         (select m.full_name from public.members m where m.user_id = h.checked_by),
         h.checked_at,
         h.tharavad_id,
         (select t.name_ml from public.tharavads t where t.id = h.tharavad_id),
         (array_agg(v.name_ml) filter (where v.epic = h.key_epic))[1],
         (select count(*) from public.voter_influences i where i.household_id = h.id),
         (select count(*) from public.household_people x where x.household_id = h.id),
         (select count(*) from public.household_people x
          join public.voters mv on mv.ac_part_id = h.ac_part_id and mv.epic = x.maybe_epic
          where x.household_id = h.id and private.voter_visible(mv.id))
  from pick
  join public.households h on h.id = pick.hid
  left join public.voters v on v.household_id = h.id
  left join public.voter_field_notes f on f.voter_id = v.id
  where (h.ac_part_id = any (full_parts)
      or coalesce(v.branch_id, case when v.id is null then h.branch_id end) = any (my_branches)
      or (coalesce(v.branch_id, case when v.id is null then h.branch_id end) is null
          and h.ac_part_id = any (open_parts)))
    and (p_branch_id is null or coalesce(v.branch_id, case when v.id is null then h.branch_id end) = p_branch_id
         or (p_branch_id = 'none' and coalesce(v.branch_id, case when v.id is null then h.branch_id end) is null))
  group by h.id, pick.pn
  order by pick.pn, min(v.serial_no);
  get diagnostics n = row_count;
  insert into public.voter_access_log (action, ac_part_id, local_body_id, filters, row_count)
  values ('households', p_part_id, p_local_body_id, jsonb_strip_nulls(jsonb_build_object('search', p_search)), n);
end $function$;

-- Crowded houses: find the houses by number first, clean the names after.
create or replace function public.voter_crowded_houses(p_local_body_id uuid default null::uuid, p_min integer default 6)
 returns table(ac_part_id uuid, part_number integer, house_no text, voter_count integer, name_count integer, family_count integer, house_names text[], voters jsonb)
 language plpgsql
 security definer
 set search_path to ''
 set plan_cache_mode to 'force_custom_plan'
as $function$
declare
  full_parts uuid[] := private.voter_full_part_ids();
  my_branches text[] := private.voter_name_branch_ids();
  open_parts uuid[] := private.voter_name_open_part_ids();
  parts uuid[] := private.voter_part_ids();
  n int;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  with same as (
    -- Written the same way: one clean-up for each spelling, not each voter.
    select v.ac_part_id as part, v.house_no as raw, array_agg(v.id) as ids
    from public.voters v
    where v.ac_part_id = any (parts) and v.house_no ~ '[0-9]'
      and (v.ac_part_id = any (full_parts)
        or v.branch_id = any (my_branches)
        or (v.branch_id is null and v.ac_part_id = any (open_parts)))
    group by v.ac_part_id, v.house_no
  ), keyed as (
    select same.part, same.ids, lower(regexp_replace(same.raw, '\s', '', 'g')) as hk from same
  ), big as materialized (
    select k.part, p.part_number as pn, k.hk, u.vid
    from (select keyed.part, keyed.hk
          from keyed
          where (case when keyed.hk like '%/%' then split_part(keyed.hk, '/', 2) else keyed.hk end) ~ '[0-9]'
          group by keyed.part, keyed.hk
          having sum(cardinality(keyed.ids)) >= greatest(coalesce(p_min, 6), 2)) k
    join public.ac_polling_parts p on p.id = k.part and (p_local_body_id is null or p.local_body_id = p_local_body_id)
    join keyed k2 on k2.part = k.part and k2.hk = k.hk
    cross join lateral unnest(k2.ids) as u(vid)
  ), x as (
    select v.*, big.pn, big.hk,
           nullif(regexp_replace(private.ml_norm(regexp_replace(coalesce(v.house_name_ml, ''), '(ഹൗസ്|ഹൌസ്|house)', '', 'gi')), '\s', '', 'g'), '') as nk
    from big join public.voters v on v.id = big.vid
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
  from x
  group by x.ac_part_id, x.pn, x.hk
  order by count(*) desc, count(distinct x.nk) desc, x.pn, min(x.house_no);
  get diagnostics n = row_count;
  insert into public.voter_access_log (action, local_body_id, filters, row_count)
  values ('crowded_houses', p_local_body_id, jsonb_build_object('min', p_min), n);
end $function$;

create or replace function public.voter_branch_overview(p_local_body_id uuid)
 returns table(part_id uuid, part_number integer, station_name text, can_link boolean, branch_id text, branch_name text, voters bigint, families bigint, updated bigint, with_us bigint, undecided bigint, against bigint)
 language plpgsql
 stable security definer
 set search_path to ''
 set plan_cache_mode to 'force_custom_plan'
as $function$
declare
  full_parts uuid[] := private.voter_full_part_ids();
  my_branches text[] := private.voter_branch_ids();
  open_parts uuid[] := private.voter_open_part_ids();
  link uuid[] := private.house_link_part_ids();
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  with roll as (
    select v.ac_part_id as part, v.branch_id as br, count(*) as n, count(distinct v.household_id) as fam
    from public.voters v
    where v.ac_part_id = any (full_parts) or v.branch_id = any (my_branches)
       or (v.branch_id is null and v.ac_part_id = any (open_parts))
    group by v.ac_part_id, v.branch_id
  ), notes as (
    select v.ac_part_id as part, v.branch_id as br, count(*) as updated,
           count(*) filter (where f.leaning in ('supporter', 'leaning_us')) as with_us,
           count(*) filter (where f.leaning = 'undecided') as undecided,
           count(*) filter (where f.leaning in ('leaning_away', 'opposed')) as against
    from public.voter_field_notes f join public.voters v on v.id = f.voter_id
    group by v.ac_part_id, v.branch_id
  )
  select p.id, p.part_number, coalesce(p.polling_station_name_en, p.polling_station_name_ml), p.id = any (link),
         r.br, b.name, r.n, r.fam, coalesce(k.updated, 0), coalesce(k.with_us, 0), coalesce(k.undecided, 0), coalesce(k.against, 0)
  from roll r
  join public.ac_polling_parts p on p.id = r.part
  left join public.units b on b.id = r.br
  left join notes k on k.part = r.part and k.br is not distinct from r.br
  where p_local_body_id is null or p.local_body_id = p_local_body_id
  order by p.part_number, r.n desc;
end $function$;
