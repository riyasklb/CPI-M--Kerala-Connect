-- CPI(M) Kerala Connect: initial schema.
--
-- Committee tree (State > District > Area > Local > Branch), members and
-- their positions, meetings with minutes, tasks, circulars with replies,
-- and the public forms (membership, volunteering, issue reports).
--
-- Access rule: a member sees every unit at or below a committee they sit
-- on; a secretary manages (writes to) their own committee and reviews the
-- public forms sent to units below it. Enforced with row level security.

-- ------------------------------------------------------------------ types

create type public.org_level as enum ('state', 'district', 'area', 'local', 'branch');
create type public.committee_role as enum ('secretary', 'secretariat', 'member');
create type public.meeting_status as enum ('scheduled', 'held');
create type public.action_status as enum ('open', 'in_progress', 'done');
create type public.reply_status as enum ('pending', 'acknowledged', 'acted_on');
create type public.application_kind as enum ('join', 'renew');
create type public.application_status as enum ('pending', 'approved', 'declined');
create type public.issue_status as enum ('new', 'in_progress', 'resolved');

-- ------------------------------------------------------------------ units

create table public.units (
  id text primary key,
  parent_id text references public.units (id) on delete restrict,
  level public.org_level not null,
  name text not null,
  place text not null,
  -- This unit and every unit above it, filled in by a trigger.
  ancestors text[] not null default '{}',
  is_demo boolean not null default false,
  created_at timestamptz not null default now(),
  constraint units_root_has_no_parent check ((level = 'state') = (parent_id is null))
);
create index units_parent_id_idx on public.units (parent_id);
create index units_ancestors_idx on public.units using gin (ancestors);
create index units_level_idx on public.units (level);

create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;

create function private.set_unit_ancestors() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.ancestors := coalesce(
    (select u.ancestors from public.units u where u.id = new.parent_id),
    '{}'::text[]
  ) || new.id;
  return new;
end;
$$;

-- ---------------------------------------------------------------- members

create table public.members (
  id uuid primary key default gen_random_uuid(),
  -- Set when the member first logs in with their phone number.
  user_id uuid unique references auth.users (id) on delete set null,
  full_name text not null,
  -- Same format as auth.users.phone: country code and number, digits only.
  phone text not null unique check (phone ~ '^91[0-9]{10}$'),
  occupation text not null default '',
  member_since smallint,
  home_branch_id text not null references public.units (id) on delete restrict,
  membership_number text unique,
  is_demo boolean not null default false,
  created_at timestamptz not null default now()
);
create index members_home_branch_id_idx on public.members (home_branch_id);

-- A position on a committee.
create table public.seats (
  id uuid primary key default gen_random_uuid(),
  unit_id text not null references public.units (id) on delete cascade,
  member_id uuid not null references public.members (id) on delete cascade,
  role public.committee_role not null,
  created_at timestamptz not null default now(),
  unique (unit_id, member_id)
);
create index seats_member_id_idx on public.seats (member_id);
create unique index seats_one_secretary_idx on public.seats (unit_id) where role = 'secretary';

-- --------------------------------------------------------------- meetings

create table public.meetings (
  id uuid primary key default gen_random_uuid(),
  unit_id text not null references public.units (id) on delete cascade,
  title text not null,
  starts_at timestamptz not null,
  venue text not null default '',
  agenda text[] not null default '{}',
  -- Discussion notes, one per agenda item (same order as agenda).
  agenda_notes text[] not null default '{}',
  summary text not null default '',
  status public.meeting_status not null default 'scheduled',
  minutes_recorded_at timestamptz,
  created_by uuid references public.members (id) on delete set null,
  created_at timestamptz not null default now()
);
create index meetings_unit_starts_idx on public.meetings (unit_id, starts_at);
create index meetings_created_by_idx on public.meetings (created_by);

