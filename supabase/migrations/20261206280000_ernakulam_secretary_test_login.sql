-- Test login 9000000002 signs in as the Ernakulam District Committee
-- Secretary (S. Satheesh).
update public.members m
   set phone = '919000000002',
       user_id = (select id from auth.users where phone = '919000000002'),
       updated_at = now()
  from public.seats s
 where s.member_id = m.id and s.unit_id = 'd-ernakulam' and s.role = 'secretary';
