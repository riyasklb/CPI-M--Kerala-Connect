-- A better first guess of families, house by house.
--
-- The earlier join-by-relatives step chained whole clans together (several
-- houses of "പനങ്ങേല വളപ്പിൽ" became one family of 29). The guess is now
-- rebuilt from scratch for families nobody has checked:
-- 1. Same house: matching house name (spelling noise ignored) and the same
--    house number (the number after the slash; "0/" counts as no number).
-- 2. A person whose entry has no house number joins the house of a relative
--    named on the roll (father, mother, husband, wife, or someone who names
--    them), at a house with the same name.
-- 3. People still without a number are grouped with relatives who are also
--    without a number; anyone left stays on their own.
-- Families someone has checked or edited by hand are never touched.

create or replace function private.regroup_guess_households(p_parts uuid[])
returns int language plpgsql security definer set search_path = '' as $$
declare
  n_changed int;
  n_round int := 0;
  n_families int;
begin
  drop table if exists pg_temp._k;
  create temporary table _k on commit drop as
  select v.id, v.ac_part_id as part, v.serial_no, v.house_raw,
         private.person_key(v.name_ml) as nk,
         private.person_key(v.relation_name_ml) as rk,
         private.house_stem(v.house_raw) as hs,
         nullif(ltrim(case when v.house_raw like '%/%'
                           then substring(v.house_raw from '/\s*([0-9]+)')
                           else substring(v.house_raw from '^\s*([0-9]+)') end, '0'), '') as num,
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

  -- 2. No number: join a relative's numbered house with the same name.
  loop
    n_round := n_round + 1;
    update _k u set key = s.key
    from (
      select distinct on (u2.id) u2.id, n.key
      from _k u2
      join _k n on n.part = u2.part and n.hs = u2.hs and n.id <> u2.id
       and n.key not like '%#?%'
       and ((char_length(n.nk) >= 3 and n.nk = u2.rk) or (char_length(u2.nk) >= 3 and n.rk = u2.nk))
      where u2.key like '%#?'
      order by u2.id, abs(n.serial_no - u2.serial_no)
    ) s
    where s.id = u.id;
    get diagnostics n_changed = row_count;
    exit when n_changed = 0 or n_round >= 5;
  end loop;

  -- 3. Still no number: group with relatives who also have no number.
  drop table if exists pg_temp._r;
  create temporary table _r on commit drop as
  select id, id::text as root from _k where key like '%#?';
  loop
    update _r r set root = s.m
    from (
      select a.id, min(rb.root) as m
      from _k a
      join _k b on b.part = a.part and b.hs = a.hs and b.id <> a.id and b.key like '%#?'
       and ((char_length(b.nk) >= 3 and b.nk = a.rk) or (char_length(a.nk) >= 3 and b.rk = a.nk))
      join _r rb on rb.id = b.id
      where a.key like '%#?'
      group by a.id
    ) s
    where s.id = r.id and s.m < r.root;
    get diagnostics n_changed = row_count;
    exit when n_changed = 0;
  end loop;
  update _k k set key = k.key || r.root from _r r where r.id = k.id;

  -- Rebuild the guessed families of these booths.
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
