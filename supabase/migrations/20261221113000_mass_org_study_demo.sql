-- First material for the DYFI and SFI Study libraries (is_demo). History
-- entries are checked facts with their sources; links point to public pages;
-- the class notes are short practical guides written for the demo. Added by
-- the made-up State media / study admins (S. Hrishikesh, N. Gopika), who are
-- also named State study admins here.
do $$
declare
  v_dyfi uuid := (select id from public.mass_org_people where phone = '916000900001');
  v_sfi uuid := (select id from public.mass_org_people where phone = '916000900002');
begin
  insert into public.mass_org_study_admins (unit_id, person_id, given_at, is_demo)
  values ('dyfi-kerala', v_dyfi, now() - interval '40 days', true),
         ('sfi-kerala', v_sfi, now() - interval '40 days', true)
  on conflict do nothing;

  insert into public.mass_org_study_items
    (org_id, unit_id, section, kind, subtype, title, author, description, body, source, language, year, topics,
     link_url, event_date, place, status, submitted_by, created_by, published_at, featured_on, read_minutes, is_demo)
  values
  -- ------------------------------------------------------------- DYFI
  ('dyfi', 'dyfi-kerala', 'history', 'event', 'event', 'DYFI is formed at Sarabha village, Ludhiana', '',
   'The founding conference of the Democratic Youth Federation of India.',
   'The first all-India conference met from 1 to 3 November 1980 at Sarabha village in Ludhiana, Punjab, the village of the Ghadar martyr Kartar Singh Sarabha, and adopted the constitution and programme of the new organisation. DYFI counts 3 November 1980 as its founding day.',
   'People''s Democracy, 9 November 2003 ("DYFI: From Ludhiana To Amritsar"); Wikipedia, Democratic Youth Federation of India',
   'en', 1980, '{DYFI,history,founding}', null, '1980-11-03', 'Sarabha, Ludhiana', 'approved', v_dyfi, v_dyfi,
   now() - interval '30 days', null, 2, true),
  ('dyfi', 'dyfi-kerala', 'history', 'event', 'event', 'Kerala State conference, Thrissur', '',
   'The State conference of August 2026.',
   'The DYFI Kerala State conference was held at Thrissur in August 2026. It elected M. Vijin as State secretary, Chintha Jerome as president and R. Rahul as treasurer.',
   'News reports of the conference, August 2026', 'en', 2026, '{DYFI,Kerala,conference}', null, null, 'Thrissur',
   'approved', v_dyfi, v_dyfi, now() - interval '20 days', null, 1, true),
  ('dyfi', 'dyfi-kerala', 'books', 'link', 'classic', 'Why I am an Atheist', 'Bhagat Singh',
   'Written in Lahore jail on 5–6 October 1930. One of the most read texts in youth study classes.', '',
   'Marxists Internet Archive', 'en', 1930, '{Bhagat Singh,classic,study class}',
   'https://www.marxists.org/archive/bhagat-singh/1930/10/05.htm', null, '', 'approved', v_dyfi, v_dyfi,
   now() - interval '14 days', null, 25, true),
  ('dyfi', 'dyfi-kerala', 'books', 'link', 'public_data', 'The Constitution of India', 'Government of India',
   'The full text, in English, Malayalam and other languages, from the Legislative Department.', '',
   'Legislative Department, Ministry of Law and Justice', 'en', 2024, '{constitution,rights,secularism}',
   'https://legislative.gov.in/document-category/constitution-of-india/', null, '', 'approved', v_dyfi, v_dyfi,
   now() - interval '12 days', null, null, true),
  ('dyfi', 'dyfi-kerala', 'learning', 'text', 'class_notes', 'How to run a unit meeting in 45 minutes', '',
   'A simple order for unit meetings, from calling it to writing the note.',
   E'1. Call it at least two days before, with the date, time, place and the main points.\n2. Start on time. Mark who came in the app before you begin.\n3. Report (10 minutes): what the unit did since the last meeting, programme by programme.\n4. Discussion (15 minutes): every member says one thing. Keep it to the points.\n5. Decisions (10 minutes): who does what, by when. Write the names.\n6. Next programme (5 minutes): date, place, who brings people.\n7. After the meeting the secretary writes how things are going in the app (Going well / Needs attention / Serious) and any help needed.',
   '', 'en', 2026, '{meetings,organisation,unit}', null, null, '', 'approved', v_dyfi, v_dyfi,
   now() - interval '6 days', current_date, 4, true),
  ('dyfi', 'dyfi-kerala', 'learning', 'text', 'training', 'Organising a blood donation camp: a checklist', '',
   'For units taking part in Drop of life.',
   E'Two weeks before: fix the date with the blood bank of the nearest government hospital; book a hall with fans and water.\nOne week before: list donors and check the age, weight and health rules with the blood bank; tell each donor the day before to eat and sleep well.\nOn the day: register each donor; the blood bank team does the checks; keep juice and snacks; thank every donor.\nAfter: add what happened in the app with the number who gave blood; share one photo without faces of anyone who did not agree.',
   '', 'en', 2026, '{blood donation,Drop of life,checklist}', null, null, '', 'approved', v_dyfi, v_dyfi,
   now() - interval '9 days', null, 3, true),
  ('dyfi', 'dyfi-kerala', 'news', 'link', 'website', 'DYFI Kerala website', 'DYFI Kerala State Committee',
   'News, statements and programmes of the State committee.', '', 'dyfikerala.com', 'ml', 2026, '{DYFI,news}',
   'https://dyfikerala.com', null, '', 'approved', v_dyfi, v_dyfi, now() - interval '25 days', null, null, true),

  -- -------------------------------------------------------------- SFI
  ('sfi', 'sfi-kerala', 'history', 'event', 'event', 'SFI is formed at Thiruvananthapuram', '',
   'The first all-India conference of the Students'' Federation of India.',
   'Delegates from student federations across India met from 27 to 30 December 1970 at the Tagore Centenary Hall, Thiruvananthapuram, and founded the Students'' Federation of India. C. Bhaskaran was elected president and Biman Bose general secretary. SFI counts 30 December 1970 as its founding day.',
   'People''s Democracy, 26 September 2010; Wikipedia, Students'' Federation of India', 'en', 1970,
   '{SFI,history,founding}', null, '1970-12-30', 'Thiruvananthapuram', 'approved', v_sfi, v_sfi,
   now() - interval '30 days', null, 2, true),
  ('sfi', 'sfi-kerala', 'history', 'event', 'event', 'Golden jubilee concludes in Thiruvananthapuram', '',
   'Fifty years of SFI.',
   'SFI completed fifty years on 30 December 2020. The concluding ceremony of the golden jubilee was held in Thiruvananthapuram, where the first conference had met.',
   'People''s Democracy, 17 January 2021 ("50 Years of Study, Struggle & Sacrifice")', 'en', 2020,
   '{SFI,history,jubilee}', null, '2020-12-30', 'Thiruvananthapuram', 'approved', v_sfi, v_sfi,
   now() - interval '22 days', null, 1, true),
  ('sfi', 'sfi-kerala', 'history', 'event', 'event', '18th All India Conference, Kozhikode', '',
   'June 2025.',
   'The 18th All India Conference of SFI was held at Kozhikode from 27 to 30 June 2025. It elected Adarsh M. Saji as president and Srijan Bhattacharyya as general secretary.',
   'Indian Express, 30 June 2025; Wikipedia, Students'' Federation of India', 'en', 2025, '{SFI,conference}',
   null, '2025-06-30', 'Kozhikode', 'approved', v_sfi, v_sfi, now() - interval '18 days', null, 1, true),
  ('sfi', 'sfi-kerala', 'books', 'link', 'public_data', 'The Constitution of India', 'Government of India',
   'The full text, in English, Malayalam and other languages, from the Legislative Department.', '',
   'Legislative Department, Ministry of Law and Justice', 'en', 2024, '{constitution,rights,education}',
   'https://legislative.gov.in/document-category/constitution-of-india/', null, '', 'approved', v_sfi, v_sfi,
   now() - interval '12 days', null, null, true),
  ('sfi', 'sfi-kerala', 'books', 'link', 'classic', 'Why I am an Atheist', 'Bhagat Singh',
   'Written in Lahore jail on 5–6 October 1930.', '', 'Marxists Internet Archive', 'en', 1930,
   '{Bhagat Singh,classic,study circle}', 'https://www.marxists.org/archive/bhagat-singh/1930/10/05.htm', null, '',
   'approved', v_sfi, v_sfi, now() - interval '10 days', null, 25, true),
  ('sfi', 'sfi-kerala', 'learning', 'text', 'class_notes', 'Starting a study circle in your campus', '',
   'Six steps for a weekly study circle that lasts.',
   E'1. Fix one day and one hour every week, and one place (a classroom after hours, the library lawn).\n2. Keep it small: 8 to 15 students. Start a second circle when it grows.\n3. Choose one short reading for each week and share it in the app two days before.\n4. One student opens with 5 minutes on the reading; everyone else asks or adds.\n5. End with one question to think about for next week.\n6. Mark the study class as a programme in the app, so the area committee sees it.',
   '', 'en', 2026, '{study circle,campus,organisation}', null, null, '', 'approved', v_sfi, v_sfi,
   now() - interval '5 days', current_date, 4, true),
  ('sfi', 'sfi-kerala', 'learning', 'text', 'study_aid', 'Fair fees for all: points for campus meetings', '',
   'For speakers at campus meetings in the Fair fees for all campaign.',
   E'Ask the college for its fee structure in writing and compare it with last year.\nCollect what students actually pay: tuition, special fees, hostel, exam fees.\nFind out which scholarships students can claim and whether they are paid on time.\nWrite the memorandum to the principal with the figures, signed by students of every class.\nReport the result back in the next campus meeting.',
   '', 'en', 2026, '{fees,campaign,campus}', null, null, '', 'approved', v_sfi, v_sfi,
   now() - interval '8 days', null, 3, true),
  ('sfi', 'sfi-kerala', 'news', 'link', 'website', 'SFI Central Executive Committee website', 'SFI CEC',
   'News, statements and campaigns of the all-India committee.', '', 'sficec.in', 'en', 2026, '{SFI,news}',
   'https://sficec.in', null, '', 'approved', v_sfi, v_sfi, now() - interval '25 days', null, null, true);
end $$;

-- Remove: delete from public.mass_org_study_items where is_demo;
--         delete from public.mass_org_study_admins where is_demo;
