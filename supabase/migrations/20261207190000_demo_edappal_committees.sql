-- Demo party structure for the Edappal side of Malappuram (is_demo = true).
-- Could not confirm the real CPI(M) committees covering Edappal from public
-- sources, so these are placeholders: replace with the real names, then
-- delete the demo ones. Branch names follow real Edappal panchayat wards.
-- Nasar (the real Booths & wards user) is placed in Kololamb Branch and on
-- Edappal Local Committee.

insert into public.units (id, parent_id, level, name, place, is_demo, reported_membership) values
  ('d-malappuram-edappal', 'd-malappuram', 'area', 'Edappal Area Committee', 'Edappal', true, 2480),
  ('d-malappuram-edappal-edappal', 'd-malappuram-edappal', 'local', 'Edappal Local Committee', 'Edappal', true, 620),
  ('d-malappuram-edappal-vattamkulam', 'd-malappuram-edappal', 'local', 'Vattamkulam Local Committee', 'Vattamkulam', true, 540),
  ('d-malappuram-edappal-thavanur', 'd-malappuram-edappal', 'local', 'Thavanur Local Committee', 'Thavanur', true, 505),
  ('d-malappuram-edappal-edappal-kololamb', 'd-malappuram-edappal-edappal', 'branch', 'Kololamb Branch', 'Kololamb', true, 46),
  ('d-malappuram-edappal-edappal-pulikkad', 'd-malappuram-edappal-edappal', 'branch', 'Pulikkad Branch', 'Pulikkad', true, 38),
  ('d-malappuram-edappal-edappal-angadi', 'd-malappuram-edappal-edappal', 'branch', 'Edappal Angadi Branch', 'Edappal Angadi', true, 52),
  ('d-malappuram-edappal-edappal-thuyyam', 'd-malappuram-edappal-edappal', 'branch', 'Thuyyam North Branch', 'Thuyyam North', true, 41),
  ('d-malappuram-edappal-edappal-ayilakkad', 'd-malappuram-edappal-edappal', 'branch', 'Ayilakkad East Branch', 'Ayilakkad East', true, 35)
on conflict (id) do nothing;

do $$
declare
  -- unit, role, name, occupation, member since, home branch?
  rows text[][] := array[
    ['d-malappuram-edappal','secretary','C. Rajeevan','Trade union worker','1989','n'],
    ['d-malappuram-edappal','secretariat','K. P. Sameera','Teacher','2001','n'],
    ['d-malappuram-edappal','secretariat','M. Haridasan','Cooperative bank employee','1994','n'],
    ['d-malappuram-edappal','member','V. Shamsudheen','Shop owner','1998','n'],
    ['d-malappuram-edappal','member','P. Lathika','Anganwadi worker','2006','n'],
    ['d-malappuram-edappal','member','T. Ajayakumar','Advocate','1996','n'],
    ['d-malappuram-edappal','member','E. Fousiya','Nurse','2012','n'],
    ['d-malappuram-edappal-edappal','secretary','K. Mohanan','Farmer','1992','n'],
    ['d-malappuram-edappal-edappal','member','N. Rasheed','Auto-rickshaw driver','2004','n'],
    ['d-malappuram-edappal-edappal','member','S. Bindu','Kudumbashree worker','2009','n'],
    ['d-malappuram-edappal-edappal','member','A. Sudheer','Electrician','2011','n'],
    ['d-malappuram-edappal-vattamkulam','secretary','P. Unnikrishnan','Retired teacher','1987','n'],
    ['d-malappuram-edappal-vattamkulam','member','K. Hafsath','Tailor','2010','n'],
    ['d-malappuram-edappal-vattamkulam','member','M. Vinod','Construction worker','2003','n'],
    ['d-malappuram-edappal-thavanur','secretary','T. Abdul Gafoor','Fisherman','1995','n'],
    ['d-malappuram-edappal-thavanur','member','V. Sajitha','Kudumbashree worker','2008','n'],
    ['d-malappuram-edappal-thavanur','member','K. Pradeep','Driver','2013','n'],
    ['d-malappuram-edappal-edappal-kololamb','secretary','M. Shabeer','Shop assistant','2007','y'],
    ['d-malappuram-edappal-edappal-kololamb','member','P. Ramla','Anganwadi helper','2015','y'],
    ['d-malappuram-edappal-edappal-pulikkad','secretary','K. Sasidharan','Farmer','1999','y'],
    ['d-malappuram-edappal-edappal-pulikkad','member','A. Remya','Student','2019','y'],
    ['d-malappuram-edappal-edappal-angadi','secretary','V. Muhammed Ali','Trader','2002','y'],
    ['d-malappuram-edappal-edappal-angadi','member','C. Sreeja','Clerk','2014','y'],
    ['d-malappuram-edappal-edappal-thuyyam','secretary','T. Jayaprakash','Headload worker','1997','y'],
    ['d-malappuram-edappal-edappal-thuyyam','member','K. Sulaikha','Tailor','2016','y'],
    ['d-malappuram-edappal-edappal-ayilakkad','secretary','P. Anilkumar','Mason','2000','y'],
    ['d-malappuram-edappal-edappal-ayilakkad','member','M. Divya','Nurse','2018','y']
  ];
  r text[];
  n int := (select coalesce(max(substring(membership_number from 4)::int), 0) from public.members where membership_number like 'KL-%');
  ph int := 9001;
  mid uuid;
  nasar uuid;
begin
  if exists (select 1 from public.members where full_name = 'C. Rajeevan' and is_demo) then return; end if;
  foreach r slice 1 in array rows loop
    n := n + 1;
    while exists (select 1 from public.members where phone = '9150000' || lpad(ph::text, 5, '0')) loop ph := ph + 1; end loop;
    insert into public.members (full_name, phone, occupation, member_since, membership_number, status, is_demo, home_branch_id)
    values (r[3], '9150000' || lpad(ph::text, 5, '0'), r[4], r[5]::int, 'KL-' || lpad(n::text, 5, '0'), 'active', true,
            case when r[6] = 'y' then r[1] end)
    returning id into mid;
    ph := ph + 1;
    insert into public.seats (unit_id, member_id, role) values (r[1], mid, r[2]::public.committee_role);
  end loop;

  -- Nasar: home branch Kololamb (his booth 185 links to ward 16 Kololamb),
  -- member of Edappal Local Committee. His Booths & wards role is unchanged.
  select id into nasar from public.members where full_name = 'Nasar' and user_id is not null and not is_demo limit 1;
  if nasar is not null then
    update public.members set home_branch_id = 'd-malappuram-edappal-edappal-kololamb', updated_at = now() where id = nasar;
    insert into public.seats (unit_id, member_id, role) values
      ('d-malappuram-edappal-edappal-kololamb', nasar, 'member'),
      ('d-malappuram-edappal-edappal', nasar, 'member')
    on conflict (unit_id, member_id) do nothing;
  end if;
end $$;
