-- Edappal's branches come under Thavanur Local Committee; the separate demo
-- Edappal Local Committee goes. Its people (Nasar included) join Thavanur
-- Local Committee as members.
update public.units set parent_id = 'd-malappuram-edappal-thavanur'
 where parent_id = 'd-malappuram-edappal-edappal';

insert into public.seats (unit_id, member_id, role)
select 'd-malappuram-edappal-thavanur', s.member_id, 'member'
  from public.seats s where s.unit_id = 'd-malappuram-edappal-edappal'
on conflict (unit_id, member_id) do nothing;

delete from public.units where id = 'd-malappuram-edappal-edappal' and is_demo;

update public.units set reported_membership = 1125 where id = 'd-malappuram-edappal-thavanur';
