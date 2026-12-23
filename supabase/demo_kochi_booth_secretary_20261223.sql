-- DEV ONLY, made-up: booth 28 of 80 Kochi, picked by Amaravathi Branch, with
-- P. Shaji (9000000006) as its booth secretary. Safe to run again.
do $$
declare v_part uuid; v_branch text := 'd-ernakulam-kochi-fort-kochi-amaravathi'; v_who uuid; v_by uuid;
begin
  select m.id into strict v_who from public.members m where m.phone = '919000000006' and m.is_demo and m.home_branch_id = v_branch;
  select s.member_id into strict v_by from public.seats s where s.unit_id = v_branch and s.role = 'secretary';
  insert into public.ac_polling_parts (ac_id, part_number, polling_station_name_en, local_body_id, place_id)
  select a.id, 28, 'Govt. LP School, Amaravathy, Room 1',
         (select x.local_body_id from public.ac_polling_parts x where x.ac_id = a.id and x.part_number = 3),
         (select pl.id from public.ac_places pl where pl.ac_id = a.id and pl.name_en = 'Amaravathy')
  from public.assembly_constituencies a where a.ac_number = 80
  on conflict (ac_id, part_number) do nothing;
  select p.id into strict v_part from public.ac_polling_parts p join public.assembly_constituencies a on a.id = p.ac_id
  where a.ac_number = 80 and p.part_number = 28;
  if not exists (select 1 from public.branch_booths b where b.ac_part_id = v_part and b.ended_at is null) then
    insert into public.branch_booths (branch_id, ac_part_id) values (v_branch, v_part);
    perform private.sync_booth_main(v_part);
  end if;
  if not exists (select 1 from public.booth_secretaries b where b.ac_part_id = v_part and b.revoked_at is null) then
    insert into public.booth_secretaries (member_id, ac_part_id, granted_by) values (v_who, v_part, v_by);
  end if;
end $$;
