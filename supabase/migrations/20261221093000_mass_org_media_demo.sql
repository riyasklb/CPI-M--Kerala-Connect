-- Demo posts for DYFI / SFI Media (is_demo). Posters are original pictures
-- made for the demo, stored as <committee>/demo-<name>.png in the
-- mass-org-media bucket. State posts are by made-up State media admins, not
-- by the real State leaders. Opened / shared is filled in for made-up people
-- only, so real logins still see the posts as new.
do $$
declare
  v_dyfi_admin uuid;
  v_sfi_admin uuid;
  p record;
  v_id uuid;
begin
  perform setseed(0.1221);

  -- Made-up media admins for the two State committees (members of a unit).
  insert into public.mass_org_people (full_name, phone, adult_confirmed, is_demo)
  values ('S. Hrishikesh', '916000900001', true, true) returning id into v_dyfi_admin;
  insert into public.mass_org_roles (person_id, unit_id, role, started_on, is_demo)
  select v_dyfi_admin, u.id, 'member', current_date - 300, true from public.mass_org_units u
   where u.org_id = 'dyfi' and u.level_key = 'unit' and u.is_demo order by u.id limit 1;
  insert into public.mass_org_media_admins (unit_id, person_id, given_by, given_at, is_demo)
  select 'dyfi-kerala', v_dyfi_admin, r.person_id, now() - interval '40 days', true
    from public.mass_org_roles r where r.unit_id = 'dyfi-kerala' and r.role = 'secretary' and r.ended_on is null;

  insert into public.mass_org_people (full_name, phone, adult_confirmed, is_demo)
  values ('N. Gopika', '916000900002', true, true) returning id into v_sfi_admin;
  insert into public.mass_org_roles (person_id, unit_id, role, started_on, is_demo)
  select v_sfi_admin, u.id, 'member', current_date - 300, true from public.mass_org_units u
   where u.org_id = 'sfi' and u.level_key = 'unit' and u.is_demo order by u.id limit 1;
  insert into public.mass_org_media_admins (unit_id, person_id, given_by, given_at, is_demo)
  select 'sfi-kerala', v_sfi_admin, r.person_id, now() - interval '40 days', true
    from public.mass_org_roles r where r.unit_id = 'sfi-kerala' and r.role = 'secretary' and r.ended_on is null;

  create temp table _posts (unit_id text, kind text, image text, caption text, days numeric, author uuid) on commit drop;
  insert into _posts values
    ('dyfi-kerala', 'poster', 'drop_of_life',
     E'Drop of life: blood donation camps in every unit, 1 December to 31 January.\nOne pint can save three lives. Talk to your unit secretary to give blood.\n#DropOfLife', 19.3, v_dyfi_admin),
    ('sfi-kerala', 'poster', 'fair_fees',
     E'Fair fees for all. No to the fee hike in self-financing colleges.\nSign the memorandum in your campus this week.\n#FairFeesForAll', 18.6, v_sfi_admin),
    ('sfi-kerala', 'poster', 'help_desk',
     E'SFI help desks for students: forms, scholarships, hostel and bus concession. Free, and open to every student.', 25.2, v_sfi_admin),
    ('dyfi-kerala', 'poster', 'no_drugs',
     E'Say no to drugs. Night march in every block this Saturday at 7 pm. Bring a torch, bring a friend.', 5.8, v_dyfi_admin),
    ('dyfi-mlp', 'poster', 'convention', E'Malappuram district youth convention on 28 December, 10 am. Jobs, education, a secular India. All youth are invited.', 2.9, null),
    ('dyfi-mlp-edappal', 'poster', 'football', E'Sevens football cup, 26 to 29 December at Edappal. One team from every unit; register with your unit secretary.', 1.2, null),
    ('sfi-mlp', 'poster', 'film', E'Campus film festival: send your short film by 5 January. The best films are screened in every campus.', 3.7, null),
    ('dyfi-ekm', 'notice', null, E'Rain relief: volunteers needed this Sunday to clean houses in the low-lying wards. Meet at the block office at 7 am.', 8.4, null),
    ('dyfi-knr', 'notice', null, E'Hridayapoorvam: lunch packets for the district hospital every day this week. Units, send your list to the block.', 4.2, null),
    ('sfi-tvm', 'notice', null, E'University exam timetable changed. Check the new dates on the university site and tell your classmates.', 6.1, null),
    ('sfi-tsr', 'notice', null, E'Campus union election meetings in every college this week. Class representatives, please attend.', 2.3, null);

  for p in select * from _posts loop
    insert into public.mass_org_posts (org_id, unit_id, kind, caption, image_path, created_by, created_at, is_demo)
    select u.org_id, u.id, p.kind, p.caption,
           case when p.image is not null then u.id || '/demo-' || p.image || '.png' end,
           coalesce(p.author, (select r.person_id from public.mass_org_roles r
                                where r.unit_id = u.id and r.role = 'secretary' and r.ended_on is null limit 1)),
           now() - make_interval(secs => (p.days * 86400)::int), true
      from public.mass_org_units u where u.id = p.unit_id
    returning id into v_id;

    -- Who opened and shared: each block / area has its own rate, so the tree
    -- shows strong and weak committees.
    with aud as (
      select t.person_id, t.unit_id, u.ancestors,
             0.35 + 0.65 * ((('x' || substr(md5(coalesce(u.ancestors[3], u.id)), 1, 6))::bit(24)::int) / 16777215.0) f
        from private.mo_tree_people(p.unit_id) t
        join public.mass_org_units u on u.id = t.unit_id
        join public.mass_org_people pe on pe.id = t.person_id
       where pe.user_id is null),
    roll as (select person_id, f, random() r from aud)
    insert into public.mass_org_post_events (post_id, person_id, kind, channel, created_at)
    select v_id, person_id, k.kind, case when k.kind = 'shared' then (array['whatsapp','whatsapp','whatsapp','status','facebook'])[1 + floor(random() * 5)::int] end,
           least(now() - interval '5 minutes', (select created_at from public.mass_org_posts where id = v_id) + make_interval(mins => (30 + random() * 2000)::int))
      from roll, lateral (values ('opened'), ('shared')) k(kind)
     where (k.kind = 'opened' and r < 0.85 * f) or (k.kind = 'shared' and r < 0.5 * f);
  end loop;
end $$;

-- Remove the demo media:
-- delete from public.mass_org_posts where is_demo;
-- delete from public.mass_org_media_admins where is_demo;
-- delete from public.mass_org_roles where person_id in (select id from public.mass_org_people where phone in ('916000900001','916000900002'));
-- delete from public.mass_org_people where phone in ('916000900001','916000900002');
-- and the demo-*.png files in the mass-org-media bucket.
