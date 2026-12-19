-- DYFI / SFI: adding committees, units and office-bearers by hand.
-- Run in the Supabase SQL editor. Change the values in CAPITALS.
-- Phones are stored as 91 + 10 digits. Everyone must be 18 or over.

-- 1. A committee or unit -------------------------------------------------
-- level_key: DYFI state / district / block / mekhala / unit
--            SFI  state / district / area / local / unit
-- kind: 'place', 'campus' or 'school'. The parent must be the level above.
-- For a DYFI block or SFI area, set party_unit_id to the party AREA
-- Committee it reports to (the units below follow it).
insert into public.mass_org_units (id, org_id, parent_id, level_key, name, name_ml, kind, party_unit_id)
values ('SFI-MLP-PONNANI', 'sfi', 'sfi-mlp', 'area', 'PONNANI AREA COMMITTEE', 'പൊന്നാനി ഏരിയ കമ്മിറ്റി', 'place',
        'PARTY-AREA-UNIT-ID');

-- 2. An office-bearer (secretary / president / reporter) ------------------
-- Ends the current holder's term first (their record stays), then adds the
-- new one. The person is created if the phone is new; a party member's
-- phone is linked to their party record by itself.
with old as (
  update public.mass_org_roles set ended_on = current_date
   where unit_id = 'UNIT-ID' and role = 'secretary' and ended_on is null
  returning id
), p as (
  insert into public.mass_org_people (full_name, phone, adult_confirmed)
  values ('FULL NAME', '91XXXXXXXXXX', true)
  on conflict (phone) do update set full_name = excluded.full_name
  returning id
)
insert into public.mass_org_roles (person_id, unit_id, role, started_on)
select id, 'UNIT-ID', 'secretary', current_date from p;

-- 3. Check a committee --------------------------------------------------
select r.role, p.full_name, p.phone, r.started_on
  from public.mass_org_roles r join public.mass_org_people p on p.id = r.person_id
 where r.unit_id = 'UNIT-ID' and r.ended_on is null order by r.role;
