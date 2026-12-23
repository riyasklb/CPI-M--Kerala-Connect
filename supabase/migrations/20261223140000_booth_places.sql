-- City booths by place: a city constituency is all in one corporation, so
-- "panchayat, then booth" gives one row and 209 booths. The roll prints a
-- place on every booth's streets ("Pattom part 1"); booths are grouped by it.

create table if not exists public.ac_places (
  id uuid primary key default gen_random_uuid(),
  ac_id uuid not null references public.assembly_constituencies (id) on delete cascade,
  place_key text not null,
  -- Other ways the same place is spelled on the rolls.
  spellings text[] not null default '{}',
  name_ml text not null,
  name_en text not null,
  -- Looked at by someone who knows the place.
  checked boolean not null default false,
  created_at timestamptz not null default now(),
  unique (ac_id, place_key)
);
alter table public.ac_places enable row level security;
revoke all on public.ac_places from anon, authenticated;

alter table public.ac_part_sections add column if not exists place_id uuid references public.ac_places (id) on delete set null;
alter table public.ac_polling_parts add column if not exists place_id uuid references public.ac_places (id) on delete set null;
create index if not exists ac_part_sections_place_idx on public.ac_part_sections (place_id);
create index if not exists ac_polling_parts_place_idx on public.ac_polling_parts (place_id);

-- "Pattom part 1" -> "Pattom". Null for a line that is no place: "Section 2",
-- the overseas voters.
create or replace function private.street_place(t text)
 returns text language sql immutable set search_path to ''
as $function$
  select case when x.s = '' or x.s ~ '^(ഓവ|പ്രവാസി|സേക്ശ|സെക്ഷ)' then null else x.s end
  from (select btrim(regexp_replace(regexp_replace(btrim(private.ml_norm(t)),
          '\s*(ഭാഗം|സെക്ഷൻ|സെക്ഷന്|സേക്ശൻ|സേക്ശന്)?\s*[0-9]+\s*$', ''), '\s+ഭാഗം$', '')) as s) x
$function$;

-- The place of each street of a booth, and the booth's own: the place with
-- most of its voters. Not for panchayats, where streets are many and small.
create or replace function private.set_booth_place(p_part_id uuid)
 returns void language plpgsql security definer set search_path to ''
as $function$
declare
  v_ac uuid;
begin
  select p.ac_id into v_ac from public.ac_polling_parts p
  left join public.local_bodies lb on lb.id = p.local_body_id
  where p.id = p_part_id and lb.body_type is distinct from 'Grama Panchayat';
  if v_ac is null then return; end if;

  insert into public.ac_places (ac_id, place_key, name_ml, name_en)
  select distinct v_ac, k.key, k.key, initcap(private.ml_latin(k.key))
  from (select private.street_place(s.section_name_ml) as key from public.ac_part_sections s
        where s.part_id = p_part_id and s.section_number < 900) k
  where k.key is not null
    and not exists (select 1 from public.ac_places a where a.ac_id = v_ac and (a.place_key = k.key or k.key = any (a.spellings)))
  on conflict (ac_id, place_key) do nothing;

  update public.ac_part_sections s set place_id = (
    select a.id from public.ac_places a
    where a.ac_id = v_ac and private.street_place(s.section_name_ml) in (select a.place_key union all select unnest(a.spellings))
    order by a.place_key limit 1)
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

-- By itself for every roll loaded from now on. It never stops a roll.
create or replace function private.roll_loaded_place()
 returns trigger language plpgsql security definer set search_path to ''
as $function$
begin
  begin
    perform private.set_booth_place(p.id)
    from public.ac_polling_parts p join public.assembly_constituencies a on a.id = p.ac_id
    where a.ac_number = new.ac_number and p.part_number = new.part_number;
  exception when others then
    raise warning 'booth place: %', sqlerrm;
  end;
  return null;
end $function$;
drop trigger if exists roll_import_jobs_place on public.roll_import_jobs;
create trigger roll_import_jobs_place after update of status on public.roll_import_jobs
  for each row when (new.status = 'done' and old.status is distinct from 'done')
  execute function private.roll_loaded_place();

