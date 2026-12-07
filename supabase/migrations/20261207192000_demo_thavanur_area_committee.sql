-- Demo Thavanur Area Committee (is_demo) under Malappuram District, holding
-- the Edappal, Vattamkulam and Thavanur local committees (moved from
-- Malappuram Area Committee). Edappal panchayat is in 47 Thavanur.
insert into public.units (id, parent_id, level, name, place, is_demo, reported_membership)
values ('d-malappuram-thavanur', 'd-malappuram', 'area', 'Thavanur Area Committee', 'Thavanur', true, 2480)
on conflict (id) do nothing;

update public.units set parent_id = 'd-malappuram-thavanur'
 where id in ('d-malappuram-edappal-edappal', 'd-malappuram-edappal-vattamkulam', 'd-malappuram-edappal-thavanur');
update public.units set parent_id = parent_id where parent_id = 'd-malappuram-edappal-edappal';

do $$
declare
  rows text[][] := array[
    ['secretary','C. Rajeevan','Trade union worker','1989'],
    ['secretariat','K. P. Sameera','Teacher','2001'],
    ['secretariat','M. Haridasan','Cooperative bank employee','1994'],
    ['member','V. Shamsudheen','Shop owner','1998'],
    ['member','P. Lathika','Anganwadi worker','2006'],
    ['member','T. Ajayakumar','Advocate','1996'],
    ['member','E. Fousiya','Nurse','2012']
  ];
  r text[];
  n int := (select coalesce(max(substring(membership_number from 4)::int), 0) from public.members where membership_number like 'KL-%');
  ph int := 9101;
  mid uuid;
begin
  if exists (select 1 from public.seats where unit_id = 'd-malappuram-thavanur') then return; end if;
  foreach r slice 1 in array rows loop
    n := n + 1;
    while exists (select 1 from public.members where phone = '9150000' || lpad(ph::text, 5, '0')) loop ph := ph + 1; end loop;
    insert into public.members (full_name, phone, occupation, member_since, membership_number, status, is_demo)
    values (r[2], '9150000' || lpad(ph::text, 5, '0'), r[3], r[4]::int, 'KL-' || lpad(n::text, 5, '0'), 'active', true)
    returning id into mid;
    ph := ph + 1;
    insert into public.seats (unit_id, member_id, role) values ('d-malappuram-thavanur', mid, r[1]::public.committee_role);
  end loop;
end $$;
