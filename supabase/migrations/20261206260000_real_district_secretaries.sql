-- The district committee secretaries in the demo data become the real ones
-- (as published on cpimkerala.org and already in public_leaders), so the
-- app shows one secretary per district everywhere.
--
-- Their phone becomes the district committee office's number (the made-up
-- mobiles go), so "call the secretary" reaches the real office.
-- Nothing in the circular history is credited to them by name: those demo
-- steps stay with the committee only.

update public.members m
   set full_name = pl.name,
       phone = '91' || substr(regexp_replace(u.office_phone, '[^0-9]', '', 'g'), 2),
       updated_at = now()
  from public.seats s
  join public.units u on u.id = s.unit_id and u.level = 'district'
  join public.public_leaders pl on pl.unit_id = u.id and pl.grp = 'district'
 where s.member_id = m.id
   and s.role = 'secretary'
   and m.user_id is null
   and coalesce(u.office_phone, '') <> '';

update public.circular_events e
   set member_id = null
  from public.seats s
  join public.units u on u.id = s.unit_id and u.level = 'district'
 where e.member_id = s.member_id
   and s.role = 'secretary'
   and e.kind in ('read', 'acknowledged', 'acted_on', 'reopened');

update public.circular_targets t
   set responded_by = null
  from public.seats s
  join public.units u on u.id = s.unit_id and u.level = 'district'
 where t.responded_by = s.member_id
   and s.role = 'secretary';
