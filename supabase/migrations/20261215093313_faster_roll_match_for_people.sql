-- Saving one person looks for that person only, and uses the name keys the
-- voters already have.

-- Two name keys (private.lat_key): every longer word of the shorter name has
-- a match in the other, a letter or so apart.
create function private.same_key(a text, b text)
returns boolean
language sql immutable set search_path to ''
as $$
  with k as (
    select array(select w from regexp_split_to_table(a, ' ') w where char_length(w) >= 3) as x,
           array(select w from regexp_split_to_table(b, ' ') w where char_length(w) >= 3) as y
  ), o as (
    select case when cardinality(x) <= cardinality(y) then x else y end as few,
           case when cardinality(x) <= cardinality(y) then y else x end as many from k
  )
  select cardinality(few) > 0 and not exists (
    select 1 from unnest(few) f where not exists (
      select 1 from unnest(many) m
      where extensions.levenshtein(f, m) <= case when least(char_length(f), char_length(m)) >= 6 then 2
                                                 when least(char_length(f), char_length(m)) >= 4 then 1 else 0 end))
  from o
$$;

create or replace function private.same_name(a text, b text)
returns boolean
language sql immutable set search_path to ''
as $$
  select private.same_key(private.lat_key(private.ml_latin(a)), private.lat_key(private.ml_latin(b)))
$$;

create function private.match_person(p_id uuid)
returns void
language plpgsql security definer set search_path to ''
as $$
declare
  x public.household_people;
  v_part uuid;
  v_key text;
  v_found text;
begin
  select * into x from public.household_people where id = p_id;
  if x.id is null then return; end if;
  select h.ac_part_id into v_part from public.households h where h.id = x.household_id;
  v_key := private.lat_key(private.ml_latin(x.name));
  if x.status is distinct from 'died' then
    with c as materialized (
      select v.epic, v.household_id, v.serial_no, v.relation_name_ml, (v.epic = x.epic) is true as by_id
      from public.voters v
      where v.ac_part_id = v_part and v.epic is not null and not (v.epic = any (x.not_epics))
        and (v.epic = x.epic
          or ((x.gender is null or v.gender is null or v.gender = x.gender)
            and (x.born_year is null or v.age is null
                 or abs(v.age - (extract(year from now())::int - x.born_year)) <= 2)
            and private.same_key(v_key, v.name_key)))
    )
    select c.epic into v_found from c
    where c.by_id or c.household_id = x.household_id
      or private.same_name(x.relative_name, c.relation_name_ml)
      or exists (select 1 from public.voters f where f.household_id = x.household_id
                   and private.same_key(f.name_key, private.lat_key(private.ml_latin(c.relation_name_ml))))
    order by c.by_id desc, (c.household_id = x.household_id) desc, c.serial_no
    limit 1;
  end if;
  update public.household_people set maybe_epic = v_found where id = p_id and maybe_epic is distinct from v_found;
end $$;

-- Everyone added by hand in one booth, after a roll is loaded. A child far
-- from 18 cannot be on the roll.
create or replace function private.match_people(p_part uuid)
returns integer
language plpgsql security definer set search_path to ''
as $$
declare n int;
begin
  perform private.match_person(x.id)
  from public.household_people x join public.households h on h.id = x.household_id
  where h.ac_part_id = p_part
    and (x.born_year is null or x.born_year <= extract(year from now())::int - 16);
  select count(*) into n from public.household_people x join public.households h on h.id = x.household_id
  where h.ac_part_id = p_part and x.maybe_epic is not null;
  return n;
end $$;

revoke all on function private.same_key(text, text) from public;
revoke all on function private.match_person(uuid) from public;

do $$
declare d text; s text;
begin
  d := pg_get_functiondef('private.person_put(uuid,uuid,jsonb)'::regprocedure);
  s := 'perform private.match_people(v_part);';
  if (length(d) - length(replace(d, s, ''))) / length(s) <> 1 then raise exception 'person_put changed'; end if;
  execute replace(d, s, 'perform private.match_person(p_id);');

  d := pg_get_functiondef('public.voter_person_match(uuid,boolean)'::regprocedure);
  s := E'    perform private.match_people(v_part);\n    return;';
  if (length(d) - length(replace(d, s, ''))) / length(s) <> 1 then raise exception 'voter_person_match changed'; end if;
  d := replace(d, s, E'    perform private.match_person(p_id);\n    return;');
  s := E'  perform private.match_people(v_part);\n';
  if (length(d) - length(replace(d, s, ''))) / length(s) <> 1 then raise exception 'voter_person_match changed'; end if;
  execute replace(d, s, '');
end $$;
