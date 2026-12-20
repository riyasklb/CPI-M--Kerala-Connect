-- Demo data across Kerala for DYFI and SFI (is_demo = true), so the app
-- looks like it does in real use.
-- - Real: the State office-bearers (DYFI: M. Vijin, Chintha Jerome; SFI:
--   P. S. Sanjeev, M. Sivaprasad), the block / area names (the party's Area
--   Committees), places and colleges. Their phone numbers here are made up.
-- - Made up: everyone else (district and below), members, meetings, notes
--   and programmes. Demo phones are 916000xxxxxx.
-- Remove later with the cleanup at the end of this file (commented out).

do $$
declare
  d3 jsonb := '{"alappuzha":"alp","ernakulam":"ekm","idukki":"idk","kannur":"knr","kasaragod":"ksd","kollam":"klm","kottayam":"ktm","kozhikode":"kkd","malappuram":"mlp","palakkad":"pkd","pathanamthitta":"pta","thiruvananthapuram":"tvm","thrissur":"tsr","wayanad":"wyd"}';
  rec record;
  v_org text;
  v_top text;
  v_dist text;
  v_mid text;
  v_unit text;
  v_loc text;
  v_col text;
  v_slug text;
  v_n int;
  i int;
  j int;
begin
  perform setseed(0.2612);
  create temp sequence if not exists demo_phone start 1;

  -- ----------------------------------------------------------- helpers
  create or replace function pg_temp.dname() returns text language sql volatile as $f$
    select (array['A.','K.','P.','M.','T.','V.','C.','N.','R.','S.','E.','B.','J.','U.','O.','G.'])[1 + floor(random() * 16)::int]
           || ' ' ||
           (array['Arjun','Anagha','Rahul','Fathima','Nikhil','Aswathi','Muhammed','Sreelakshmi','Vishnu','Anjali',
                  'Shibin','Haritha','Jishnu','Nandana','Akhil','Sruthi','Rinshad','Devika','Abhijith','Amina',
                  'Sarath','Neethu','Adarsh','Hiba','Gokul','Athira','Faisal','Keerthana','Sanjay','Riya',
                  'Anas','Sneha','Jithin','Ameena','Midhun','Divya','Shameer','Lakshmi','Nithin','Shahana',
                  'Aravind','Nayana','Salman','Gopika','Vivek','Reshma','Ajmal','Krishnendu','Bibin','Sandra',
                  'Hrishikesh','Aysha','Dilshad','Parvathy','Linto','Jasna','Sooraj','Theertha','Fasil','Malavika'])[1 + floor(random() * 60)::int]
  $f$;

  create or replace function pg_temp.dperson(p_unit text, p_role text, p_name text default null) returns uuid
  language plpgsql volatile as $f$
  declare v uuid;
  begin
    insert into public.mass_org_people (full_name, phone, adult_confirmed, is_demo)
    values (coalesce(p_name, pg_temp.dname()), '916000' || lpad(nextval('demo_phone')::text, 6, '0'), true, true)
    returning id into v;
    insert into public.mass_org_roles (person_id, unit_id, role, started_on, is_demo)
    values (v, p_unit, p_role::public.mass_org_role, current_date - (200 + floor(random() * 500))::int, true);
    return v;
  end $f$;

  create or replace function pg_temp.dunit(p_id text, p_org text, p_parent text, p_level text, p_name text,
                                           p_kind text default 'place', p_place text default '', p_area text default null)
  returns text language plpgsql volatile as $f$
  begin
    insert into public.mass_org_units (id, org_id, parent_id, level_key, name, kind, place, party_unit_id, party_link_own, is_demo)
    values (p_id, p_org, p_parent, p_level, p_name, p_kind, p_place, p_area, p_area is not null, true)
    on conflict (id) do nothing;
    return p_id;
  end $f$;

  -- A held meeting with attendance (some away) and, sometimes, a note.
  create or replace function pg_temp.dmeeting(p_unit text, p_at timestamptz, p_note_chance float, p_venue text)
  returns void language plpgsql volatile as $f$
  declare
    v uuid; v_org text; v_exp int; v_away int; m float; v_mood text; v_sec uuid;
  begin
    select org_id into v_org from public.mass_org_units where id = p_unit;
    insert into public.mass_org_programmes (org_id, unit_id, kind, title, starts_at, venue, status, logged_at, is_demo)
    values (v_org, p_unit, 'meeting',
            case when (select level_key from public.mass_org_units where id = p_unit) = 'unit' then 'Unit meeting'
                 else 'Committee meeting' end,
            p_at, p_venue, 'held', p_at + interval '3 hours', true)
    returning id into v;
    insert into public.mass_org_attendance (programme_id, person_id, status, marked_at)
    select v, m2.person_id, case when random() < 0.25 then 'leave' else 'absent' end, p_at + interval '3 hours'
      from private.mo_meeting_people(v) m2
     where m2.role <> 'secretary' and random() < (0.08 + random() * 0.3);
    select count(*) into v_exp from private.mo_meeting_people(v);
    select count(*) into v_away from public.mass_org_attendance where programme_id = v;
    update public.mass_org_programmes set expected = v_exp, attended = v_exp - v_away, attendance_at = p_at + interval '3 hours'
     where id = v;
    if random() < p_note_chance then
      m := random();
      v_mood := case when m < 0.64 then 'good' when m < 0.92 then 'attention' else 'serious' end;
      select r.person_id into v_sec from public.mass_org_roles r
       where r.unit_id = p_unit and r.role = 'secretary' and r.ended_on is null limit 1;
      insert into public.mass_org_notes (programme_id, org_id, unit_id, mood, work_done, issues, help_needed,
                                         written_by, created_at, updated_at, is_demo)
      values (v, v_org, p_unit, v_mood,
        case v_org when 'dyfi' then (array[
          'Blood donation camp held with the district hospital; Hridayapoorvam lunch packets every Thursday.',
          'Anti-drug night march in all wards. Football tournament planned for the holidays.',
          'Membership renewal finished in most units. Career guidance class for PSC aspirants started.',
          'Cleaned the bus stand and the village pond. Youth convention fixed for next month.',
          'Helped families after the heavy rain: cleaning houses and collecting kits.'])[1 + floor(random() * 5)::int]
        else (array[
          'Fair fees for all: signature drive in the campus; memorandum given to the principal.',
          'Admission help desk ran for two weeks and helped first-year students with forms.',
          'Study class on the education policy held; campus film festival planned.',
          'Union election work started; class representatives meeting held.',
          'Membership campaign done in all classes; new members joined from first years.'])[1 + floor(random() * 5)::int] end,
        case v_mood when 'good' then ''
          else case v_org when 'dyfi' then (array[
            'Two units have not met for over a month; attendance at meetings is falling.',
            'Drug sale near the higher secondary school is rising; parents are worried.',
            'Youth from the coastal wards are leaving for jobs abroad; units are getting weak.',
            'Street lights and roads in the colony are bad; people want us to take it up.'])[1 + floor(random() * 4)::int]
          else (array[
            'The college has raised the semester fee without notice.',
            'Hostel seats are short; first years are paying high rent outside.',
            'Bus concession is not given to students on the new private buses.',
            'Lab and library are closed in the evenings; students want longer hours.'])[1 + floor(random() * 4)::int] end end,
        case when v_mood <> 'good' and random() < 0.45 then case v_org when 'dyfi' then (array[
            'Need the party area committee to help get the panchayat hall for the youth convention.',
            'Need a district leader to speak at the anti-drug convention.',
            'Need help to talk to the police about drug sale near the school.'])[1 + floor(random() * 3)::int]
          else (array[
            'Need the area committee to take the fee issue to the university.',
            'Need help to meet the RTO about the bus concession.',
            'Need the district committee to raise the hostel issue with the collector.'])[1 + floor(random() * 3)::int] end
          else '' end,
        v_sec, p_at + interval '4 hours', p_at + interval '4 hours', true);
    end if;
  end $f$;

  -- A programme of another type, held (with how many took part) or coming.
  create or replace function pg_temp.dprog(p_unit text, p_at timestamptz, p_venue text) returns void
  language plpgsql volatile as $f$
  declare
    v_org text; v_kind text; v_title text; v_camp uuid; v_held boolean := p_at < now(); v_att int; v_cnt int;
  begin
    select org_id into v_org from public.mass_org_units where id = p_unit;
    if v_org = 'dyfi' then
      v_kind := (array['blood_donation','anti_drug','study_class','arts_sports','service','cleaning','career','public_meeting','protest','membership'])[1 + floor(random() * 10)::int];
      v_title := case v_kind
        when 'blood_donation' then 'Blood donation camp'
        when 'anti_drug' then (array['Anti-drug awareness walk','No to drugs: night march'])[1 + floor(random() * 2)::int]
        when 'study_class' then (array['Study class: Bhagat Singh','Study class: the Constitution','Study class: jobs and the economy'])[1 + floor(random() * 3)::int]
        when 'arts_sports' then (array['Football tournament','Youth arts fest','Volleyball league'])[1 + floor(random() * 3)::int]
        when 'service' then (array['Hridayapoorvam: lunch at the district hospital','Rain relief: house cleaning','Food kits for elderly homes'])[1 + floor(random() * 3)::int]
        when 'cleaning' then (array['Clean-up drive at the bus stand','Pond cleaning','Beach cleaning'])[1 + floor(random() * 3)::int]
        when 'career' then (array['Career guidance class','PSC coaching','Resume and interview workshop'])[1 + floor(random() * 3)::int]
        when 'public_meeting' then (array['Youth convention','Public meeting: secular India'])[1 + floor(random() * 2)::int]
        when 'protest' then (array['March against unemployment','Protest against fuel price hike'])[1 + floor(random() * 2)::int]
        else 'Membership drive' end;
      if v_kind = 'blood_donation' and p_at >= timestamptz '2026-12-01' then v_camp := '09f9ca95-d35a-42e9-ac39-de01111ff0ce'; end if;
    else
      v_kind := (array['campus_campaign','protest','study_class','admission_help','union_election','arts_culture','student_issue','membership'])[1 + floor(random() * 8)::int];
      v_title := case v_kind
        when 'campus_campaign' then (array['Signature campaign on fees','Campus campaign: Fair fees for all'])[1 + floor(random() * 2)::int]
        when 'protest' then (array['March to the university','Protest against the fee hike'])[1 + floor(random() * 2)::int]
        when 'study_class' then (array['Study class: education policy','Study class: Independence, Democracy, Socialism'])[1 + floor(random() * 2)::int]
        when 'admission_help' then 'Admission help desk'
        when 'union_election' then 'College union election meeting'
        when 'arts_culture' then (array['Campus film festival','Poetry evening','Campus arts night'])[1 + floor(random() * 3)::int]
        when 'student_issue' then (array['Hostel issue: meeting with the principal','Bus concession issue','Library hours: memorandum'])[1 + floor(random() * 3)::int]
        else 'Membership campaign' end;
      if v_kind = 'campus_campaign' and p_at >= timestamptz '2026-12-01' then v_camp := '68198d1f-658b-4103-97c3-fe23822de98f'; end if;
    end if;
    v_att := case when v_kind in ('public_meeting','protest','union_election') then 60 + floor(random() * 240)::int
                  else 12 + floor(random() * 70)::int end;
    v_cnt := case when v_kind = 'blood_donation' then 8 + floor(random() * 30)::int end;
    insert into public.mass_org_programmes (org_id, unit_id, kind, title, starts_at, venue, campaign, campaign_id, status,
                                            going, attended, kind_count, outcome, logged_at, is_demo)
    values (v_org, p_unit, v_kind, v_title, p_at, p_venue,
            coalesce((select title from public.mass_org_campaigns where id = v_camp), ''), v_camp,
            case when v_held then 'held' else 'planned' end,
            case when v_held then 0 else floor(random() * 25)::int end,
            case when v_held then v_att end,
            case when v_held then v_cnt end,
            case when v_held then (array['Went well; good crowd from the ward.','Many new faces joined.','Good support from local people.','Less people than expected because of rain.'])[1 + floor(random() * 4)::int] else '' end,
            case when v_held then p_at + interval '5 hours' end, true);
  end $f$;

  -- ------------------------------------------------------ places / colleges
  create temp table _loc (area text primary key, loc1 text, loc2 text, col1 text, col2 text) on commit drop;
  insert into _loc values
    ('d-alappuzha-alappuzha','Punnapra','Mannancherry','SD College, Alappuzha','St. Joseph''s College for Women, Alappuzha'),
    ('d-alappuzha-cherthala','Pattanakkad','Thanneermukkom','SN College, Cherthala','St. Michael''s College, Cherthala'),
    ('d-alappuzha-kayamkulam','Krishnapuram','Pathiyoor','MSM College, Kayamkulam','Bishop Moore College, Mavelikara'),
    ('d-ernakulam-aluva','Edathala','Keezhmad','UC College, Aluva','St. Xavier''s College for Women, Aluva'),
    ('d-ernakulam-kalamassery','Eloor','Kangarappady','CUSAT, Kalamassery','Govt. Polytechnic, Kalamassery'),
    ('d-ernakulam-tripunithura','Udayamperoor','Maradu','Govt. Sanskrit College, Tripunithura','RLV College of Music and Fine Arts'),
    ('d-idukki-kattappana','Vandanmedu','Nedumkandam','Govt. College, Kattappana','MES College, Nedumkandam'),
    ('d-idukki-munnar','Devikulam','Marayoor','College of Engineering, Munnar',null),
    ('d-idukki-thodupuzha','Muttom','Karimannoor','Newman College, Thodupuzha','Al-Azhar College, Thodupuzha'),
    ('d-kannur-kannur','Pallikkunnu','Azhikode','Krishna Menon Women''s College, Kannur','SN College, Kannur'),
    ('d-kannur-payyanur','Ramanthali','Karivellur','Payyanur College','Sir Syed College, Taliparamba'),
    ('d-kannur-thalassery','Dharmadam','Kodiyeri','Govt. Brennen College, Thalassery','Nirmalagiri College, Kuthuparamba'),
    ('d-kasaragod-kanhangad','Ajanur','Pallikkara','Nehru Arts and Science College, Kanhangad',null),
    ('d-kasaragod-kasaragod','Chengala','Madhur','Govt. College, Kasaragod','LBS College of Engineering, Kasaragod'),
    ('d-kasaragod-nileshwar','Cheruvathur','Kayyur','EK Nayanar Govt. College, Elerithattu',null),
    ('d-kollam-karunagappally','Oachira','Thodiyoor','KSM DB College, Sasthamcotta',null),
    ('d-kollam-kollam','Eravipuram','Kilikollur','SN College, Kollam','TKM College of Engineering, Kollam'),
    ('d-kollam-punalur','Anchal','Karavaloor','SN College, Punalur','St. John''s College, Anchal'),
    ('d-kottayam-changanassery','Kurichy','Vazhappally','NSS Hindu College, Changanassery','SB College, Changanassery'),
    ('d-kottayam-kottayam','Ettumanoor','Kumaranalloor','CMS College, Kottayam','Baselius College, Kottayam'),
    ('d-kottayam-pala','Bharananganam','Ramapuram','St. Thomas College, Pala','Alphonsa College, Pala'),
    ('d-kozhikode-koyilandy','Chengottukavu','Nandi','Govt. Arts and Science College, Koyilandy',null),
    ('d-kozhikode-kozhikode','Elathur','Kunnamangalam','Malabar Christian College, Kozhikode','Govt. Arts and Science College, Meenchanda'),
    ('d-kozhikode-vadakara','Orkkatteri','Onchiyam','Govt. College, Madappally',null),
    ('d-malappuram-manjeri','Pandikkad','Karuvambram','NSS College, Manjeri','Govt. College, Malappuram'),
    ('d-malappuram-tirur','Thalakkad','Vettom','TM Govt. College, Tirur','Thunchan Memorial College, Tirur'),
    ('d-palakkad-chittur','Kozhinjampara','Nalleppilly','Govt. College, Chittur',null),
    ('d-palakkad-ottapalam','Lakkidi','Vaniyamkulam','NSS College, Ottapalam',null),
    ('d-palakkad-palakkad','Puduppariyaram','Olavakkode','Govt. Victoria College, Palakkad','Mercy College, Palakkad'),
    ('d-pathanamthitta-adoor','Pandalam','Enathu','NSS College, Pandalam','St. Cyril''s College, Adoor'),
    ('d-pathanamthitta-pathanamthitta','Konni','Omalloor','Catholicate College, Pathanamthitta','St. Thomas College, Kozhencherry'),
    ('d-pathanamthitta-thiruvalla','Kuttoor','Kaviyoor','Marthoma College, Thiruvalla',null),
    ('d-thiruvananthapuram-attingal','Chirayinkeezhu','Kilimanoor','Govt. College, Attingal','SN College, Varkala'),
    ('d-thiruvananthapuram-nedumangad','Aryanad','Vembayam','Govt. College, Nedumangad',null),
    ('d-thiruvananthapuram-neyyattinkara','Balaramapuram','Parassala','VTM NSS College, Dhanuvachapuram',null),
    ('d-thiruvananthapuram-thiruvananthapuram-city','Pettah','Kazhakkoottam','University College, Thiruvananthapuram','Govt. Arts College, Thiruvananthapuram'),
    ('d-thrissur-chalakudy','Koratty','Pariyaram','Panampilly Govt. College, Chalakudy','Christ College, Irinjalakuda'),
    ('d-thrissur-kodungallur','Methala','Eriyad','KKTM Govt. College, Pullut','MES Asmabi College, Vemballur'),
    ('d-thrissur-thrissur','Ollur','Peechi','Sree Kerala Varma College, Thrissur','St. Thomas College, Thrissur'),
    ('d-wayanad-kalpetta','Muttil','Meppadi','NMSM Govt. College, Kalpetta',null),
    ('d-wayanad-mananthavady','Panamaram','Thavinhal','Mary Matha Arts and Science College, Mananthavady',null),
    ('d-wayanad-sulthan-bathery','Ambalavayal','Meenangadi','St. Mary''s College, Sulthan Bathery',null);

  -- --------------------------------------------------------------- State
  -- DYFI: the 2026 Thrissur conference leadership. The sample secretary's
  -- term ends.
  update public.mass_org_roles set ended_on = current_date
   where unit_id = 'dyfi-kerala' and ended_on is null
     and person_id in (select id from public.mass_org_people where phone = '919000000151');
  if not exists (select 1 from public.mass_org_roles where unit_id = 'dyfi-kerala' and role = 'secretary' and ended_on is null) then
    perform pg_temp.dperson('dyfi-kerala', 'secretary', 'M. Vijin');
  end if;
  if not exists (select 1 from public.mass_org_roles where unit_id = 'dyfi-kerala' and role = 'president' and ended_on is null) then
    perform pg_temp.dperson('dyfi-kerala', 'president', 'Chintha Jerome');
  end if;
  if not exists (select 1 from public.mass_org_roles where unit_id = 'sfi-kerala' and role = 'president' and ended_on is null) then
    perform pg_temp.dperson('sfi-kerala', 'president', 'M. Sivaprasad');
  end if;

  -- ----------------------------------------------------------- districts
  for rec in select u.id from public.mass_org_units u where u.level_key = 'district' loop
    if not exists (select 1 from public.mass_org_roles where unit_id = rec.id and role = 'secretary' and ended_on is null) then
      perform pg_temp.dperson(rec.id, 'secretary');
    end if;
    if not exists (select 1 from public.mass_org_roles where unit_id = rec.id and role = 'president' and ended_on is null) then
      perform pg_temp.dperson(rec.id, 'president');
    end if;
  end loop;

  -- --------------------------------------------- blocks / areas and below
  for rec in
    select a.id area_id, replace(a.name, ' Area Committee', '') aname, a.parent_id dist,
           l.loc1, l.loc2, l.col1, l.col2
      from public.units a join _loc l on l.area = a.id
     where a.level = 'area'
  loop
    v_dist := d3 ->> replace(rec.dist, 'd-', '');
    v_slug := regexp_replace(lower(replace(rec.area_id, rec.dist || '-', '')), '[^a-z0-9]+', '-', 'g');
    foreach v_org in array array['dyfi', 'sfi'] loop
      -- The block / area: reuse one already linked to this party area.
      v_top := null;
      select u.id into v_top from public.mass_org_units u
       where u.org_id = v_org and u.party_unit_id = rec.area_id and u.level_key in ('block', 'area') limit 1;
      if v_top is null then
        v_top := pg_temp.dunit(v_org || '-' || v_dist || '-' || v_slug, v_org, v_org || '-' || v_dist,
                               case v_org when 'dyfi' then 'block' else 'area' end,
                               rec.aname || case v_org when 'dyfi' then ' Block Committee' else ' Area Committee' end,
                               'place', rec.aname, rec.area_id);
      end if;
      if exists (select 1 from public.mass_org_units where parent_id = v_top) then continue; end if;
      if not exists (select 1 from public.mass_org_roles where unit_id = v_top and role = 'secretary' and ended_on is null) then
        perform pg_temp.dperson(v_top, 'secretary');
        perform pg_temp.dperson(v_top, 'president');
        perform pg_temp.dperson(v_top, 'reporter');
      end if;
      for i in 1 .. 2 loop
        v_loc := case i when 1 then rec.loc1 else rec.loc2 end;
        v_mid := pg_temp.dunit(v_top || '-' || regexp_replace(lower(v_loc), '[^a-z0-9]+', '-', 'g'), v_org, v_top,
                               case v_org when 'dyfi' then 'mekhala' else 'local' end,
                               v_loc || case v_org when 'dyfi' then ' Mekhala Committee' else ' Local Committee' end,
                               'place', v_loc);
        perform pg_temp.dperson(v_mid, 'secretary');
        perform pg_temp.dperson(v_mid, 'president');
        if v_org = 'dyfi' then
          for j in 1 .. 3 loop
            v_unit := pg_temp.dunit(v_mid || '-' || (array['north','south','town'])[j], 'dyfi', v_mid, 'unit',
                                    v_loc || ' ' || (array['North','South','Town'])[j] || ' Unit', 'place', v_loc);
          end loop;
        else
          v_col := case i when 1 then rec.col1 else rec.col2 end;
          if v_col is not null then
            perform pg_temp.dunit(v_mid || '-campus', 'sfi', v_mid, 'unit', split_part(v_col, ',', 1) || ' Unit',
                                  'campus', v_col);
          end if;
          perform pg_temp.dunit(v_mid || '-unit', 'sfi', v_mid, 'unit', v_loc || ' Unit', 'place', v_loc);
        end if;
      end loop;
    end loop;
  end loop;

  -- Office-bearers and members of the new units.
  for rec in select u.id from public.mass_org_units u
              where u.is_demo and u.level_key = 'unit'
                and not exists (select 1 from public.mass_org_roles r where r.unit_id = u.id and r.ended_on is null) loop
    perform pg_temp.dperson(rec.id, 'secretary');
    perform pg_temp.dperson(rec.id, 'president');
    v_n := 6 + floor(random() * 9)::int;
    for i in 1 .. v_n loop
      perform pg_temp.dperson(rec.id, 'member');
    end loop;
  end loop;

  -- -------------------------------------------------- the last two months
  -- Committees (district and below, not the State) and units that have no
  -- meeting yet in the demo.
  for rec in select u.id, u.level_key, u.place, u.name from public.mass_org_units u
              where u.level_key <> 'state'
                and exists (select 1 from public.mass_org_roles r where r.unit_id = u.id and r.ended_on is null and r.role = 'secretary')
                and not exists (select 1 from public.mass_org_programmes p where p.unit_id = u.id and p.kind = 'meeting') loop
    -- About one meeting a month; a few have not met for two months.
    if random() < 0.85 then
      perform pg_temp.dmeeting(rec.id, now() - make_interval(days => 3 + floor(random() * 25)::int, hours => floor(random() * 6)::int),
                               case when rec.level_key = 'unit' then 0.45 else 0.75 end,
                               coalesce(nullif(rec.place, ''), rec.name));
    end if;
    if random() < 0.6 then
      perform pg_temp.dmeeting(rec.id, now() - make_interval(days => 32 + floor(random() * 25)::int, hours => floor(random() * 6)::int),
                               case when rec.level_key = 'unit' then 0.3 else 0.5 end,
                               coalesce(nullif(rec.place, ''), rec.name));
    end if;
    -- The next meeting, for some.
    if random() < 0.35 then
      insert into public.mass_org_programmes (org_id, unit_id, kind, title, starts_at, venue, status, going, is_demo)
      select u.org_id, u.id, 'meeting', case when u.level_key = 'unit' then 'Unit meeting' else 'Committee meeting' end,
             date_trunc('day', now()) + make_interval(days => 1 + floor(random() * 12)::int, hours => 12 + floor(random() * 2)::int),
             coalesce(nullif(u.place, ''), u.name), 'planned', floor(random() * 10)::int, true
        from public.mass_org_units u where u.id = rec.id;
    end if;
  end loop;

  -- Programmes of the units: 0 to 3 held in the last two months, and some coming.
  for rec in select u.id, u.place, u.name from public.mass_org_units u
              where u.is_demo and u.level_key = 'unit' loop
    v_n := floor(random() * 4)::int;
    for i in 1 .. v_n loop
      perform pg_temp.dprog(rec.id, now() - make_interval(days => 1 + floor(random() * 55)::int, hours => floor(random() * 8)::int),
                            coalesce(nullif(rec.place, ''), rec.name));
    end loop;
    if random() < 0.3 then
      perform pg_temp.dprog(rec.id, date_trunc('day', now()) + make_interval(days => 1 + floor(random() * 14)::int, hours => 10 + floor(random() * 8)::int),
                            coalesce(nullif(rec.place, ''), rec.name));
    end if;
  end loop;
end $$;

-- Cleanup (run by hand when the demo is no longer needed):
-- delete from public.mass_org_notes where is_demo;
-- delete from public.mass_org_programmes where is_demo;
-- delete from public.mass_org_roles where is_demo;
-- delete from public.mass_org_people p where p.is_demo and not exists (select 1 from public.mass_org_roles r where r.person_id = p.id);
-- delete from public.mass_org_units u where u.is_demo and not exists (select 1 from public.mass_org_roles r where r.unit_id = u.id);