-- The place of every booth the person may see, and the others it touches.
create or replace function public.voter_places()
 returns table(part_id uuid, place_id uuid, name_en text, name_ml text, also jsonb)
 language plpgsql stable security definer set search_path to ''
as $function$
declare
  parts uuid[] := private.voter_part_ids();
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  select p.id, a.id, a.name_en, a.name_ml,
         coalesce((select jsonb_agg(jsonb_build_object('en', o.name_en, 'ml', o.name_ml) order by o.name_en)
                   from public.ac_places o
                   where o.id <> a.id and o.id in (select s.place_id from public.ac_part_sections s where s.part_id = p.id)), '[]'::jsonb)
  from public.ac_polling_parts p join public.ac_places a on a.id = p.place_id
  where p.id = any (parts);
end $function$;
revoke all on function private.set_booth_place(uuid), private.roll_loaded_place(), private.street_place(text) from public;
revoke all on function public.voter_places() from public, anon;
grant execute on function public.voter_places() to authenticated, service_role;

-- 133 Vattiyoorkavu: names in English, and two places spelled two ways.
insert into public.ac_places (ac_id, place_key, name_ml, name_en, spellings)
select a.id, private.street_place(x.ml), x.ml, x.en, coalesce(array(select private.street_place(s) from unnest(x.other) s), '{}')
from public.assembly_constituencies a, (values
  ('കിണവൂർ', 'Kinavoor', array['കിണവൂര്', 'കിനവൂര്', 'കിനവൂർ']), ('പാതിരപ്പള്ളി', 'Pathirappally', null), ('തെക്കേവീട്', 'Thekkeveedu', null),
  ('ചെട്ടിവിളാകം', 'Chettivilakam', null), ('പുല്ലാംകോണം', 'Pullamkonam', null), ('നാലാഞ്ചിറ', 'Nalanchira', null), ('വഴയില', 'Vazhayila', null),
  ('കുടപ്പനകുന്ന്', 'Kudappanakunnu', null), ('ടി വി സെൻറർ', 'TV Centre', null), ('പനയറ', 'Panayara', null),
  ('നെടുമ്പ്രം', 'Nedumpram', array['നെടുംമ്പ്രം']), ('തുരുത്തുംമുല', 'Thuruthummoola', null), ('മടത്തുവിളാകം', 'Madathuvilakam', null),
  ('മണികണ്ഠേശ്വരം', 'Manikanteswaram', null), ('കാച്ചാണി', 'Kachani', null), ('മണലയം', 'Manalayam', null), ('പിടയണി', 'Pidayani', null),
  ('നെട്ടയം', 'Nettayam', null), ('വെള്ളൈക്കടവ്', 'Vellaikkadavu', null), ('കുലശ്ശേഖരം', 'Kulasekharam', null), ('കൊടുങ്ങാനൂർ', 'Kodunganoor', array['കൊടുങ്ങാനൂര്']),
  ('തിട്ടമംഗലം', 'Thittamangalam', null), ('വട്ടിയൂർക്കാവ്', 'Vattiyoorkavu', array['വട്ടിയൂര്ക്കാവ്']), ('തിരുമല', 'Thirumala', null),
  ('കവടിയാർ', 'Kowdiar', array['കവടിയാര്']), ('ശാസ്തമംഗലം', 'Sasthamangalam', null), ('പാങ്ങോട്', 'Pangode', null), ('കാഞ്ഞിരംപാറ', 'Kanjirampara', null),
  ('കേശവദാസപുരം', 'Kesavadasapuram', null), ('കുറവൻകോണം', 'Kuravankonam', array['കുറവന്കോണം']), ('നന്തൻകോട്', 'Nanthancode', array['നന്തന്കോട്']),
  ('കുന്നുകുഴി', 'Kunnukuzhy', null), ('പട്ടം', 'Pattom', null), ('കണ്ണമ്മൂല', 'Kannammoola', null), ('ഋഷിമംഗലം', 'Rishimangalam', null)
) x(ml, en, other)
where a.ac_number = 133
on conflict (ac_id, place_key) do nothing;

select private.set_booth_place(p.id) from public.ac_polling_parts p
where exists (select 1 from public.voters v where v.ac_part_id = p.id) order by p.part_number;
