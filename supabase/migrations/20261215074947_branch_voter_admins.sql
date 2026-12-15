-- Voter admins chosen by a secretary for one or more of their branches.
-- They see and update only those branches' voters. They cannot link houses,
-- upload rolls or appoint others. It lasts until a secretary changes it.

create table public.branch_voter_admins (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references public.members (id) on delete cascade,
  branch_id text not null references public.units (id) on delete cascade,
  granted_by uuid references public.members (id) on delete set null,
  created_at timestamptz not null default now(),
  revoked_at timestamptz,
  revoked_by uuid references public.members (id) on delete set null
);
create unique index branch_voter_admins_active_uq on public.branch_voter_admins (member_id, branch_id) where revoked_at is null;
create index branch_voter_admins_branch_idx on public.branch_voter_admins (branch_id);
create index branch_voter_admins_granted_by_idx on public.branch_voter_admins (granted_by);
create index branch_voter_admins_revoked_by_idx on public.branch_voter_admins (revoked_by);

-- Read and written only through the functions below.
alter table public.branch_voter_admins enable row level security;
revoke all on public.branch_voter_admins from anon, authenticated;

-- Branches I was chosen for. Stops by itself if my membership stops.
create function private.my_voter_admin_branch_ids()
returns text[]
language sql stable security definer set search_path to ''
as $$
  select coalesce(array_agg(a.branch_id), '{}')
  from public.branch_voter_admins a
  join public.members m on m.id = a.member_id
  where m.user_id = (select auth.uid()) and m.status = 'active' and a.revoked_at is null
$$;

-- Branches under my committee: only these may I choose voter admins for.
create function private.my_secretary_branch_ids()
returns text[]
language sql stable security definer set search_path to ''
as $$
  select coalesce(array_agg(distinct b.id), '{}')
  from public.units b
  where b.level = 'branch' and b.ancestors && (select private.my_secretary_unit_ids())
$$;

revoke all on function private.my_voter_admin_branch_ids() from public;
revoke all on function private.my_secretary_branch_ids() from public;

-- A chosen branch counts like a branch secretary's own branch: for seeing
-- (no levels asked) and updating ('branch' asked), never for linking houses.
create or replace function private.voter_branch_ids(p_levels text[] default null::text[])
returns text[]
language sql stable security definer set search_path to ''
as $$
  select coalesce(array_agg(distinct x.id), '{}')
  from (
    select b.id
    from public.units s
    join public.units b on b.level = 'branch' and s.id = any (b.ancestors)
    where s.id = any (array(select unnest(private.my_secretary_unit_ids())))
      and (p_levels is null or s.level::text = any (p_levels))
    union all
    select a.id from unnest(private.my_voter_admin_branch_ids()) a(id)
    where p_levels is null or 'branch' = any (p_levels)
  ) x
$$;

-- Choose a member's branches. Only branches of mine change; what another
-- secretary gave stays. An empty list removes them from all of mine.
create function public.voter_admin_set(p_member_id uuid, p_branch_ids text[])
returns void
language plpgsql security definer set search_path to ''
as $$
declare
  mine text[] := private.my_secretary_branch_ids();
  me uuid := private.my_member_id();
  want text[] := coalesce(p_branch_ids, '{}');
  added text[];
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if mine = '{}' or not (want <@ mine) then
    raise exception 'You can choose voter admins only for your own branches.' using errcode = '42501';
  end if;
  if want <> '{}' then
    if p_member_id = me then
      raise exception 'You already look after these voters.' using errcode = 'P0001';
    end if;
    if not exists (
      select 1 from public.members m
      where m.id = p_member_id and m.status = 'active'
        and (m.home_branch_id = any (private.managed_unit_ids())
          or exists (select 1 from public.seats s where s.member_id = m.id and s.unit_id = any (private.managed_unit_ids())))
    ) then
      raise exception 'Choose an active member from your own area.' using errcode = 'P0001';
    end if;
  end if;

  update public.branch_voter_admins a set revoked_at = now(), revoked_by = me
  where a.member_id = p_member_id and a.revoked_at is null
    and a.branch_id = any (mine) and not (a.branch_id = any (want));

  with ins as (
    insert into public.branch_voter_admins (member_id, branch_id, granted_by)
    select p_member_id, w.id, me from (select distinct unnest(want) as id) w
    on conflict (member_id, branch_id) where revoked_at is null do nothing
    returning branch_id
  ) select array_agg(branch_id) into added from ins;

  if added is not null then
    perform private.notify_push(jsonb_build_object(
      'type', 'direct', 'member_ids', jsonb_build_array(p_member_id),
      'title', 'You are now a voter admin',
      'body', (select string_agg(u.name, ', ' order by u.name) from public.units u where u.id = any (added))
              || ' · open the Voters tab',
      'data', jsonb_build_object('type', 'voter_admin')));
  end if;
