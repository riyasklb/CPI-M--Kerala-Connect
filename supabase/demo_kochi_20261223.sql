-- DEV ONLY, never on live: made-up committees, branches and members for the
-- Kochi Area Committee, so that every ward and both panchayats have a branch.
-- All marked is_demo, membership numbers KL-80001 on. Safe to run again.
do $demo$
declare
  x record; i int; n int := 0; mid uuid; uid text; loc text; male boolean;
  as_secretary public.seats.role%type := 'secretary';
  as_member public.seats.role%type := 'member';
  men text[] := array['Rajan','Suresh','Joseph','Shaji','Noushad','Prakasan','George','Manoj','Ashraf','Biju','Hamza','Vinod','Sajeevan','Antony','Saleem','Dinesan','Ratheesh','Basheer','Pradeep','Xavier'];
  women text[] := array['Leela','Shobhana','Mary','Sumathi','Amina','Bindu','Radha','Sheeba','Geetha','Remya','Naseema','Usha','Jessy','Sindhu','Ambili','Latha','Preetha','Athira','Celin','Nisha'];
  ini text[] := array['A.','K.','P. K.','M.','V. S.','T.','C. A.','N.','E. K.','S.','K. J.','P.'];
  jobs text[] := array['Fisherman','Driver','Teacher','Tailor','Shopkeeper','Electrician','Headload worker','Nurse','Boat worker','Carpenter','Accountant','Homemaker'];
begin
  insert into public.units (id, parent_id, level, name, place, is_demo, reported_membership) values
    ('d-ernakulam-kochi-kumbalangi','d-ernakulam-kochi','local','Kumbalangi Local Committee','Kumbalangi',true,30),
    ('d-ernakulam-kochi-chellanam','d-ernakulam-kochi','local','Chellanam Local Committee','Chellanam',true,40)
  on conflict (id) do nothing;
  for x in select * from (values
    ('fort-kochi','Kalvathy'),('fort-kochi','Earavely'),
    ('mattancherry','Karippalam'),('mattancherry','Kochangadi'),('mattancherry','Cheralayi'),('mattancherry','Panayapilly'),
    ('thoppumpady','Karuvelippady'),('thoppumpady','Thoppumpady'),('thoppumpady','Tharebhagam'),('thoppumpady','Chullikkal'),('thoppumpady','Nazareth'),
    ('palluruthy','Pullardesam'),('palluruthy','Mundamveli'),('palluruthy','Manassery'),('palluruthy','Mulamkuzhi'),
    ('kumbalangi','Kumbalangi North'),('kumbalangi','Kallancherry'),('kumbalangi','Kumbalangi South'),
    ('chellanam','Cheriyakadavu'),('chellanam','Kannamaly'),('chellanam','Kandakkadavu'),('chellanam','Chellanam')) v(l, nm)
  loop
    loc := 'd-ernakulam-kochi-' || x.l;
    uid := loc || '-' || replace(lower(x.nm), ' ', '-');
    insert into public.units (id, parent_id, level, name, place, is_demo, reported_membership)
    values (uid, loc, 'branch', x.nm || ' Branch', x.nm, true, 10) on conflict (id) do nothing;
    for i in 1..10 loop
      n := n + 1;
      male := (n * 7) % 10 < 6;
      mid := md5('demo-kochi-' || n)::uuid;
      insert into public.members (id, full_name, phone, occupation, member_since, home_branch_id, membership_number, is_demo, birth_date, gender)
      values (mid, ini[1 + (n * 5) % 12] || ' ' || case when male then men[1 + (n * 3 + n / 20) % 20] else women[1 + (n * 3 + n / 20) % 20] end,
              '91500001' || lpad(n::text, 4, '0'), jobs[1 + (n * 5 + n / 12) % 12], 1988 + (n * 11) % 34, uid, 'KL-8' || lpad(n::text, 4, '0'), true,
              date '1962-03-10' + ((n * 397) % 13000), case when male then 'male' else 'female' end)
      on conflict (id) do nothing;
      insert into public.seats (unit_id, member_id, role) values (uid, mid, case when i = 1 then as_secretary else as_member end)
      on conflict (unit_id, member_id) do nothing;
      if i = 1 then
        insert into public.seats (unit_id, member_id, role) values (loc, mid, as_member) on conflict (unit_id, member_id) do nothing;
      end if;
      if i = 2 and x.nm in ('Kumbalangi North', 'Chellanam') then
        insert into public.seats (unit_id, member_id, role) values (loc, mid, as_secretary) on conflict (unit_id, member_id) do nothing;
        insert into public.seats (unit_id, member_id, role) values ('d-ernakulam-kochi', mid, as_member) on conflict (unit_id, member_id) do nothing;
      end if;
    end loop;
  end loop;
end $demo$;
