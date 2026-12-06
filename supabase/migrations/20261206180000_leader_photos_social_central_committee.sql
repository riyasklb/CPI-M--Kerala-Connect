-- Leaders: official photo (uploaded by the party in the app), Facebook and
-- Twitter pages as listed on cpimkerala.org, and the Kerala members of the
-- Central Committee (cpimkerala.org/leadership?committe=24).

alter table public.public_leaders
  add column if not exists photo_path text,
  add column if not exists facebook text,
  add column if not exists twitter text;

alter table public.public_leaders drop constraint if exists public_leaders_grp_check;
alter table public.public_leaders
  add constraint public_leaders_grp_check
  check (grp in ('top', 'public_office', 'pb', 'central_committee', 'secretariat', 'control_commission', 'district'));

insert into public.public_leaders (grp, name, name_ml, role, role_ml, scope, sort_order) values
  ('central_committee', 'Pinarayi Vijayan', 'പിണറായി വിജയൻ', '', '', 'national', 1),
  ('central_committee', 'A. Vijayaraghavan', 'എ. വിജയരാഘവൻ', '', '', 'national', 2),
  ('central_committee', 'E. P. Jayarajan', 'ഇ.പി. ജയരാജൻ', '', '', 'national', 3),
  ('central_committee', 'M. V. Govindan', 'എം.വി. ഗോവിന്ദൻ മാസ്റ്റർ', '', '', 'national', 4),
  ('central_committee', 'T. M. Thomas Isaac', 'ടി.എം. തോമസ് ഐസക്', '', '', 'national', 5),
  ('central_committee', 'Elamaram Kareem', 'എളമരം കരീം', '', '', 'national', 6),
  ('central_committee', 'K. Radhakrishnan', 'കെ. രാധാകൃഷ്ണൻ', '', '', 'national', 7),
  ('central_committee', 'P. Rajeev', 'പി. രാജീവ്', '', '', 'national', 8),
  ('central_committee', 'K. N. Balagopal', 'കെ.എൻ. ബാലഗോപാൽ', '', '', 'national', 9),
  ('central_committee', 'C. S. Sujatha', 'സി.എസ്. സുജാത', '', '', 'national', 10),
  ('central_committee', 'P. K. Sreemathi', 'പി.കെ. ശ്രീമതി', '', '', 'national', 11),
  ('central_committee', 'K. K. Shailaja', 'കെ.കെ. ശൈലജ', '', '', 'national', 12),
  ('central_committee', 'T. P. Ramakrishnan', 'ടി.പി. രാമകൃഷ്ണൻ', '', '', 'national', 13),
  ('central_committee', 'Puthalath Dinesan', 'പുത്തലത്ത് ദിനേശൻ', '', '', 'national', 14),
  ('central_committee', 'K. S. Salikha', 'കെ.എസ്. സലീഖ', '', '', 'national', 15);

-- Official pages as linked on cpimkerala.org. Two links on the site point
-- to other people's pages (M. V. Jayarajan, C. N. Mohanan) and are left out.
update public.public_leaders l set facebook = s.fb, twitter = s.tw
from (values
  ('Pinarayi Vijayan', 'https://www.facebook.com/PinarayiVijayan', null),
  ('A. Vijayaraghavan', 'https://www.facebook.com/avijayaraghavancpim/', 'https://twitter.com/VijayraghavanA'),
  ('E. P. Jayarajan', 'https://www.facebook.com/epjayarajanonline', null),
  ('M. V. Govindan', 'https://www.facebook.com/mvgovindan', null),
  ('T. M. Thomas Isaac', 'https://www.facebook.com/thomasisaaq', null),
  ('Elamaram Kareem', 'https://www.facebook.com/elamaram.kareem', null),
  ('K. Radhakrishnan', 'https://www.facebook.com/kradhakrishnanofficial', null),
  ('P. Rajeev', 'https://www.facebook.com/prajeevofficial', 'https://twitter.com/PRajeevOfficial'),
  ('K. N. Balagopal', 'https://www.facebook.com/KNBalagopalCPIM', null),
  ('K. K. Shailaja', 'https://www.facebook.com/kkshailaja', null),
  ('T. P. Ramakrishnan', 'https://www.facebook.com/tpramakrishnan', null),
  ('P. K. Biju', 'https://www.facebook.com/pkbijump', null),
  ('M. Swaraj', 'https://www.facebook.com/ComradeMSwaraj', null),
  ('V. N. Vasavan', 'https://www.facebook.com/vnvasavanofficial', null),
  ('Saji Cherian', 'https://www.facebook.com/sajicheriancpim', null),
  ('Muhammad Riyas', 'https://www.facebook.com/PAMuhammadRiyas/', null)
) as s(name, fb, tw)
where l.name = s.name;

-- The State Committee's secretary may set any leader's photo; a district
-- secretary may set their own district's row. Only the photo column.
grant update (photo_path) on public.public_leaders to authenticated;

drop policy if exists "Secretaries set leader photos" on public.public_leaders;
create policy "Secretaries set leader photos" on public.public_leaders
  for update to authenticated
  using (
    'state' = any((select private.my_secretary_unit_ids())::text[])
    or unit_id = any((select private.my_secretary_unit_ids())::text[])
  )
  with check (
    'state' = any((select private.my_secretary_unit_ids())::text[])
    or unit_id = any((select private.my_secretary_unit_ids())::text[])
  );
