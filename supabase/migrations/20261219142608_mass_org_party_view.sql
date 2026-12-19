-- Step 4: the party Area Committee's view of DYFI and SFI.
--
-- Who sees a mass organisation linked to a party Area Committee:
--   full    : the area secretary, a secretary above the area (district,
--             State), the State office, and that organisation's in-charge
--             for the area. Same people as private.mo_party_unit_ids().
--   summary : anyone else with a seat on the Area Committee or on a
--             committee above it. Programme names, dates, places and counts
--             only: no one-line outcome, no photos, no names of people.
-- Ordinary DYFI / SFI members are never visible to the party side.

create function private.mo_party_area_access()
returns table (area_id text, area_name text, org_id text, full_access boolean)
language sql
stable
security definer
set search_path = ''
as $$
  with me as (
    select private.my_member_id()          as mid,
           private.my_seat_unit_ids()      as seats,
           private.my_secretary_unit_ids() as secs,
           private.is_state_office()       as state
  ),
  linked as (
    select distinct mu.party_unit_id as area_id, mu.org_id
      from public.mass_org_units mu
      join public.mass_org_levels l
        on l.org_id = mu.org_id and l.key = mu.level_key and l.reports_to_party
     where mu.party_unit_id is not null
  ),
  rows as (
    select pu.id as area_id, pu.name as area_name, linked.org_id,
           (pu.ancestors && me.secs) or me.state
             or exists (select 1 from public.mass_org_incharges i
                         where i.member_id = me.mid and i.unit_id = pu.id and i.org_id = linked.org_id
                           and i.revoked_at is null and (i.ends_at is null or i.ends_at > now())) as full_access,
           pu.ancestors && me.seats as seated
      from linked
      join public.units pu on pu.id = linked.area_id
     cross join me
     where me.mid is not null
  )
  select area_id, area_name, org_id, full_access
    from rows
   where full_access or seated
$$;

create function public.mo_party_areas()
returns table (area_id text, area_name text, org_id text, full_access boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select * from private.mo_party_area_access() order by area_name, org_id
$$;

create function public.mo_party_programmes(
  p_from timestamptz default now() - interval '120 days',
  p_to   timestamptz default now() + interval '365 days'
)
returns table (
  id uuid, org_id text, unit_id text, area_id text, kind text, title text,
  starts_at timestamptz, venue text, campaign text, status text,
  going integer, attended integer, kind_count integer,
  outcome text, photos text[], logged_at timestamptz, full_access boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.org_id, p.unit_id, u.party_unit_id, p.kind, p.title,
         p.starts_at, p.venue, p.campaign, p.status,
         p.going, p.attended, p.kind_count,
         case when a.full_access then p.outcome end,
         case when a.full_access then p.photos else '{}'::text[] end,
         p.logged_at, a.full_access
    from public.mass_org_programmes p
    join public.mass_org_units u on u.id = p.unit_id
    join private.mo_party_area_access() a
      on a.area_id = u.party_unit_id and a.org_id = p.org_id
   where p.starts_at >= p_from and p.starts_at < p_to
   order by p.starts_at
   limit 3000
$$;

revoke all on function private.mo_party_area_access() from public, anon;
revoke all on function public.mo_party_areas() from public, anon;
revoke all on function public.mo_party_programmes(timestamptz, timestamptz) from public, anon;
grant execute on function public.mo_party_areas() to authenticated;
grant execute on function public.mo_party_programmes(timestamptz, timestamptz) to authenticated;
