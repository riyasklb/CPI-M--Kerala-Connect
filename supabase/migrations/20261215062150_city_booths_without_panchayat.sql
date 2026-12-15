-- Rolls of city and town booths have nothing printed after "Panchayat".
-- A constituency can name the corporation or municipality those booths belong
-- to. It is kept here, not in local_body_constituencies, because a city covers
-- several constituencies and that table also widens who can see its booths.
alter table public.assembly_constituencies
  add column if not exists city_body_id uuid references public.local_bodies(id) on delete set null;
comment on column public.assembly_constituencies.city_body_id is
  'Corporation or municipality of the booths whose roll has no panchayat printed. Set only when there is exactly one.';
create index if not exists assembly_constituencies_city_body_idx on public.assembly_constituencies (city_body_id);

-- Kochi (80): Kochi Corporation wards, and Kumbalangi and Chellanam panchayats.
insert into public.local_bodies (district_id, name, name_ml, body_type, sec_code_status)
select a.district_id, x.name, x.name_ml, x.body_type, 'not added yet'
from public.assembly_constituencies a
cross join (values ('Kochi Corporation', 'കൊച്ചി കോർപ്പറേഷൻ', 'Corporation'),
                   ('Kumbalangi', 'കുമ്പളങ്ങി', 'Grama Panchayat'),
                   ('Chellanam', 'ചെല്ലാനം', 'Grama Panchayat')) x(name, name_ml, body_type)
where a.ac_number = 80
  and not exists (select 1 from public.local_bodies l where l.district_id = a.district_id and l.name = x.name);
insert into public.local_body_constituencies (local_body_id, ac_id, evidence)
select l.id, a.id, 'Kochi constituency: Kochi Corporation wards, Kumbalangi and Chellanam'
from public.assembly_constituencies a join public.local_bodies l on l.district_id = a.district_id and l.name in ('Kumbalangi', 'Chellanam')
where a.ac_number = 80 on conflict do nothing;
update public.assembly_constituencies a set city_body_id = l.id
from public.local_bodies l where a.ac_number = 80 and l.district_id = a.district_id and l.name = 'Kochi Corporation';

do $$
declare
  src text := pg_get_functiondef('public.import_roll(uuid,jsonb)'::regprocedure);
  pair text[];
begin
  foreach pair slice 1 in array array[
    [$a$  where private.ml_norm(name_ml) = private.ml_norm(c ->> 'panchayat_ml') limit 1;
$a$,
     $b$  where private.ml_norm(name_ml) = private.ml_norm(c ->> 'panchayat_ml')
  order by (district_id = ac_row.district_id) desc limit 1;
  -- Nothing printed (and not just unreadable): a city or town booth.
  if lb_id is null and nullif(trim(c ->> 'panchayat_ml'), '') is null
     and not coalesce((c ->> 'panchayat_unclear')::boolean, false) then
    lb_id := ac_row.city_body_id;
  end if;
$b$],
    [$a$case when lb_id is null then ' Panchayat on the roll is not set up in the app yet.' else '' end,$a$,
     $b$case when lb_id is not null then ''
           when nullif(trim(c ->> 'panchayat_ml'), '') is not null then format(' Panchayat %s is not set up in the app yet.', c ->> 'panchayat_ml')
           when coalesce((c ->> 'panchayat_unclear')::boolean, false) then ' The panchayat name on the roll could not be read.'
           else ' No panchayat is printed on this roll: it is a city or town booth.' end,$b$]]
  loop
    if (length(src) - length(replace(src, pair[1], ''))) / length(pair[1]) <> 1 then
      raise exception 'import_roll is not as expected; nothing changed.';
    end if;
    src := replace(src, pair[1], pair[2]);
  end loop;
  execute src;
end $$;

-- Kochi booths that are already loaded: their rolls have no panchayat printed.
update public.ac_polling_parts p set local_body_id = a.city_body_id
from public.assembly_constituencies a
where a.id = p.ac_id and a.ac_number = 80 and p.part_number in (1, 2, 3) and p.local_body_id is null;
update public.roll_import_jobs set message = replace(message, ' Panchayat on the roll is not set up in the app yet.', '')
where ac_number = 80 and part_number in (1, 2, 3) and status = 'done';
