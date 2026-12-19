-- Mass organisations (DYFI, SFI): their own committee trees, the link from
-- each block / area to a party Area Committee, and who holds which role.
-- Kept apart from the party tables: party members, seats and voters are not
-- touched, and DYFI / SFI people never get rows in public.members.

-- 1. Organisations and their level names -----------------------------------
create table public.mass_orgs (
  id text primary key,
  short_name text not null,
  name text not null,
  name_ml text not null,
  sort smallint not null default 0
);

create table public.mass_org_levels (
  org_id text not null references public.mass_orgs (id) on delete cascade,
  key text not null,
  rank smallint not null check (rank between 1 and 9),   -- 1 = State
  name text not null,
  name_ml text not null,
  -- The level whose secretary sends the monthly report to the party area.
  reports_to_party boolean not null default false,
  primary key (org_id, key),
  unique (org_id, rank)
);
create unique index mass_org_levels_one_report_level
  on public.mass_org_levels (org_id) where reports_to_party;

-- 2. Committees -------------------------------------------------------------
create table public.mass_org_units (
  id text primary key,
  org_id text not null references public.mass_orgs (id),
  parent_id text references public.mass_org_units (id) on delete restrict,
  level_key text not null,
  name text not null,
  name_ml text not null default '',
  place text not null default '',
  kind text not null default 'place' check (kind in ('place', 'campus', 'school')),
  -- The party Area Committee this committee reports to. Set on a block / area
  -- (party_link_own = true); committees below follow it unless one is linked
  -- on its own (a campus drawing students from two areas).
  party_unit_id text references public.units (id) on delete set null,
  party_link_own boolean not null default false,
  -- This committee and every committee above it, filled in by a trigger.
  ancestors text[] not null default '{}',
  is_demo boolean not null default false,
  created_at timestamptz not null default now(),
  foreign key (org_id, level_key) references public.mass_org_levels (org_id, key),
  constraint mass_org_units_root check ((parent_id is null) = (level_key = 'state')),
  constraint mass_org_units_own_link check (not party_link_own or party_unit_id is not null)
);
create index mass_org_units_parent_idx on public.mass_org_units (parent_id);
create index mass_org_units_org_idx on public.mass_org_units (org_id, level_key);
create index mass_org_units_party_idx on public.mass_org_units (party_unit_id);
create index mass_org_units_ancestors_idx on public.mass_org_units using gin (ancestors);

create function private.mass_org_unit_before() returns trigger
language plpgsql set search_path = '' as $$
declare
  v_parent public.mass_org_units;
  v_rank smallint;
  v_parent_rank smallint;
  v_party_level public.org_level;
begin
  if tg_op = 'UPDATE' then
    if new.parent_id is distinct from old.parent_id or new.org_id <> old.org_id
       or new.level_key <> old.level_key then
      raise exception 'A committee cannot be moved to another place in the tree';
    end if;
  end if;

  select l.rank into v_rank from public.mass_org_levels l
   where l.org_id = new.org_id and l.key = new.level_key;

  if new.parent_id is null then
    new.ancestors := array[new.id];
  else
    select * into v_parent from public.mass_org_units where id = new.parent_id;
    if v_parent.org_id <> new.org_id then
      raise exception 'The committee above belongs to another organisation';
    end if;
    select l.rank into v_parent_rank from public.mass_org_levels l
     where l.org_id = v_parent.org_id and l.key = v_parent.level_key;
    if v_parent_rank <> v_rank - 1 then
      raise exception 'A % must sit directly under the level above it', new.level_key;
    end if;
    new.ancestors := v_parent.ancestors || new.id;
  end if;

  if new.party_link_own then
    select u.level into v_party_level from public.units u where u.id = new.party_unit_id;
    if v_party_level is distinct from 'area'::public.org_level then
      raise exception 'A mass organisation committee reports to a party Area Committee';
    end if;
  else
    new.party_unit_id := v_parent.party_unit_id;   -- null at the top
  end if;
  return new;
end;
$$;

create trigger mass_org_units_before
  before insert or update on public.mass_org_units
  for each row execute function private.mass_org_unit_before();

-- When a block / area is linked to another party area, the committees below
-- that follow it move too (each update fires this again one level down).
create function private.mass_org_unit_after() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.party_unit_id is distinct from old.party_unit_id then
    update public.mass_org_units c
       set party_unit_id = new.party_unit_id
     where c.parent_id = new.id and not c.party_link_own;
  end if;
  return null;
end;
$$;

