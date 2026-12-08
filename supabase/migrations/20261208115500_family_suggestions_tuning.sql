-- Family suggestions: fewer false matches on common names.
-- A relative is suggested when their house name matches a member's, or when
-- the matching name is long enough to be unusual. Brothers and sisters
-- (same father or mother) count as relatives too.

create or replace function public.voter_family_suggestions(p_household_id uuid)
returns table (
  id uuid, serial_no int, name_ml text, relation_type text, relation_name_ml text, house_raw text,
  age int, gender text, household_id uuid, household_label text, household_members bigint,
  household_is_guess boolean, reason text
) language plpgsql security definer set search_path = '' as $$
declare
  v_part uuid;
  n int;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  select h.ac_part_id into v_part from public.households h where h.id = p_household_id;
  if v_part is null or not (v_part = any (private.voter_part_ids())) then
    raise exception 'You can only see families in your own area.' using errcode = '42501';
  end if;
  return query
  with m as (
    select private.person_key(v.name_ml) as nk, private.person_key(v.relation_name_ml) as rk,
           v.relation_type as rt, private.house_stem(v.house_raw) as hs
    from public.voters v where v.household_id = p_household_id
  ), c as (
    select v.*, private.person_key(v.name_ml) as nk, private.person_key(v.relation_name_ml) as rk,
           private.house_stem(v.house_raw) as hs
    from public.voters v
    where v.ac_part_id = v_part and v.household_id is distinct from p_household_id
  ), scored as (
    select c.*,
      exists (select 1 from m where char_length(m.hs) >= 4 and m.hs = c.hs) as same_house,
      exists (select 1 from m where private.related(m.nk, m.rk, m.rt, c.nk, c.rk, c.relation_type)
                and ((char_length(m.hs) >= 3 and left(m.hs, 3) = left(c.hs, 3))
                     or greatest(char_length(m.nk), char_length(c.nk)) >= 6 and (m.nk = c.rk or m.rk = c.nk))) as relative
    from c
  )
  select s.id, s.serial_no, s.name_ml, s.relation_type, s.relation_name_ml, s.house_raw, s.age, s.gender,
         s.household_id, h.label_ml,
         (select count(*) from public.voters x where x.household_id = s.household_id),
         h.is_guess, case when s.relative then 'relative' else 'house' end
  from scored s left join public.households h on h.id = s.household_id
  where s.relative or s.same_house
  order by s.relative desc, s.same_house desc, s.serial_no
  limit 40;
  get diagnostics n = row_count;
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values ('family_suggestions', v_part, jsonb_build_object('household', p_household_id), n);
end $$;
