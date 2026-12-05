-- Same demo names as in the app.
update public.members set full_name = 'K. Anil'       where phone = '919000000001' and is_demo;
update public.members set full_name = 'M. K. Shalini' where phone = '919000000002' and is_demo;
update public.members set full_name = 'K. P. Deepa'   where phone = '919000000003' and is_demo;
update public.members set full_name = 'E. Harikumar'  where phone = '919000000004' and is_demo;
update public.members set full_name = 'K. P. Jaseena' where phone = '919000000005' and is_demo;
update public.members set full_name = 'P. Shaji'      where phone = '919000000006' and is_demo;

-- Kochi Area Committee member (not the secretary) on 9000000007.
with m as (
  insert into public.members (full_name, phone, occupation, member_since, home_branch_id, membership_number, is_demo)
  values ('P. Pradeep', '919000000007', 'Trade union worker', 1999,
          'd-ernakulam-kochi-fort-kochi-amaravathi', 'EKM-FK-1007', true)
  returning id
)
insert into public.seats (unit_id, member_id, role)
select 'd-ernakulam-kochi', id, 'member' from m;
