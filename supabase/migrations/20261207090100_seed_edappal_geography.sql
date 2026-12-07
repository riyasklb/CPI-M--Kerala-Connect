-- Seed: Malappuram > Thavanur (AC 47) > Edappal, from official sources accessed 2026-12-07.
-- SEC wards + local-body stations for all of Edappal; ONE Assembly part (185) so far.

insert into public.data_sources (code, publisher, title, url, file_name, publication_date, accessed_on) values ('SEC_EDAPPAL_PS', 'State Election Commission, Kerala', 'Polling Station List of Edappal', 'https://sec.kerala.gov.in/public/ps/ps/96efa22d-1634-40bd-af2b-13454ef78c61', null, null, '2026-12-07');
insert into public.data_sources (code, publisher, title, url, file_name, publication_date, accessed_on) values ('ECI_ROLL_AC47_P185', 'Election Commission of India / CEO Kerala', 'Electoral Roll 2027, AC 47 Thavanur, Part 185 (SSR Draft Roll, Malayalam, with images)', 'https://voters.eci.gov.in/download-eroll?stateCode=S11', '2027-EROLLGEN-S11-47-SSR-DraftRoll-Revision1-MAL-185-WI.pdf', '2026-11-12', '2026-12-07');
insert into public.data_sources (code, publisher, title, url, file_name, publication_date, accessed_on) values ('ECI_EROLL_PORTAL', 'Election Commission of India', 'Download Electoral Roll', 'https://voters.eci.gov.in/download-eroll?stateCode=S11', null, null, '2026-12-07');
insert into public.districts (name, name_ml) values ('Malappuram', 'മലപ്പുറം');
insert into public.assembly_constituencies (district_id, ac_number, name, name_ml, pc_number, pc_name, source_id)
select id, 47, 'Thavanur', 'തവനൂര്‍', 7, 'Ponnani', (select id from public.data_sources where code = 'ECI_ROLL_AC47_P185') from public.districts where name = 'Malappuram';
insert into public.local_bodies (district_id, sec_code, sec_code_status, name, name_ml, body_type, block, taluk, ward_count, source_id)
select id, 'G10094', 'derived: common prefix of SEC ward codes', 'Edappal', 'എടപ്പാള്‍', 'Grama Panchayat', 'Ponnani', 'Ponnani', 21, (select id from public.data_sources where code = 'SEC_EDAPPAL_PS') from public.districts where name = 'Malappuram';
insert into public.local_body_constituencies (local_body_id, ac_id, status, evidence, source_id)
select lb.id, ac.id, 'verified', 'Roll cover of AC 47 Part 185 lists Panchayat = Edappal. Confirms Edappal is (at least partly) in Thavanur; does not prove all of it is.',
       (select id from public.data_sources where code = 'ECI_ROLL_AC47_P185')
from public.local_bodies lb, public.assembly_constituencies ac where lb.sec_code = 'G10094' and ac.ac_number = 47;

insert into public.wards (local_body_id, ward_code, ward_number, ward_number_status, ward_name, status, source_id)
select lb.id, v.code, v.num, 'derived from ward code suffix', v.name, 'verified', (select id from public.data_sources where code = 'SEC_EDAPPAL_PS')
from public.local_bodies lb, (values
  ('G10094001', 1, 'THUYYAM NORTH'),
  ('G10094002', 2, 'THATTANPADI'),
  ('G10094003', 3, 'PONNAZHIKKARA'),
  ('G10094004', 4, 'THARAYKKAL'),
  ('G10094005', 5, 'POLPPAKKARA'),
  ('G10094006', 6, 'PERUMPARAMBA'),
  ('G10094007', 7, 'VAIDHYAR PADI'),
  ('G10094008', 8, 'POROOKKARA'),
  ('G10094009', 9, 'EDAPPAL ANGAADI'),
  ('G10094010', 10, 'EDAPPAL CENTRE'),
  ('G10094011', 11, 'THALAMUNDA'),
  ('G10094012', 12, 'VENGINIKKARA'),
  ('G10094013', 13, 'PONKUNNU'),
  ('G10094014', 14, 'PULIKKAD'),
  ('G10094015', 15, 'KOTTAPURAM'),
  ('G10094016', 16, 'KOLOLAMB'),
  ('G10094017', 17, 'VAIDHYAR MOOLA'),
  ('G10094018', 18, 'POOKKARATHARA'),
  ('G10094019', 19, 'AYILAKKAD EAST'),
  ('G10094020', 20, 'AYILAKKAD WEST'),
  ('G10094021', 21, 'THUYYAM SOUTH')
) as v(code, num, name) where lb.sec_code = 'G10094';

