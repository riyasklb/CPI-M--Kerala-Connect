-- Applied to Supabase as migration mass_org_meeting_kind.
insert into public.mass_org_programme_kinds (org_id, key, name, name_ml, count_label, count_label_ml, sort)
values ('dyfi', 'meeting', 'Meeting', 'യോഗം', null, null, 0),
       ('sfi',  'meeting', 'Meeting', 'യോഗം', null, null, 0)
on conflict (org_id, key) do nothing;
