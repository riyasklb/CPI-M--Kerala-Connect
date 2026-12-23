-- Real rolls shown the same way everywhere: constituency, then its city and
-- panchayats; inside the city, places; inside a panchayat, booths.

-- A place already known in the constituency: by its spelling, another
-- spelling of it, or the same sound ("Fort Kochi" written two ways).
create or replace function private.find_place(p_ac uuid, p_key text)
 returns uuid language sql stable security definer set search_path to ''
as $function$
  select a.id from public.ac_places a
  cross join lateral (select case when a.place_key = p_key then 1 when p_key = any (a.spellings) then 2
    when char_length(private.lat_key(private.ml_latin(p_key))) >= 4
     and private.lat_key(private.ml_latin(a.place_key)) = private.lat_key(private.ml_latin(p_key)) then 3 end as how) h
  where a.ac_id = p_ac and h.how is not null
  order by h.how, a.checked desc, a.place_key limit 1
$function$;

-- A readable English name until someone corrects it: "Kalvathi", not "Kalvaththi".
create or replace function private.place_name_en(p_key text)
 returns text language sql immutable set search_path to ''
as $function$
  select initcap(regexp_replace(replace(replace(replace(replace(private.ml_latin(p_key),
    'aa', 'a'), 'thth', 'th'), 'chch', 'ch'), 'shsh', 'sh'), 'r([tkpc])\1', 'r\1', 'g'))
$function$;

create or replace function private.set_booth_place(p_part_id uuid)
 returns void language plpgsql security definer set search_path to ''
as $function$
declare
  v_ac uuid;
  v_type text;
  k text;
begin
  select p.ac_id, lb.body_type into v_ac, v_type from public.ac_polling_parts p
  left join public.local_bodies lb on lb.id = p.local_body_id where p.id = p_part_id;
  if v_ac is null then return; end if;
  -- Panchayat booths are one list: their streets are many and small.
  if v_type = 'Grama Panchayat' then
    update public.ac_part_sections set place_id = null where part_id = p_part_id and place_id is not null;
    update public.ac_polling_parts set place_id = null where id = p_part_id and place_id is not null;
    return;
  end if;

  for k in select distinct private.street_place(s.section_name_ml) from public.ac_part_sections s
           where s.part_id = p_part_id and s.section_number < 900 loop
    if k is not null and private.find_place(v_ac, k) is null then
      insert into public.ac_places (ac_id, place_key, name_ml, name_en)
      values (v_ac, k, k, private.place_name_en(k)) on conflict (ac_id, place_key) do nothing;
    end if;
  end loop;

  update public.ac_part_sections s set place_id = private.find_place(v_ac, private.street_place(s.section_name_ml))
  where s.part_id = p_part_id and s.section_number < 900;

  update public.ac_polling_parts p set place_id = (
    select s.place_id from public.ac_part_sections s
    left join (select v.section_number, count(*) as n from public.voters v
               where v.ac_part_id = p_part_id group by 1) v on v.section_number = s.section_number
    where s.part_id = p_part_id and s.place_id is not null
    group by s.place_id
    order by coalesce(sum(v.n), 0) desc, min(s.section_number) limit 1)
  where p.id = p_part_id;
end $function$;

-- The panchayat or city of a booth corrected by hand: its place follows.
create or replace function private.booth_moved_place()
 returns trigger language plpgsql security definer set search_path to ''
as $function$
begin
  begin
    perform private.set_booth_place(new.id);
  exception when others then
    raise warning 'booth place: %', sqlerrm;
  end;
  return null;
end $function$;
drop trigger if exists ac_polling_parts_place on public.ac_polling_parts;
create trigger ac_polling_parts_place after update of local_body_id on public.ac_polling_parts
  for each row when (new.local_body_id is distinct from old.local_body_id)
  execute function private.booth_moved_place();

revoke all on function private.find_place(uuid, text), private.place_name_en(text), private.booth_moved_place() from public;

-- 80 Kochi: the names people use, ready before its rolls are loaded.
insert into public.ac_places (ac_id, place_key, name_ml, name_en, spellings)
select a.id, private.street_place(x.ml), x.ml, x.en, coalesce(array(select private.street_place(s) from unnest(x.other) s), '{}')
from public.assembly_constituencies a, (values
  ('ഫോർട്ടുകൊച്ചി', 'Fort Kochi', array['ഫോർട്ട് കൊച്ചി', 'ഫോർട്ട്കൊച്ചി', 'ഫോർട്ടുകൊച്ചി.']),
  ('ഫോർട്ടുകൊച്ചി വെളി', 'Fort Kochi Veli', array['ഫോർട്ട് കൊച്ചി വെളി', 'ഫോർട്ട്കൊച്ചി വെളി']),
  ('ഫോർട്ട് വൈപ്പിൻ', 'Fort Vypin', array['ഫോർട്ടുവൈപ്പിൻ', 'ഫോർട്ട്‌വൈപ്പിൻ']),
  ('രാമൻതുരുത്ത്', 'Ramanthuruth', null), ('കൽവത്തി', 'Kalvathy', null), ('ഈരവേലി', 'Earavely', null),
  ('അമരാവതി', 'Amaravathy', null), ('താമരപ്പറമ്പ്', 'Thamaraparambu', null), ('കരിപ്പാലം', 'Karippalam', null),
  ('മട്ടാഞ്ചേരി', 'Mattancherry', null), ('കൊച്ചങ്ങാടി', 'Kochangadi', null), ('ചെറളായി', 'Cheralayi', array['ചെറലായി']),
  ('പനയപ്പിള്ളി', 'Panayapilly', array['പനയപ്പള്ളി']), ('ചക്കാമാടം', 'Chakkamadom', array['ചക്കമാടം']),
  ('കരുവേലിപ്പടി', 'Karuvelippady', null), ('തോപ്പുംപടി', 'Thoppumpady', null), ('തറേഭാഗം', 'Tharebhagam', array['തറേ']),
  ('ചുള്ളിക്കൽ', 'Chullikkal', null), ('നസ്രത്ത്', 'Nazareth', array['നസ്രേത്ത്']), ('പുല്ലാർദേശം', 'Pullardesam', array['പുല്ലാർദ്ദേശം']),
  ('മുണ്ടംവേലി', 'Mundamveli', null), ('മാനാശ്ശേരി', 'Manassery', array['മാനാശേരി']), ('മൂലംകുഴി', 'Mulamkuzhi', null)
) x(ml, en, other)
where a.ac_number = 80
on conflict (ac_id, place_key) do update set name_en = excluded.name_en, name_ml = excluded.name_ml, spellings = excluded.spellings;

select private.set_booth_place(p.id) from public.ac_polling_parts p
join public.assembly_constituencies a on a.id = p.ac_id
where a.ac_number = 80 and exists (select 1 from public.voters v where v.ac_part_id = p.id) order by p.part_number;