insert into public.polling_stations (ward_id, station_code, station_name, building, room_or_side, status, source_id)
select w.id, v.code, v.name, v.building, v.side, 'verified', (select id from public.data_sources where code = 'SEC_EDAPPAL_PS')
from (values
  ('G10094001', '001', 'THUYYAM NORTH ,VIJAYA U.P. SCHOOL THUYYAM, EAST-WEST BLDG, EAST SIDE', 'VIJAYA U.P. SCHOOL, THUYYAM', 'EAST-WEST BLDG, EAST SIDE'),
  ('G10094001', '002', 'THUYYAM NORTH ,VIJAYA U.P. SCHOOL, EAST-WEST BLDG, WEST SIDE', 'VIJAYA U.P. SCHOOL, THUYYAM', 'EAST-WEST BLDG, WEST SIDE'),
  ('G10094002', '001', 'THUYYAM ,G.L.P. SCHOOL, THUYYAM, EAST-WEST BLDG, EAST SIDE', 'G.L.P. SCHOOL, THUYYAM', 'EAST-WEST BLDG, EAST SIDE'),
  ('G10094003', '001', 'PONAZHIKKARA ,G.L.P. SCHOOL, EDAPPAL POROOKKARA, EAST-WEST BLDG, EAST SIDE', 'G.L.P. SCHOOL, EDAPPAL POROOKKARA', 'EAST-WEST BLDG, EAST SIDE'),
  ('G10094004', '001', 'THARAKKAL ,G.L.P. SCHOOL POLPPAKKARA, SOUTH-NORTH BLDG, SOUTH SIDE', 'G.L.P. SCHOOL, POLPPAKKARA', 'SOUTH-NORTH BLDG, SOUTH SIDE'),
  ('G10094005', '001', 'POLPPAKKARA ,BLOSSOM PUBLIC SCHOOL, MAIN BLOCK, EAST- WEST BLDG - EAST SIDE', 'BLOSSOM PUBLIC SCHOOL, MAIN BLOCK', 'EAST-WEST BLDG - EAST SIDE'),
  ('G10094005', '002', 'POLPPAKKARA ,BLOSSOM PUBLIC SCHOOL, MAIN BLOCK, EAST- WEST BLDG - WEST SIDE', 'BLOSSOM PUBLIC SCHOOL, MAIN BLOCK', 'EAST-WEST BLDG - WEST SIDE'),
  ('G10094006', '001', 'PERUMPARAMBA ,G.L.P. SCHOOL, PERUMPARAMBA, SOUTH-NORTH BLDG - SOUTH SIDE', 'G.L.P. SCHOOL, PERUMPARAMBA', 'SOUTH-NORTH BLDG - SOUTH SIDE'),
  ('G10094007', '001', 'VAIDHYAR PADI - A.U.P. SCHOOL, PERUMPARAMBA - MAIN BLDG', 'A.U.P. SCHOOL, PERUMPARAMBA', 'MAIN BLDG'),
  ('G10094008', '001', 'POROOKKARA - G.L.P. SCHOOL, EDAPPAL, POROOKKARA - NEW SOUTH-NORTH BLDG - SOUTH SIDE', 'G.L.P. SCHOOL, EDAPPAL, POROOKKARA', 'NEW SOUTH-NORTH BLDG - SOUTH SIDE'),
  ('G10094009', '001', 'EDAPPAL ANGADI - THALAMUNDA MADRASSA - WEST SIDE', 'THALAMUNDA MADRASSA', 'WEST SIDE'),
  ('G10094010', '001', 'EDAPPAL CENTRE - G.M.U.P. SCHOOL, AMSHAKACHERI - MAIN BLDG - WEST SIDE', 'G.M.U.P. SCHOOL, AMSHAKACHERI', 'MAIN BLDG - WEST SIDE'),
  ('G10094011', '001', 'THALAMUNDA - C.M.C.L.P. SCHOOL, THALAMUNDA - MAIN BLDG - WEST SIDE', 'C.M.C.L.P. SCHOOL, THALAMUNDA', 'MAIN BLDG - WEST SIDE'),
  ('G10094011', '002', 'THALAMUNDA - C.M.C.L.P. SCHOOL, THALAMUNDA - MAIN BLDG - EAST SIDE', 'C.M.C.L.P. SCHOOL, THALAMUNDA', 'MAIN BLDG - EAST SIDE'),
  ('G10094012', '001', 'VENGINIKKARA - VALLATHOL COLLEGE - SOUTH- NORTH BLDG - SOUTH SIDE', 'VALLATHOL COLLEGE', 'SOUTH-NORTH BLDG - SOUTH SIDE'),
  ('G10094013', '001', 'PONKUNNU - A.M.L.P. SCHOOL, POOKKARATHARA - SOUTH-NORTH BLDG - SOUTH SIDE', 'A.M.L.P. SCHOOL, POOKKARATHARA', 'SOUTH-NORTH BLDG - SOUTH SIDE'),
  ('G10094014', '001', 'PULIKKAD - G.U.P. SCHOOL, KOLOLAMBA - EAST- WEST BLDG - EAST SIDE', 'G.U.P. SCHOOL, KOLOLAMBA', 'EAST-WEST BLDG - EAST SIDE'),
  ('G10094014', '002', 'PULIKKAD - G.U.P. SCHOOL, KOLOLAMBA - EAST- WEST BLDG - WEST SIDE', 'G.U.P. SCHOOL, KOLOLAMBA', 'EAST-WEST BLDG - WEST SIDE'),
  ('G10094015', '001', 'KOTTAPURAM - A.M.L.P. SCHOOL,KOLOLAMB - SSA Building - SOUTH SIDE', 'A.M.L.P. SCHOOL, KOLOLAMB', 'SSA BUILDING - SOUTH SIDE'),
  ('G10094016', '001', 'KOLOLAMBA - G.U.P. SCHOOL, KOLOLAMBA - SOUTH-NORTH BLDG - SOUTH SIDE', 'G.U.P. SCHOOL, KOLOLAMBA', 'SOUTH-NORTH BLDG - SOUTH SIDE'),
  ('G10094016', '002', 'KOLOLAMBA - G.U.P. SCHOOL, KOLOLAMBAM - SOUTH-NORTH BLDG - NORTH SIDE', 'G.U.P. SCHOOL, KOLOLAMBA', 'SOUTH-NORTH BLDG - NORTH SIDE'),
  ('G10094017', '001', 'VAIDHYAR MOOLA - KOLALAMBA ,G.H.W.L.P.S, VALYAD - EAST-WEST BLDG - EAST SIDE', 'G.H.W.L.P.S, VALYAD (KOLALAMBA)', 'EAST-WEST BLDG - EAST SIDE'),
  ('G10094017', '002', 'VAIDHYAR MOOLA - KOLALAMBA , G.H.W.L.P.S, VALYAD - EAST-WEST BLDG - WEST SIDE', 'G.H.W.L.P.S, VALYAD (KOLALAMBA)', 'EAST-WEST BLDG - WEST SIDE'),
  ('G10094018', '001', 'POOKKARATHARA - POOKKARATHARA MADRASSA - WEST SIDE BLDG', 'POOKKARATHARA MADRASSA', 'WEST SIDE BLDG'),
  ('G10094018', '002', 'POOKKARATHARA - POOKKARATHARA MADRASSA - SOUTH SIDE BLDG', 'POOKKARATHARA MADRASSA', 'SOUTH SIDE BLDG'),
  ('G10094019', '001', 'AYILAKKAD EAST - A.M.L.P. SCHOOL, AYILAKKAD - EAST- WEST BLDG - EAST SIDE', 'A.M.L.P. SCHOOL, AYILAKKAD', 'EAST-WEST BLDG - EAST SIDE'),
  ('G10094019', '002', 'AYILAKKAD EAST - A.M.L.P. SCHOOL,AYILAKKAD - EAST- WEST BLDG- WEST SIDE', 'A.M.L.P. SCHOOL, AYILAKKAD', 'EAST-WEST BLDG - WEST SIDE'),
  ('G10094020', '001', 'AYILAKKAD WEST - A.M.L.P. SCHOOL, AYILAKKAD - CENTRE BLDG - EAST SIDE', 'A.M.L.P. SCHOOL, AYILAKKAD', 'CENTRE BLDG - EAST SIDE'),
  ('G10094020', '002', 'AYILAKKAD WEST - A.M.L.P. SCHOOL, AYILAKKAD - CENTRE BLDG - WEST SIDE', 'A.M.L.P. SCHOOL, AYILAKKAD', 'CENTRE BLDG - WEST SIDE'),
  ('G10094021', '001', 'THUYYAM SOUTH - G.L.P. SCHOOL, THUYYAM - SOUTH-NORTH BLDG - SOUTH SIDE', 'G.L.P. SCHOOL, THUYYAM', 'SOUTH-NORTH BLDG - SOUTH SIDE'),
  ('G10094021', '002', 'THUYYAM SOUTH - G.L.P. SCHOOL, THUYYAM - SOUTH-NORTH BLDG - NORTH SIDE', 'G.L.P. SCHOOL, THUYYAM', 'SOUTH-NORTH BLDG - NORTH SIDE')
) as v(ward_code, code, name, building, side) join public.wards w on w.ward_code = v.ward_code;

