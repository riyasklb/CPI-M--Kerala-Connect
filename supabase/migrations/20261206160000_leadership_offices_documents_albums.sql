-- Public information from cpimkerala.org (Leadership, Contact, Documents,
-- Photo gallery pages, December 2026): the leadership by body, each
-- district committee's office and secretary, key party documents and the
-- latest photo albums. Names are as the party lists them; album titles
-- are short summaries in our own words.

alter table public.public_leaders drop constraint public_leaders_scope_check;
alter table public.public_leaders add column grp text not null default 'top';
alter table public.public_leaders add column unit_id text references public.units (id) on delete set null;
alter table public.public_leaders add constraint public_leaders_grp_check
  check (grp in ('top', 'public_office', 'pb', 'secretariat', 'control_commission', 'district'));
create index public_leaders_grp_idx on public.public_leaders (grp, sort_order);
create index public_leaders_unit_id_idx on public.public_leaders (unit_id);

update public.public_leaders
   set role = 'Leader of the Opposition, Kerala Assembly',
       role_ml = 'പ്രതിപക്ഷ നേതാവ്, കേരള നിയമസഭ'
 where name = 'Pinarayi Vijayan';

insert into public.public_leaders (grp, name, name_ml, role, role_ml, scope, sort_order) values
  ('public_office', 'Pinarayi Vijayan', 'പിണറായി വിജയൻ',
   'Leader of the Opposition, Kerala Legislative Assembly (since 18 May 2026)',
   'പ്രതിപക്ഷ നേതാവ്, കേരള നിയമസഭ (2026 മെയ് 18 മുതൽ)', 'state', 1),
  ('pb', 'M. A. Baby', 'എം എ ബേബി', 'General Secretary', 'ജനറൽ സെക്രട്ടറി', 'national', 1),
  ('pb', 'Pinarayi Vijayan', 'പിണറായി വിജയൻ', 'Polit Bureau member', 'പോളിറ്റ് ബ്യൂറോ അംഗം', 'national', 2),
  ('pb', 'A. Vijayaraghavan', 'എ. വിജയരാഘവൻ', 'Polit Bureau member', 'പോളിറ്റ് ബ്യൂറോ അംഗം', 'national', 3),
  ('pb', 'M. V. Govindan', 'എം.വി. ഗോവിന്ദൻ മാസ്റ്റർ', 'Polit Bureau member', 'പോളിറ്റ് ബ്യൂറോ അംഗം', 'national', 4),
  ('secretariat', 'M. V. Govindan', 'എം വി ഗോവിന്ദൻ', 'State Secretary', 'സംസ്ഥാന സെക്രട്ടറി', 'state', 1),
  ('secretariat', 'Pinarayi Vijayan', 'പിണറായി വിജയൻ', '', '', 'state', 2),
  ('secretariat', 'E. P. Jayarajan', 'ഇ.പി. ജയരാജൻ', '', '', 'state', 3),
  ('secretariat', 'K. K. Shailaja', 'കെ.കെ. ശൈലജ', '', '', 'state', 4),
  ('secretariat', 'T. M. Thomas Isaac', 'ടി.എം. തോമസ് ഐസക്', '', '', 'state', 5),
  ('secretariat', 'T. P. Ramakrishnan', 'ടി.പി. രാമകൃഷ്ണൻ', '', '', 'state', 6),
  ('secretariat', 'P. Rajeev', 'പി. രാജീവ്', '', '', 'state', 7),
  ('secretariat', 'K. N. Balagopal', 'കെ.എൻ. ബാലഗോപാൽ', '', '', 'state', 8),
  ('secretariat', 'P. K. Biju', 'പി.കെ. ബിജു', '', '', 'state', 9),
  ('secretariat', 'M. Swaraj', 'എം. സ്വരാജ്', '', '', 'state', 10),
  ('secretariat', 'V. N. Vasavan', 'വി.എൻ. വാസവൻ', '', '', 'state', 11),
  ('secretariat', 'K. K. Jayachandran', 'കെ.കെ. ജയചന്ദ്രൻ', '', '', 'state', 12),
  ('secretariat', 'Saji Cherian', 'സജി ചെറിയാൻ', '', '', 'state', 13),
  ('secretariat', 'Puthalath Dinesan', 'പുത്തലത്ത് ദിനേശൻ', '', '', 'state', 14),
  ('secretariat', 'Muhammad Riyas', 'മുഹമ്മദ് റിയാസ്', '', '', 'state', 15),
  ('secretariat', 'M. V. Jayarajan', 'എം വി ജയരാജൻ', '', '', 'state', 16),
  ('secretariat', 'C. N. Mohanan', 'സി എൻ മോഹനൻ', '', '', 'state', 17),
  ('secretariat', 'P. Jayarajan', 'പി ജയരാജൻ', '', '', 'state', 18),
  ('secretariat', 'M. B. Rajesh', 'എം.ബി രാജേഷ്', '', '', 'state', 19),
  ('secretariat', 'V. Sivankutty', 'വി ശിവൻകുട്ടി', '', '', 'state', 20),
  ('secretariat', 'John Brittas', 'ജോൺ ബ്രിട്ടാസ്', '', '', 'state', 21),
  ('control_commission', 'K. H. Babujan', 'കെ എച്ച് ബാബുജാൻ', 'Chairman', 'ചെയർമാൻ', 'state', 1),
  ('control_commission', 'C. Ajayakumar', 'സി. അജയകുമാർ', '', '', 'state', 2),
  ('control_commission', 'Adv. Pushpa Das', 'അഡ്വ. പുഷ്പ ദാസ്', '', '', 'state', 3),
  ('control_commission', 'P. Mammikutty', 'പി മമ്മിക്കുട്ടി', '', '', 'state', 4),
  ('control_commission', 'T. K. Vasu', 'ടി കെ വാസു', '', '', 'state', 5);

