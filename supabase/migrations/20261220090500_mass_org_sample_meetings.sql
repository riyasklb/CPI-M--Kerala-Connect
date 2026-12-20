-- Sample meetings with attendance and notes (is_demo, made-up people).
do $$
declare
  v uuid;
  rec record;
  absent text[];
  leave text[];
  n_exp int; n_away int;
begin
  for rec in
    select * from (values
      ('dyfi', 'dyfi-mlp-edappal', 'Block committee meeting', timestamptz '2026-12-08 10:00+05:30', 'Block office, Edappal',
        array['T. Jishnu']::text[], array[]::text[],
        'attention', 'Blood donation camps planned in all five mekhalas for Drop of life. Youth meet fixed for 27 December.',
        'Two units in Thuyyam–Ayilakkad have not met since October.',
        'Need the party Area Committee''s help to get the Edappal community hall for the 27 December youth meet.'),
      ('dyfi', 'dyfi-mlp-edappal-vattamkulam-vattamkulam', 'Unit meeting', timestamptz '2026-12-14 18:30+05:30', 'Vattamkulam reading room',
        array['Akhil Dev', 'Nikhil K.']::text[], array['Swathi M.']::text[],
        'good', 'Blood donation camp on 21 December: 18 donors registered so far. Bus stand cleaning done.',
        '', ''),
      ('dyfi', 'dyfi-mlp-edappal-thavanur', 'Mekhala committee meeting', timestamptz '2026-12-06 17:00+05:30', 'Tavanur',
        array[]::text[], array[]::text[], null, null, null, null),
      ('sfi', 'sfi-mlp-edappal', 'Area committee meeting', timestamptz '2026-12-11 16:00+05:30', 'Area office, Edappal',
        array['Abhinand M.']::text[], array[]::text[],
        'good', 'Fair fees for all: signature drive running in all three campuses. Membership drive done in GASC.',
        '', ''),
      ('sfi', 'sfi-mlp-edappal-thavanur-gasc', 'Unit meeting', timestamptz '2026-12-15 13:00+05:30', 'College canteen hall',
        array[]::text[], array['Mohammed Sinan']::text[],
        'serious', 'Memorandum on the fee hike given to the principal.',
        'The college has raised the semester fee by 40% without notice, and students who have not paid are told they cannot sit the exams.',
        'Need the area committee to take this up with the university and the local MLA.')
    ) t(org, unit, title, at, venue, absent_names, leave_names, mood, work, issues, help)
  loop
    insert into public.mass_org_programmes (org_id, unit_id, kind, title, starts_at, venue, status, logged_at, is_demo)
    values (rec.org, rec.unit, 'meeting', rec.title, rec.at, rec.venue, 'held', rec.at + interval '3 hours', true)
    returning id into v;

    insert into public.mass_org_attendance (programme_id, person_id, status, marked_at)
    select v, m.person_id, case when m.name = any (rec.leave_names) then 'leave' else 'absent' end, rec.at + interval '3 hours'
      from private.mo_meeting_people(v) m
     where m.name = any (rec.absent_names || rec.leave_names);

    select count(*) into n_exp from private.mo_meeting_people(v);
    select count(*) into n_away from public.mass_org_attendance where programme_id = v;
    update public.mass_org_programmes
       set expected = n_exp, attended = n_exp - n_away, attendance_at = rec.at + interval '3 hours'
     where id = v;

    if rec.mood is not null then
      insert into public.mass_org_notes (programme_id, org_id, unit_id, mood, work_done, issues, help_needed,
                                         written_by, created_at, updated_at, is_demo)
      select v, rec.org, rec.unit, rec.mood, rec.work, rec.issues, rec.help,
             (select r.person_id from public.mass_org_roles r
               where r.unit_id = rec.unit and r.role = 'secretary' and r.ended_on is null limit 1),
             rec.at + interval '4 hours', rec.at + interval '4 hours', true;
    end if;
  end loop;

  -- A meeting coming up.
  insert into public.mass_org_programmes (org_id, unit_id, kind, title, starts_at, venue, status, is_demo)
  values ('dyfi', 'dyfi-mlp-edappal-edappal-edappal-angadi', 'meeting', 'Unit meeting',
          timestamptz '2026-12-23 18:30+05:30', 'Edappal Angadi', 'planned', true);
end $$;