insert into public.ac_polling_parts (ac_id, part_number, polling_station_number, polling_station_name_ml, polling_station_name_en, address_ml, station_type, auxiliary_station_count, local_body_id, police_station, post_office, pincode, status, source_id)
select ac.id, 185, 185, 'ഗവ. അപ്പര്‍ പ്രൈമറി സ്കൂള്‍, കോലളമ്പ്', 'Govt. Upper Primary School, Kolalamb (transliteration)', 'ഗവ. അപ്പര്‍ പ്രൈമറി സ്കൂള്‍, കോലളമ്പ്', 'General', 0,
       (select id from public.local_bodies where sec_code = 'G10094'), 'Ponnani', 'Kololamb', '679576', 'verified', (select id from public.data_sources where code = 'ECI_ROLL_AC47_P185')
from public.assembly_constituencies ac where ac.ac_number = 47;
insert into public.ac_part_sections (part_id, section_number, section_name_ml, section_name_en)
select pp.id, 1, 'കോലൊളമ്പ് ഭാഗം 1', 'Kololamb Bhagam 1' from public.ac_polling_parts pp join public.assembly_constituencies ac on ac.id = pp.ac_id where ac.ac_number = 47 and pp.part_number = 185;
insert into public.ac_part_sections (part_id, section_number, section_name_ml, section_name_en)
select pp.id, 999, 'പ്രവാസി വോട്ടർമാർ', 'Overseas (Pravasi) electors' from public.ac_polling_parts pp join public.assembly_constituencies ac on ac.id = pp.ac_id where ac.ac_number = 47 and pp.part_number = 185;
insert into public.electoral_roll_documents (ac_part_id, revision_year, roll_type, roll_identification, revision_label, qualifying_date, published_date, language, with_images, page_count, file_name, source_url, electors_male, electors_female, electors_third_gender, electors_total, status, source_id, uploaded_by)
select pp.id, 2027, 'SSR Draft Roll 2027', 'Special Summary Revision', 'Revision1', '2027-01-01', '2026-11-12', 'Malayalam', true, 29, '2027-EROLLGEN-S11-47-SSR-DraftRoll-Revision1-MAL-185-WI.pdf', 'https://voters.eci.gov.in/download-eroll?stateCode=S11', 355, 383, 0, 738, 'verified',
       (select id from public.data_sources where code = 'ECI_ROLL_AC47_P185'), null
