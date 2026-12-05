-- State committee and the 14 district committees.
insert into public.units (id, parent_id, level, name, place) values
  ('state', null, 'state', 'Kerala State Committee', 'Kerala');

insert into public.units (id, parent_id, level, name, place)
select 'd-' || lower(replace(d, ' ', '-')), 'state', 'district', d || ' District Committee', d
from unnest(array[
  'Thiruvananthapuram', 'Kollam', 'Pathanamthitta', 'Alappuzha', 'Kottayam',
  'Idukki', 'Ernakulam', 'Thrissur', 'Palakkad', 'Malappuram',
  'Kozhikode', 'Wayanad', 'Kannur', 'Kasaragod'
]) as d;

-- Demo chain under Ernakulam, for testing logins (is_demo = true).
insert into public.units (id, parent_id, level, name, place, is_demo) values
  ('d-ernakulam-kochi', 'd-ernakulam', 'area', 'Kochi Area Committee', 'Kochi', true);
insert into public.units (id, parent_id, level, name, place, is_demo) values
  ('d-ernakulam-kochi-fort-kochi', 'd-ernakulam-kochi', 'local', 'Fort Kochi Local Committee', 'Fort Kochi', true);
insert into public.units (id, parent_id, level, name, place, is_demo) values
  ('d-ernakulam-kochi-fort-kochi-amaravathi', 'd-ernakulam-kochi-fort-kochi', 'branch', 'Amaravathi Branch', 'Amaravathi', true);

-- Demo members (fictional) on the test numbers 9000000001-9000000006.
with new_members as (
  insert into public.members (full_name, phone, occupation, member_since, home_branch_id, membership_number, is_demo)
  values
    ('M. K. Anil',    '919000000001', 'Advocate',      1988, 'd-ernakulam-kochi-fort-kochi-amaravathi', 'EKM-FK-1001', true),
    ('C. P. Lekha',   '919000000002', 'Teacher',       1994, 'd-ernakulam-kochi-fort-kochi-amaravathi', 'EKM-FK-1002', true),
    ('K. P. Deepa',   '919000000003', 'Journalist',    2001, 'd-ernakulam-kochi-fort-kochi-amaravathi', 'EKM-FK-1003', true),
    ('T. K. Manoj',   '919000000004', 'Coir worker',   2005, 'd-ernakulam-kochi-fort-kochi-amaravathi', 'EKM-FK-1004', true),
    ('V. K. Sindhu',  '919000000005', 'Nurse',         2010, 'd-ernakulam-kochi-fort-kochi-amaravathi', 'EKM-FK-1005', true),
    ('P. Shaji',      '919000000006', 'Fish worker',   2016, 'd-ernakulam-kochi-fort-kochi-amaravathi', 'EKM-FK-1006', true)
  returning id, phone
)
insert into public.seats (unit_id, member_id, role)
select case nm.phone
         when '919000000001' then 'state'
         when '919000000002' then 'd-ernakulam'
         when '919000000003' then 'd-ernakulam-kochi'
         when '919000000004' then 'd-ernakulam-kochi-fort-kochi'
         else 'd-ernakulam-kochi-fort-kochi-amaravathi'
       end,
       nm.id,
       case when nm.phone = '919000000006' then 'member' else 'secretary' end::public.committee_role
from new_members nm;