create trigger mass_org_units_after
  after update of party_unit_id, party_link_own on public.mass_org_units
  for each row execute function private.mass_org_unit_after();

-- 3. People -----------------------------------------------------------------
-- Only what is needed: name, phone (the OTP login) and confirmation of 18+.
-- No caste, religion, address or date of birth.
create table public.mass_org_people (
  id uuid primary key default gen_random_uuid(),
  user_id uuid unique references auth.users (id) on delete set null,
  -- Set when the same phone belongs to a party member: one login, both spaces.
  member_id uuid unique references public.members (id) on delete set null,
  full_name text not null check (length(btrim(full_name)) > 1),
  phone text not null unique check (phone ~ '^91[6-9][0-9]{9}$'),
  adult_confirmed boolean not null check (adult_confirmed),
  is_demo boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create function private.mass_org_person_before() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  new.phone := regexp_replace(new.phone, '\D', '', 'g');
  if length(new.phone) = 10 then
    new.phone := '91' || new.phone;
  end if;
  if tg_op = 'UPDATE' then
    new.updated_at := now();
    if new.phone is distinct from old.phone then
      new.user_id := null;
      new.member_id := null;
    end if;
  end if;
  if new.user_id is null then
    select au.id into new.user_id from auth.users au where au.phone = new.phone;
  end if;
  if new.member_id is null then
    select m.id into new.member_id from public.members m where m.phone = new.phone;
  end if;
  return new;
end;
$$;

create trigger mass_org_people_before
  before insert or update on public.mass_org_people
  for each row execute function private.mass_org_person_before();

-- 4. Roles ------------------------------------------------------------------
create type public.mass_org_role as enum ('member', 'reporter', 'secretary', 'president');

create table public.mass_org_roles (
  id uuid primary key default gen_random_uuid(),
  person_id uuid not null references public.mass_org_people (id) on delete cascade,
  unit_id text not null references public.mass_org_units (id) on delete cascade,
  org_id text not null references public.mass_orgs (id),   -- filled in from the unit
  role public.mass_org_role not null,
  started_on date not null default current_date,
  ended_on date,
  given_by uuid references public.mass_org_people (id) on delete set null,
  is_demo boolean not null default false,
  created_at timestamptz not null default now(),
  constraint mass_org_roles_dates check (ended_on is null or ended_on >= started_on)
);
create index mass_org_roles_person_idx on public.mass_org_roles (person_id);
create index mass_org_roles_unit_idx on public.mass_org_roles (unit_id) where ended_on is null;
create index mass_org_roles_given_by_idx on public.mass_org_roles (given_by);
create index mass_org_roles_org_idx on public.mass_org_roles (org_id);
-- One secretary, one president and one reporter per committee at a time.
create unique index mass_org_roles_one_secretary on public.mass_org_roles (unit_id)
  where role = 'secretary' and ended_on is null;
create unique index mass_org_roles_one_president on public.mass_org_roles (unit_id)
  where role = 'president' and ended_on is null;
create unique index mass_org_roles_one_reporter on public.mass_org_roles (unit_id)
  where role = 'reporter' and ended_on is null;
-- A person is a member of one unit in each organisation.
create unique index mass_org_roles_one_home_unit on public.mass_org_roles (person_id, org_id)
  where role = 'member' and ended_on is null;
create unique index mass_org_roles_no_twice on public.mass_org_roles (person_id, unit_id, role)
  where ended_on is null;

create function private.mass_org_role_before() returns trigger
language plpgsql set search_path = '' as $$
declare
  v_org text;
  v_rank smallint;
begin
  select u.org_id, l.rank into v_org, v_rank
    from public.mass_org_units u
    join public.mass_org_levels l on l.org_id = u.org_id and l.key = u.level_key
   where u.id = new.unit_id;
  new.org_id := v_org;
  if new.role = 'member' and v_rank <> (select max(l.rank) from public.mass_org_levels l
                                         where l.org_id = v_org) then
    raise exception 'Members belong to a unit, not to a committee above it';
  end if;
  return new;
end;
$$;

create trigger mass_org_roles_before
  before insert or update on public.mass_org_roles
  for each row execute function private.mass_org_role_before();

-- 5. Login link -------------------------------------------------------------
-- The existing trigger on auth.users links a party member by phone; it now
-- links a DYFI / SFI person with the same phone as well.
create or replace function private.link_member_to_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.phone is not null and new.phone <> '' then
    update public.members
       set user_id = new.id
     where phone = new.phone and user_id is null;
    update public.mass_org_people
       set user_id = new.id
     where phone = new.phone and user_id is null;
  end if;
  return new;
end;
$$;

-- 6. Who can see what ---------------------------------------------------------
create function private.mo_my_person_id() returns uuid
language sql stable security definer set search_path = '' as $$
  select p.id from public.mass_org_people p where p.user_id = (select auth.uid())
$$;

-- Committees where I am secretary, president or reporter (any organisation).
create function private.mo_my_office_unit_ids() returns text[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(r.unit_id), '{}')
    from public.mass_org_roles r
   where r.person_id = (select private.mo_my_person_id())
     and r.ended_on is null and r.role <> 'member'
$$;

-- Office-bearers see their committee and everything below it.
create function private.mo_visible_unit_ids() returns text[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(u.id), '{}')
    from public.mass_org_units u
   where u.ancestors && (select private.mo_my_office_unit_ids())
$$;

-- My own units and every committee above them (members see who leads them).
create function private.mo_my_upward_unit_ids() returns text[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct a), '{}')
    from public.mass_org_roles r
    join public.mass_org_units u on u.id = r.unit_id,
         unnest(u.ancestors) a
   where r.person_id = (select private.mo_my_person_id()) and r.ended_on is null