insert into public.public_leaders (grp, unit_id, name, name_ml, role, role_ml, scope, sort_order) values
  ('district', 'd-thiruvananthapuram', 'V. Joy', 'വി ജോയ്', 'District Secretary', 'ജില്ലാ സെക്രട്ടറി', 'state', 1),
  ('district', 'd-kollam', 'S. Sudevan', 'എസ്.സുദേവൻ', 'District Secretary', 'ജില്ലാ സെക്രട്ടറി', 'state', 2),
  ('district', 'd-pathanamthitta', 'Raju Abraham', 'രാജു എബ്രഹാം', 'District Secretary', 'ജില്ലാ സെക്രട്ടറി', 'state', 3),
  ('district', 'd-alappuzha', 'R. Nasar', 'ആർ.നാസർ', 'District Secretary', 'ജില്ലാ സെക്രട്ടറി', 'state', 4),
  ('district', 'd-kottayam', 'T. R. Raghunathan', 'ടി ആർ രഘുനാഥൻ', 'District Secretary', 'ജില്ലാ സെക്രട്ടറി', 'state', 5),
  ('district', 'd-idukki', 'C. V. Varghese', 'സി. വി വർഗീസ്', 'District Secretary', 'ജില്ലാ സെക്രട്ടറി', 'state', 6),
  ('district', 'd-ernakulam', 'S. Satheesh', 'എസ് സതീഷ്', 'District Secretary', 'ജില്ലാ സെക്രട്ടറി', 'state', 7),
  ('district', 'd-thrissur', 'K. V. Abdulkhader', 'കെ.വി. അബ്ദുൾഖാദർ', 'District Secretary', 'ജില്ലാ സെക്രട്ടറി', 'state', 8),
  ('district', 'd-palakkad', 'V. Chenthamarakshan', 'വി ചെന്താമരാക്ഷൻ', 'District Secretary', 'ജില്ലാ സെക്രട്ടറി', 'state', 9),
  ('district', 'd-malappuram', 'V. P. Anil', 'വി പി അനിൽ', 'District Secretary', 'ജില്ലാ സെക്രട്ടറി', 'state', 10),
  ('district', 'd-kozhikode', 'M. Mehaboob', 'എം മെഹബൂബ്', 'District Secretary', 'ജില്ലാ സെക്രട്ടറി', 'state', 11),
  ('district', 'd-wayanad', 'K. Rafeeq', 'കെ. റഫീഖ്', 'District Secretary', 'ജില്ലാ സെക്രട്ടറി', 'state', 12),
  ('district', 'd-kannur', 'K. K. Ragesh', 'കെ കെ രാഗേഷ്', 'District Secretary', 'ജില്ലാ സെക്രട്ടറി', 'state', 13),
  ('district', 'd-kasaragod', 'M. Rajagopalan', 'എം. രാജഗോപാലൻ', 'District Secretary', 'ജില്ലാ സെക്രട്ടറി', 'state', 14);