from public.ac_polling_parts pp join public.assembly_constituencies ac on ac.id = pp.ac_id where ac.ac_number = 47 and pp.part_number = 185;
insert into public.ward_polling_station_mappings (ward_id, ac_part_id, status, evidence, missing_evidence)
select w.id, pp.id, 'candidate', 'SEC stations 001/002 of this ward also sit in G.U.P. School, Kololamba (East-West building). Shared building only; no name match.', 'No official ward-to-part concordance seen. Shared building does not imply shared electors; need the SEC ward roll or ERO confirmation.'
from public.wards w, public.ac_polling_parts pp join public.assembly_constituencies ac on ac.id = pp.ac_id
where w.ward_code = 'G10094014' and ac.ac_number = 47 and pp.part_number = 185;
insert into public.ward_polling_station_mappings (ward_id, ac_part_id, status, evidence, missing_evidence)
select w.id, pp.id, 'candidate', 'Roll section name ''Kololamb Bhagam 1'' matches ward name; SEC stations 001/002 of this ward sit in G.U.P. School, Kololamba, the same school as AC booth 185.', 'No official ward-to-part concordance seen. Need the SEC ward roll / delimitation notification or ERO confirmation.'
from public.wards w, public.ac_polling_parts pp join public.assembly_constituencies ac on ac.id = pp.ac_id
where w.ward_code = 'G10094016' and ac.ac_number = 47 and pp.part_number = 185;