$$;

-- Party side: committees linked to a party area where I am the area secretary,
-- the district secretary above it, or the State office. (The mass organisation
-- in-charge job is added with the Access screen.)
create function private.mo_party_unit_ids() returns text[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(mu.id), '{}')
    from public.mass_org_units mu
    join public.units pu on pu.id = mu.party_unit_id
   where pu.ancestors && (select private.my_secretary_unit_ids())
      or (select private.is_state_office())
$$;

alter table public.mass_orgs enable row level security;
alter table public.mass_org_levels enable row level security;
alter table public.mass_org_units enable row level security;
alter table public.mass_org_people enable row level security;
alter table public.mass_org_roles enable row level security;

create policy "Signed-in users see the organisations" on public.mass_orgs
  for select to authenticated using (true);
create policy "Signed-in users see level names" on public.mass_org_levels
  for select to authenticated using (true);
create policy "Signed-in users see committees" on public.mass_org_units
  for select to authenticated using (true);

-- Roles: my own; everything below a committee where I hold office; office-bearers
-- above my unit; office-bearers (never ordinary members) for the party side.
create policy "Roles by tree" on public.mass_org_roles
  for select to authenticated using (
    person_id = (select private.mo_my_person_id())
    or unit_id = any ((select private.mo_visible_unit_ids())::text[])
    or (role <> 'member' and (
          unit_id = any ((select private.mo_my_upward_unit_ids())::text[])
       or unit_id = any ((select private.mo_party_unit_ids())::text[])))
  );

create policy "People by tree" on public.mass_org_people
  for select to authenticated using (
    user_id = (select auth.uid())
    or exists (
      select 1 from public.mass_org_roles r
       where r.person_id = mass_org_people.id and r.ended_on is null
         and (r.unit_id = any ((select private.mo_visible_unit_ids())::text[])
              or (r.role <> 'member' and (
                    r.unit_id = any ((select private.mo_my_upward_unit_ids())::text[])
                 or r.unit_id = any ((select private.mo_party_unit_ids())::text[])))))
  );

-- Read only from the app for now; adding people and roles comes with the
-- screens, through functions that check who may do it.
revoke all on public.mass_orgs, public.mass_org_levels, public.mass_org_units,
              public.mass_org_people, public.mass_org_roles from anon, authenticated;
grant select on public.mass_orgs, public.mass_org_levels, public.mass_org_units,
                public.mass_org_people, public.mass_org_roles to authenticated;

revoke all on function private.mass_org_unit_before(), private.mass_org_unit_after(),
  private.mass_org_person_before(), private.mass_org_role_before() from public, anon, authenticated;
revoke all on function private.mo_my_person_id(), private.mo_my_office_unit_ids(),
  private.mo_visible_unit_ids(), private.mo_my_upward_unit_ids(), private.mo_party_unit_ids()
  from public, anon;
grant execute on function private.mo_my_person_id(), private.mo_my_office_unit_ids(),
  private.mo_visible_unit_ids(), private.mo_my_upward_unit_ids(), private.mo_party_unit_ids()
  to authenticated;

comment on table public.mass_org_units is 'DYFI / SFI committees, own tree, linked to a party Area Committee at block / area level.';
comment on table public.mass_org_people is 'DYFI / SFI people: name, phone and 18+ confirmation only. Never mixed into public.members.';