end $$;

-- Voter admins of my branches: now, or (p_past) the ones already removed.
create function public.voter_admins(p_past boolean default false)
returns table (member_id uuid, member_name text, branch_id text, branch_name text,
               given_by text, given_at timestamptz, removed_by text, removed_at timestamptz,
               updated bigint, last_update timestamptz)
language plpgsql stable security definer set search_path to ''
as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  select a.member_id, m.full_name, a.branch_id, u.name,
         g.full_name, a.created_at, r.full_name, a.revoked_at,
         coalesce(n.c, 0), n.last_at
  from public.branch_voter_admins a
  join public.members m on m.id = a.member_id
  join public.units u on u.id = a.branch_id
  left join public.members g on g.id = a.granted_by
  left join public.members r on r.id = a.revoked_by
  left join lateral (
    select count(*) as c, max(f.updated_at) as last_at
    from public.voter_field_notes f
    join public.voters v on v.id = f.voter_id
    where f.updated_by = m.user_id and v.branch_id = a.branch_id) n on not p_past
  where a.branch_id = any (array(select unnest(private.my_secretary_branch_ids())))
    and (a.revoked_at is not null) = p_past
  order by case when p_past then a.revoked_at end desc, m.full_name, u.name
  limit case when p_past then 100 end;
end $$;

-- What the app needs to know about me, now with the branches I was chosen for.
create or replace function public.voter_my_access()
returns jsonb
language sql stable security definer set search_path to ''
as $$
  select jsonb_build_object(
    'secretary', u.id is not null,
    'unit_id', u.id, 'unit_name', u.name, 'level', u.level,
    'can_link', coalesce(u.level <> 'branch', false),
    'can_update', exists (select 1 from public.units x where x.level in ('branch', 'local')
                          and x.id = any (array(select unnest(private.my_secretary_unit_ids()))))
                  or private.my_voter_admin_branch_ids() <> '{}',
    'upload_acs', to_jsonb(private.roll_upload_ac_numbers()),
    'admin_branches', coalesce((
      select jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'given_by', g.full_name, 'given_at', a.created_at) order by b.name)
      from public.branch_voter_admins a
      join public.units b on b.id = a.branch_id
      left join public.members g on g.id = a.granted_by
      where a.member_id = private.my_member_id() and a.revoked_at is null
        and a.branch_id = any (private.my_voter_admin_branch_ids())), '[]'::jsonb))
  from (select 1) one
  left join lateral (
    select s.id, s.name, s.level from public.units s
    where s.id = any (array(select unnest(private.my_secretary_unit_ids())))
    order by cardinality(s.ancestors) limit 1) u on true
$$;

revoke all on function public.voter_admin_set(uuid, text[]) from public, anon;
revoke all on function public.voter_admins(boolean) from public, anon;
grant execute on function public.voter_admin_set(uuid, text[]) to authenticated, service_role;
grant execute on function public.voter_admins(boolean) to authenticated, service_role;