update public.units u set
  office_name = v.office_name, office_address = v.address, office_phone = v.phone
from (values
  ('d-thiruvananthapuram', 'V. Sreedhar Smaraka Mandiram', 'Mettukkada, Thycaud, Thiruvananthapuram 695 014', '0471 2324107'),
  ('d-kollam', 'CPI(M) District Committee', 'Polayathode, Kollam 691 021', '0474 2742170'),
  ('d-pathanamthitta', 'CPI(M) District Committee', 'Pathanamthitta P.O., Pathanamthitta 689 645', '0468 2222791'),
  ('d-alappuzha', 'CPI(M) District Committee', 'Thiruvambady, Pazhaveedu P.O., Alappuzha 688 009', '0477 2251453'),
  ('d-kottayam', 'B.T.R. Smaraka Mandiram', 'Thekkumgopuram, Kottayam 686 001', '0481 2581582'),
  ('d-idukki', 'CPI(M) District Committee', 'Colony P.O., Cheruthoni, Idukki 685 602', '0486 2235474'),
  ('d-ernakulam', 'Lenin Centre', 'Kaloor, Kochi 682 017', '0484 2531920'),
  ('d-thrissur', 'Azhikodan Smaraka Mandiram', 'Thrissur 680 001', '0487 2335316'),
  ('d-palakkad', 'Kunhiraman Master Smaraka Mandiram', 'College Road, Palakkad 678 001', '0491 2535838'),
  ('d-malappuram', 'CPI(M) District Committee', 'Kunnummal, Malappuram 676 505', '0483 2734986'),
  ('d-kozhikode', 'C.H. Kanaran Mandiram', 'YMCA Road, Kozhikode 673 001', '0495 2765150'),
  ('d-wayanad', 'CPI(M) District Committee', 'Kalpetta P.O., Wayanad 673 121', '04936 202544'),
  ('d-kannur', 'Azhikodan Smaraka Mandiram', 'Thalap, Kannur 670 002', '0497 2700569'),
  ('d-kasaragod', 'A.K.G. Mandiram', 'Vidyanagar P.O., Kasaragod 671 123', '04994 255560')
) as v(id, office_name, address, phone)
where u.id = v.id;

create table public.public_documents (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('report', 'manifesto', 'resolution', 'vision', 'election')),
  title text not null,
  title_ml text not null default '',
  url text not null check (url ~ '^https://'),
  sort_order int not null default 100,
  created_at timestamptz not null default now()
);
alter table public.public_documents enable row level security;
create policy "Anyone reads party documents" on public.public_documents
  for select to anon, authenticated using (true);
grant select on public.public_documents to anon, authenticated;

