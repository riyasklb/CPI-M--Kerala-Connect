-- Family guess, tuned on the Edappal rolls.
-- * Names and house names are compared on their consonants only, with
--   doubled letters collapsed: "നെടിയേടത്ത്" = "നെടിയോടത്ത്",
--   "തോണിക്കടവിൽ" = "തോണികടവിൽ".
-- * House numbers are read both ways the roll writes them: "13/401"
--   (ward/house) and "418 / 10" (house/ward). A number up to 25 next to the
--   slash is taken as the ward.
-- * A relative named in full with the house name ("കാട്ടിനാട്ടിൽ ജയരാജൻ")
--   still matches "ജയരാജൻ".
-- * Brothers and sisters (same father or mother on the roll) at a house
--   with the same name are kept together when their entries have no house
--   number.

create or replace function private.ml_skel(t text)
returns text language sql immutable parallel safe set search_path = '' as $$
  select regexp_replace(translate(private.ml_norm(t), 'ാിീുൂൃെേൈൊോൌ്ൗംഃ', ''), '(.)\1+', '\1', 'g')
$$;

create or replace function private.person_key(t text)
returns text language sql immutable parallel safe set search_path = '' as $$
  select coalesce(nullif(string_agg(w, '' order by i) filter (where char_length(w) > 2), ''),
                  nullif(string_agg(w, '' order by i) filter (where char_length(w) > 1), ''),
                  string_agg(w, '' order by i), '')
  from unnest(regexp_split_to_array(trim(regexp_replace(
         private.ml_skel(t), '[[:space:][:punct:][:digit:]A-Za-z]+', ' ', 'g')), '\s+')) with ordinality as x(w, i)
$$;

create or replace function private.house_stem(t text)
returns text language sql immutable parallel safe set search_path = '' as $$
  select left(regexp_replace(private.ml_skel(
           replace(replace(replace(replace(replace(private.ml_norm(t),
             'ഹൗസ്', ''), 'ഹൌസ്', ''), 'വീട്ടിൽ', ''), 'വീട്', ''), 'house', '')),
           '[[:space:][:punct:][:digit:]A-Za-z]+', '', 'g'), 5)
$$;

-- The house number on a roll entry, or null.
create or replace function private.house_num(t text)
returns text language sql immutable parallel safe set search_path = '' as $$
  with x as (
    select substring(t from '(\d+)[^/0-9]*/')::int as a,
           substring(t from '/\s*(\d+)')::int as b,
           substring(t from '(\d+)')::int as c
  )
  select nullif(case
    when t not like '%/%' then c
    when b is null then null
    when a is null or a <= 25 then b
    when b <= 25 then a
    else b end, 0)::text
  from x
$$;

-- Two entries are relatives: one names the other, or (siblings) both name
-- the same father or mother.
create or replace function private.related(a_nk text, a_rk text, a_rt text, b_nk text, b_rk text, b_rt text)
returns boolean language sql immutable parallel safe set search_path = '' as $$
  select (char_length(a_rk) >= 3 and (a_rk = b_nk or (char_length(a_rk) >= 5 and b_nk like '%' || a_rk)))
      or (char_length(b_rk) >= 3 and (b_rk = a_nk or (char_length(b_rk) >= 5 and a_nk like '%' || b_rk)))
      or (char_length(a_rk) >= 4 and a_rk = b_rk and a_rt in ('father', 'mother') and b_rt in ('father', 'mother'))
$$;

create or replace function private.regroup_guess_households(p_parts uuid[])
returns int language plpgsql security definer set search_path = '' as $$
declare
  n_changed int;
  n_round int := 0;
  n_families int;
begin
  drop table if exists pg_temp._k;
  create temporary table _k on commit drop as
  select v.id, v.ac_part_id as part, v.serial_no, v.house_raw, v.relation_type as rt,
         private.person_key(v.name_ml) as nk,
         private.person_key(v.relation_name_ml) as rk,
         private.house_stem(v.house_raw) as hs,
         private.house_num(v.house_raw) as num,
         null::text as key
  from public.voters v
  left join public.households h on h.id = v.household_id
  where v.ac_part_id = any (p_parts) and coalesce(h.is_guess, true);

  update _k set key = case
    when char_length(hs) >= 3 and num is not null then hs || '#' || num
    when char_length(hs) >= 3 then hs || '#?'
    when nullif(trim(coalesce(house_raw, '')), '') is not null
      then 'r#' || regexp_replace(private.ml_norm(house_raw), '\s+', '', 'g')
    else 'v#' || id end;

  -- No house number: join a relative's numbered house with the same name.
  loop
    n_round := n_round + 1;
    update _k u set key = s.key
    from (
      select distinct on (u2.id) u2.id, n.key
      from _k u2
      join _k n on n.part = u2.part and n.hs = u2.hs and n.id <> u2.id and n.key not like '%#?%'
       and private.related(u2.nk, u2.rk, u2.rt, n.nk, n.rk, n.rt)
      where u2.key like '%#?'
      order by u2.id, abs(n.serial_no - u2.serial_no)
    ) s
    where s.id = u.id;
    get diagnostics n_changed = row_count;
    exit when n_changed = 0 or n_round >= 5;
  end loop;

  -- Still no number: group with relatives who also have no number.
  drop table if exists pg_temp._r;
  create temporary table _r on commit drop as
  select id, id::text as root from _k where key like '%#?';
  loop
    update _r r set root = s.m
    from (
      select a.id, min(rb.root) as m
      from _k a
      join _k b on b.part = a.part and b.hs = a.hs and b.id <> a.id and b.key like '%#?'
       and private.related(a.nk, a.rk, a.rt, b.nk, b.rk, b.rt)
      join _r rb on rb.id = b.id
      where a.key like '%#?'
      group by a.id
    ) s
    where s.id = r.id and s.m < r.root;
    get diagnostics n_changed = row_count;
    exit when n_changed = 0;
  end loop;
  update _k k set key = k.key || r.root from _r r where r.id = k.id;

  delete from public.households h where h.ac_part_id = any (p_parts) and h.is_guess;
  insert into public.households (ac_part_id, house_key, label_ml, house_no, is_guess)
  select part, 'g|' || key,
         coalesce((array_agg(nullif(trim(house_raw), '') order by (num is null), serial_no))[1], '–'),
         min(num), true
  from _k group by part, key;
  get diagnostics n_families = row_count;
  update public.voters v set household_id = h.id
  from _k k join public.households h on h.ac_part_id = k.part and h.house_key = 'g|' || k.key
  where v.id = k.id;
  return n_families;
end $$;
revoke execute on function private.regroup_guess_households(uuid[]) from public, anon, authenticated;

select private.regroup_guess_households(array(select id from public.ac_polling_parts));