-- Tasks, including decisions taken at a meeting.
create table public.action_items (
  id uuid primary key default gen_random_uuid(),
  unit_id text not null references public.units (id) on delete cascade,
  meeting_id uuid references public.meetings (id) on delete set null,
  agenda_index smallint,
  title text not null,
  assignee_id uuid references public.members (id) on delete set null,
  due date not null,
  status public.action_status not null default 'open',
  created_by uuid references public.members (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index action_items_unit_id_idx on public.action_items (unit_id);
create index action_items_meeting_id_idx on public.action_items (meeting_id);
create index action_items_assignee_id_idx on public.action_items (assignee_id);
create index action_items_created_by_idx on public.action_items (created_by);

-- -------------------------------------------------------------- circulars

create table public.circulars (
  id uuid primary key default gen_random_uuid(),
  from_unit_id text not null references public.units (id) on delete cascade,
  -- Set when a committee passes a circular from above on to its units.
  parent_id uuid references public.circulars (id) on delete cascade,
  subject text not null,
  body text not null,
  urgent boolean not null default false,
  issued_at timestamptz not null default now(),
  due_by date,
  created_by uuid references public.members (id) on delete set null
);
create index circulars_from_unit_id_idx on public.circulars (from_unit_id);
create index circulars_parent_id_idx on public.circulars (parent_id);
create index circulars_created_by_idx on public.circulars (created_by);

-- One row per committee a circular goes to, holding its reply.
create table public.circular_targets (
  circular_id uuid not null references public.circulars (id) on delete cascade,
  unit_id text not null references public.units (id) on delete cascade,
  status public.reply_status not null default 'pending',
  note text not null default '',
  responded_at timestamptz,
  primary key (circular_id, unit_id)
);
create index circular_targets_unit_id_idx on public.circular_targets (unit_id);

-- ----------------------------------------------------------- public forms

create table public.membership_applications (
  id uuid primary key default gen_random_uuid(),
  kind public.application_kind not null,
  full_name text not null,
  age smallint not null check (age >= 18 and age < 130),
  phone text not null check (phone ~ '^[0-9+ ]{10,15}$'),
  occupation text not null default '',
  locality text not null,
  branch_id text not null references public.units (id) on delete restrict,
  recommended_by text not null default '',
  membership_number text not null default '',
  status public.application_status not null default 'pending',
  decision_note text not null default '',
  decided_by uuid references public.members (id) on delete set null,
  submitted_at timestamptz not null default now()
);
create index membership_applications_branch_id_idx on public.membership_applications (branch_id);
create index membership_applications_decided_by_idx on public.membership_applications (decided_by);

create table public.volunteer_signups (
  id uuid primary key default gen_random_uuid(),
  full_name text not null,
  phone text not null check (phone ~ '^[0-9+ ]{10,15}$'),
  age smallint not null check (age >= 16 and age < 130),
  branch_id text not null references public.units (id) on delete restrict,
  skills text[] not null default '{}',
  availability text not null default '',
  note text not null default '',
  contacted boolean not null default false,
  submitted_at timestamptz not null default now()
);
create index volunteer_signups_branch_id_idx on public.volunteer_signups (branch_id);

create table public.public_issues (
  id uuid primary key default gen_random_uuid(),
  full_name text not null,
  phone text not null check (phone ~ '^[0-9+ ]{10,15}$'),
  branch_id text not null references public.units (id) on delete restrict,
  description text not null check (length(description) between 5 and 2000),
  status public.issue_status not null default 'new',
  submitted_at timestamptz not null default now()
);
create index public_issues_branch_id_idx on public.public_issues (branch_id);

-- ------------------------------------------------- helper functions (private)
-- Kept out of the exposed schema. SECURITY DEFINER so policies can look up
-- the caller's positions without RLS recursion; every one is limited to the
-- caller via auth.uid().

create trigger units_set_ancestors
  before insert or update of parent_id on public.units
  for each row execute function private.set_unit_ancestors();

create function private.my_member_id() returns uuid
language sql stable security definer set search_path = '' as $$
  select m.id from public.members m where m.user_id = (select auth.uid())
$$;

-- Committees the caller sits on.
create function private.my_seat_unit_ids() returns text[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(s.unit_id), '{}')
  from public.seats s
  join public.members m on m.id = s.member_id
  where m.user_id = (select auth.uid())
$$;

-- Committees where the caller is the secretary.
create function private.my_secretary_unit_ids() returns text[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(s.unit_id), '{}')
  from public.seats s
  join public.members m on m.id = s.member_id
  where m.user_id = (select auth.uid()) and s.role = 'secretary'
$$;

-- Every unit at or below a committee the caller sits on, plus their own branch.
create function private.visible_unit_ids() returns text[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(u.id), '{}')
  from public.units u
  where u.ancestors && (select private.my_seat_unit_ids())
     or u.id = (select m.home_branch_id from public.members m
                where m.user_id = (select auth.uid()))
$$;

-- Every unit at or below a committee where the caller is secretary.
create function private.managed_unit_ids() returns text[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(u.id), '{}')
  from public.units u
  where u.ancestors && (select private.my_secretary_unit_ids())
$$;

-- Circulars sent from, or to, a unit the caller can see.
create function private.visible_circular_ids() returns uuid[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct c.id), '{}')
  from public.circulars c
  left join public.circular_targets t on t.circular_id = c.id
  where c.from_unit_id = any ((select private.visible_unit_ids())::text[])
     or t.unit_id = any ((select private.visible_unit_ids())::text[])
$$;

revoke execute on all functions in schema private from public, anon;
grant execute on function
  private.my_member_id(),
  private.my_seat_unit_ids(),
  private.my_secretary_unit_ids(),
  private.visible_unit_ids(),
  private.managed_unit_ids(),
  private.visible_circular_ids()
to authenticated;

-- Link a phone login to the member with that number.
create function private.link_member_to_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.phone is not null and new.phone <> '' then
    update public.members
       set user_id = new.id
     where phone = new.phone and user_id is null;
  end if;
  return new;
end;
$$;
revoke execute on function private.link_member_to_user() from public, anon, authenticated;

create trigger on_auth_user_phone_link
  after insert or update of phone on auth.users
  for each row execute function private.link_member_to_user();

create function private.touch_updated_at() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end;
$$;
create trigger action_items_touch
  before update on public.action_items
  for each row execute function private.touch_updated_at();

-- --------------------------------------------------- row level security

alter table public.units enable row level security;
alter table public.members enable row level security;
alter table public.seats enable row level security;
alter table public.meetings enable row level security;
alter table public.action_items enable row level security;
alter table public.circulars enable row level security;
alter table public.circular_targets enable row level security;
alter table public.membership_applications enable row level security;
alter table public.volunteer_signups enable row level security;
alter table public.public_issues enable row level security;

-- Units: committee names are public (the branch picker on the public forms).
create policy "Anyone can see committees"
  on public.units for select to anon, authenticated using (true);

-- Members: yourself, and people in units you can see.
create policy "Members see members in their area"
  on public.members for select to authenticated
  using (
    user_id = (select auth.uid())
    or home_branch_id = any ((select private.visible_unit_ids())::text[])
    or exists (
      select 1 from public.seats s
      where s.member_id = members.id
        and s.unit_id = any ((select private.visible_unit_ids())::text[])
    )
  );

create policy "Members see positions in their area"
  on public.seats for select to authenticated
  using (unit_id = any ((select private.visible_unit_ids())::text[]));

-- Meetings: seen in your area; written by the committee's secretary.
create policy "Members see meetings in their area"
  on public.meetings for select to authenticated
  using (unit_id = any ((select private.visible_unit_ids())::text[]));
create policy "Secretaries add meetings"
  on public.meetings for insert to authenticated
  with check (unit_id = any ((select private.my_secretary_unit_ids())::text[]));
create policy "Secretaries update meetings"
  on public.meetings for update to authenticated
  using (unit_id = any ((select private.my_secretary_unit_ids())::text[]))
  with check (unit_id = any ((select private.my_secretary_unit_ids())::text[]));
create policy "Secretaries delete meetings"
  on public.meetings for delete to authenticated
  using (unit_id = any ((select private.my_secretary_unit_ids())::text[]));

-- Tasks: seen in your area or when assigned to you; the secretary adds
-- them; the secretary or the person responsible updates them.
create policy "Members see tasks in their area"
  on public.action_items for select to authenticated
  using (
    unit_id = any ((select private.visible_unit_ids())::text[])
    or assignee_id = (select private.my_member_id())
  );
create policy "Secretaries add tasks"
  on public.action_items for insert to authenticated
  with check (unit_id = any ((select private.my_secretary_unit_ids())::text[]));
create policy "Secretaries and assignees update tasks"
  on public.action_items for update to authenticated
  using (
    unit_id = any ((select private.my_secretary_unit_ids())::text[])
    or assignee_id = (select private.my_member_id())
  )
  with check (
    unit_id = any ((select private.my_secretary_unit_ids())::text[])
    or assignee_id = (select private.my_member_id())
  );
create policy "Secretaries delete tasks"
  on public.action_items for delete to authenticated
  using (unit_id = any ((select private.my_secretary_unit_ids())::text[]));

-- Circulars: seen when sent from or to your area; issued by a secretary
-- from their own committee.
create policy "Members see circulars for their area"
  on public.circulars for select to authenticated
  using (id = any ((select private.visible_circular_ids())::uuid[]));
create policy "Secretaries issue circulars"
  on public.circulars for insert to authenticated
  with check (from_unit_id = any ((select private.my_secretary_unit_ids())::text[]));

create policy "Members see circular replies for their area"
  on public.circular_targets for select to authenticated
  using (circular_id = any ((select private.visible_circular_ids())::uuid[]));
create policy "Secretaries address their circulars"
  on public.circular_targets for insert to authenticated
  with check (
    exists (
      select 1 from public.circulars c
      where c.id = circular_targets.circular_id
        and c.from_unit_id = any ((select private.my_secretary_unit_ids())::text[])
    )
  );
create policy "Secretaries reply for their committee"
  on public.circular_targets for update to authenticated
  using (unit_id = any ((select private.my_secretary_unit_ids())::text[]))
  with check (unit_id = any ((select private.my_secretary_unit_ids())::text[]));

-- Public forms: anyone can send one (new rows only); secretaries of the
-- branch or a committee above it can read and act on them.
create policy "Anyone can apply for membership"
  on public.membership_applications for insert to anon, authenticated
  with check (status = 'pending' and decided_by is null and decision_note = '');
create policy "Secretaries see applications in their area"
  on public.membership_applications for select to authenticated
  using (branch_id = any ((select private.managed_unit_ids())::text[]));
create policy "Secretaries decide applications in their area"
  on public.membership_applications for update to authenticated
  using (branch_id = any ((select private.managed_unit_ids())::text[]))
  with check (branch_id = any ((select private.managed_unit_ids())::text[]));

create policy "Anyone can offer to volunteer"
  on public.volunteer_signups for insert to anon, authenticated
  with check (contacted = false);
create policy "Secretaries see volunteers in their area"
  on public.volunteer_signups for select to authenticated
  using (branch_id = any ((select private.managed_unit_ids())::text[]));
create policy "Secretaries update volunteers in their area"
  on public.volunteer_signups for update to authenticated
  using (branch_id = any ((select private.managed_unit_ids())::text[]))
  with check (branch_id = any ((select private.managed_unit_ids())::text[]));

create policy "Anyone can report an issue"
  on public.public_issues for insert to anon, authenticated
  with check (status = 'new');
create policy "Secretaries see issues in their area"
  on public.public_issues for select to authenticated
  using (branch_id = any ((select private.managed_unit_ids())::text[]));
create policy "Secretaries update issues in their area"
  on public.public_issues for update to authenticated
  using (branch_id = any ((select private.managed_unit_ids())::text[]))
  with check (branch_id = any ((select private.managed_unit_ids())::text[]));

-- ------------------------------------------- Data API access (explicit)
-- New tables are not exposed automatically; grant what the app needs.
-- RLS above still decides which rows each person gets.

grant usage on schema public to anon, authenticated;
grant usage on type
  public.org_level, public.committee_role, public.meeting_status,
  public.action_status, public.reply_status, public.application_kind,
  public.application_status, public.issue_status
to anon, authenticated;

grant select on public.units to anon, authenticated;
grant select on public.members, public.seats to authenticated;
grant select, insert, update, delete on public.meetings, public.action_items to authenticated;
grant select, insert on public.circulars to authenticated;
grant select, insert, update on public.circular_targets to authenticated;

grant insert on public.membership_applications, public.volunteer_signups, public.public_issues to anon;
grant select, insert, update on public.membership_applications, public.volunteer_signups, public.public_issues to authenticated;