insert into public.public_documents (kind, title, title_ml, url, sort_order) values
  ('vision', 'Party''s vision for a New Kerala', 'നവകേരളത്തിനുള്ള പാർട്ടി കാഴ്ച്ചപ്പാട്', 'https://www.cpimkerala.org/party-view-on-nava-kerala', 1),
  ('report', 'Fifth progress report of the second Pinarayi Vijayan government', 'രണ്ടാം പിണറായി വിജയൻ സർക്കാരിന്റെ അഞ്ചാം പ്രോഗ്രസ്സ് റിപ്പോർട്ട്', 'https://www.cpimkerala.org/node/6267', 2),
  ('manifesto', 'LDF election manifesto 2026', 'ഇടതുപക്ഷ ജനാധിപത്യമുന്നണി തെരഞ്ഞെടുപ്പ് പ്രകടന പത്രിക', 'https://www.cpimkerala.org/node/6260', 3),
  ('manifesto', 'LDF manifesto 2021', 'എൽഡിഎഫ് പ്രകടന പത്രിക 2021', 'https://www.cpimkerala.org/manifesto-2021', 4),
  ('resolution', 'Draft Political Resolution, 24th Party Congress', 'കരട് രാഷ്ട്രീയ പ്രമേയം, 24-ാം പാർട്ടി കോൺഗ്രസ്', 'https://www.cpimkerala.org/index.php/draft-political-resolution', 5),
  ('resolution', 'Draft Political Resolution, 23rd Party Congress', 'കരട് രാഷ്ട്രീയ പ്രമേയം, 23-ാം പാർട്ടി കോൺഗ്രസ്', 'https://www.cpimkerala.org/draft-political-resolution-23', 6),
  ('election', 'Local body elections: the LDF''s promise of welfare and development', 'തദ്ദേശ തിരഞ്ഞെടുപ്പ്: എല്ലാവർക്കും ക്ഷേമവും വികസനവും', 'https://www.cpimkerala.org/node/5738', 7),
  ('election', 'Lok Sabha election 2024', 'ലോക്സഭാ തിരഞ്ഞെടുപ്പ് 2024', 'https://www.cpimkerala.org/node/3574', 8);

create table public.public_albums (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  title_ml text not null default '',
  url text not null check (url ~ '^https://'),
  taken_on date not null,
  created_at timestamptz not null default now()
);
alter table public.public_albums enable row level security;
create policy "Anyone sees the albums" on public.public_albums
  for select to anon, authenticated using (true);
grant select on public.public_albums to anon, authenticated;

insert into public.public_albums (title, title_ml, url, taken_on) values
  ('Secretariat siege by the Action Council of State Employees and Teachers', 'ആക്ഷൻ കൗൺസിൽ സെക്രട്ടറിയേറ്റ് വളയൽ സമരം', 'https://www.cpimkerala.org/index.php/node/6802', '2026-11-21'),
  ('Against retaliation at Kalady University', 'കാലടി സർവകലാശാലയിലെ പ്രതികാര നടപടിക്കെതിരെ', 'https://www.cpimkerala.org/index.php/node/6770', '2026-11-13'),
  ('DYFI–SFI youth and student meet, Kasaragod', 'ഡിവൈഎഫ്ഐ–എസ്എഫ്ഐ യുവജന-വിദ്യാർത്ഥി സംഗമം, കാസർകോട്', 'https://www.cpimkerala.org/index.php/node/6765', '2026-11-11'),
  ('"Stree Shakti" women''s meet, Kasaragod', '''സ്ത്രീശക്തി'' വനിതാ സംഗമം, കാസർകോട്', 'https://www.cpimkerala.org/index.php/node/6764', '2026-11-11'),
  ('CITU 16th State Conference public meeting', 'സിഐടിയു 16-ാം സംസ്ഥാന സമ്മേളനം പൊതുസമ്മേളനം', 'https://www.cpimkerala.org/index.php/node/6753', '2026-11-09'),
  ('Solidarity with the students'' hunger strike at Kalady', 'കാലടിയിലെ വിദ്യാർത്ഥി നിരാഹാര സമരത്തിന് ഐക്യദാർഢ്യം', 'https://www.cpimkerala.org/index.php/node/6752', '2026-11-08'),
  ('SP office march, Malappuram', 'എസ്പി ഓഫീസ് മാർച്ച്, മലപ്പുറം', 'https://www.cpimkerala.org/index.php/node/6737', '2026-11-03'),
  ('At Ramlila Maidan', 'രാംലീല മൈതാനിയിൽ', 'https://www.cpimkerala.org/index.php/node/6725', '2026-11-01'),
  ('Punnapra-Vayalar 80th anniversary', 'പുന്നപ്ര-വയലാർ 80-ാം വാർഷികം', 'https://www.cpimkerala.org/index.php/node/6707', '2026-10-27');
