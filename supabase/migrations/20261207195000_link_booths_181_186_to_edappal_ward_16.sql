-- Booths 181 and 186 (AC 47 Thavanur) belong to Edappal ward 16 Kololamb,
-- as 185 already does. Added as candidates: a verifier approves them in
-- Booths & wards (the database needs a named reviewer and a source).
insert into public.ward_polling_station_mappings (ward_id, ac_part_id, status, evidence, missing_evidence)
select w.id, p.id, 'candidate',
       case p.part_number
         when 181 then 'Roll sections of booth 181 are named ''Kololamb Bhagam 1'' and ''Kololamb Bhagam 2'', matching ward 16. Reported by the State office, 7 Dec 2026.'
         else 'Roll section of booth 186 is named ''Kololamb Bhagam 1'' (polling station: Aided Mappila LP School, Kololamb), matching ward 16. Reported by the State office, 7 Dec 2026.'
       end,
       'No official ward-to-part concordance seen; the SEC ward roll would confirm it.'
  from public.wards w
  join public.ac_polling_parts p on p.part_number in (181, 186)
  join public.assembly_constituencies a on a.id = p.ac_id and a.ac_number = 47
 where w.ward_code = 'G10094016' and w.is_current
   and not exists (select 1 from public.ward_polling_station_mappings m where m.ward_id = w.id and m.ac_part_id = p.id);
