-- Membership a committee reports (0 = add up the units below it).
alter table public.units add column reported_membership integer not null default 0
  check (reported_membership >= 0);

-- Members who sit on committees above branch level may not have a branch here.
alter table public.members alter column home_branch_id drop not null;
