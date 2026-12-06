-- Public organisation info for visitors: each committee's office (address,
-- phone, email, website) and the party leadership shown in "Explore the
-- party". Everyone can read both; a secretary can update their own
-- committee's office details; leaders are kept from the dashboard.

alter table public.units
  add column office_name text not null default '',
  add column office_address text not null default '',
  add column office_phone text not null default '',
  add column office_email text not null default '',
  add column office_website text not null default '';

-- State headquarters, as listed on cpim.org/contact-us.
update public.units set
  office_name = 'AKG Centre',
  office_address = 'A. Raghavan Road, Thiruvananthapuram 695 034',
  office_phone = '0471 2703333',
  office_email = 'akgcentre@gmail.com',
  office_website = 'https://www.cpimkerala.org'
where id = 'state';

grant update (office_name, office_address, office_phone, office_email, office_website)
  on public.units to authenticated;
create policy "Secretaries update their office details" on public.units
  for update to authenticated
  using (id = any ((select private.my_secretary_unit_ids())::text[]))
  with check (id = any ((select private.my_secretary_unit_ids())::text[]));

create table public.public_leaders (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  name_ml text not null default '',
  role text not null,
  role_ml text not null default '',
  -- 'national' or 'state': which group the app shows them in.
  scope text not null default 'state' check (scope in ('national', 'state')),
  sort_order int not null default 100,
  created_at timestamptz not null default now()
);
alter table public.public_leaders enable row level security;
create policy "Anyone sees the leadership" on public.public_leaders
  for select to anon, authenticated using (true);
grant select on public.public_leaders to anon, authenticated;

-- From cpim.org/leadership (24th Congress, 2025) and the 24th Kerala State
-- Conference (Kollam, March 2025).
insert into public.public_leaders (name, name_ml, role, role_ml, scope, sort_order) values
  ('M. A. Baby', 'എം.എ. ബേബി', 'General Secretary', 'ജനറൽ സെക്രട്ടറി', 'national', 1),
  ('M. V. Govindan', 'എം.വി. ഗോവിന്ദൻ', 'Kerala State Secretary', 'സംസ്ഥാന സെക്രട്ടറി', 'state', 2),
  ('Pinarayi Vijayan', 'പിണറായി വിജയൻ', 'Polit Bureau member', 'പോളിറ്റ് ബ്യൂറോ അംഗം', 'national', 3),
  ('A. Vijayaraghavan', 'എ. വിജയരാഘവൻ', 'Polit Bureau member', 'പോളിറ്റ് ബ്യൂറോ അംഗം', 'national', 4);
