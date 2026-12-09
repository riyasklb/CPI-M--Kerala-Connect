-- Local issues reported by party members from the app. Each report goes
-- to the member's local committee (the client picks the committee above
-- the member's branch). The member sees their own reports; the secretary
-- of that committee, and of the committees above it, see and answer them.

-- Committees a member may report to: their own branch and every unit
-- above it, plus the units they sit on and everything above those.
create function private.my_report_unit_ids() returns text[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct a), '{}')
  from (
    select unnest(u.ancestors) as a
    from public.members m
    join public.units u on u.id = m.home_branch_id
    where m.user_id = (select auth.uid())
    union
    select unnest(u.ancestors)
    from public.seats s
    join public.members m on m.id = s.member_id
    join public.units u on u.id = s.unit_id
    where m.user_id = (select auth.uid())
  ) x
$$;
revoke all on function private.my_report_unit_ids() from public;
grant execute on function private.my_report_unit_ids() to authenticated;

create table public.member_issues (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references public.members (id) on delete cascade
    default private.my_member_id(),
  -- The committee it goes to (normally the member's local committee).
  unit_id text not null references public.units (id) on delete restrict,
  category text not null default 'other'
    check (category in ('road', 'water', 'electricity', 'waste', 'health', 'welfare', 'other')),
  place text not null default '' check (length(place) <= 200),
  description text not null check (length(trim(description)) between 5 and 2000),
  status public.issue_status not null default 'new',
  reply text not null default '' check (length(reply) <= 2000),
  replied_by uuid references public.members (id) on delete set null,
  replied_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index member_issues_unit_id_idx on public.member_issues (unit_id, created_at desc);
create index member_issues_member_id_idx on public.member_issues (member_id, created_at desc);
create index member_issues_replied_by_idx on public.member_issues (replied_by);

create trigger member_issues_touch
  before update on public.member_issues
  for each row execute function private.touch_updated_at();

alter table public.member_issues enable row level security;

create policy "Members report issues to their committees" on public.member_issues
  for insert to authenticated
  with check (
    member_id = (select private.my_member_id())
    and status = 'new'
    and reply = ''
    and replied_by is null
    and unit_id = any ((select private.my_report_unit_ids())::text[])
  );
create policy "Members see their reports; secretaries see their area" on public.member_issues
  for select to authenticated
  using (
    member_id = (select private.my_member_id())
    or unit_id = any ((select private.managed_unit_ids())::text[])
  );
create policy "Secretaries answer issues in their area" on public.member_issues
  for update to authenticated
  using (unit_id = any ((select private.managed_unit_ids())::text[]))
  with check (unit_id = any ((select private.managed_unit_ids())::text[]));

grant select, insert on public.member_issues to authenticated;
grant update (status, reply, replied_by, replied_at) on public.member_issues to authenticated;
