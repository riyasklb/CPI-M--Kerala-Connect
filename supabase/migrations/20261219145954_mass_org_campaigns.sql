-- Step 7: campaigns, and office-bearers for the State and district.
--
-- A State or district committee of DYFI / SFI starts a campaign (title,
-- what it is about, a suggested programme type, from / to). The
-- office-bearers of every committee below are told. When a unit plans a
-- programme it can mark it as part of a running campaign; the results
-- (units that took part, programmes, people) add up by themselves, with a
-- line for every block / area.

create table public.mass_org_campaigns (
  id          uuid primary key default gen_random_uuid(),
  org_id      text not null references public.mass_orgs (id),
  unit_id     text not null references public.mass_org_units (id) on delete cascade,
  title       text not null check (length(btrim(title)) between 3 and 80),
  description text not null default '' check (length(description) <= 600),
  kind        text,
  starts_on   date not null,
  ends_on     date not null,
  created_by  uuid references public.mass_org_people (id),
  ended_by    uuid references public.mass_org_people (id),
  is_demo     boolean not null default false,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  check (ends_on >= starts_on),
  foreign key (org_id, kind) references public.mass_org_programme_kinds (org_id, key)
);
create index mass_org_campaigns_unit_idx on public.mass_org_campaigns (unit_id);
create index mass_org_campaigns_org_kind_idx on public.mass_org_campaigns (org_id, kind);
create index mass_org_campaigns_created_by_idx on public.mass_org_campaigns (created_by);
create index mass_org_campaigns_ended_by_idx on public.mass_org_campaigns (ended_by);

alter table public.mass_org_programmes
  add column campaign_id uuid references public.mass_org_campaigns (id) on delete set null;
create index mass_org_programmes_campaign_idx on public.mass_org_programmes (campaign_id);

-- Seen by everyone in the committee that started it and below (they take
-- part), and by office-bearers above it.
create function private.mo_can_see_campaign_unit(p_unit text)
returns boolean language sql stable security definer set search_path = ''
as $$
  select p_unit = any (private.mo_my_upward_unit_ids())
      or p_unit = any (private.mo_visible_unit_ids())
$$;

alter table public.mass_org_campaigns enable row level security;
create policy "Campaigns by tree" on public.mass_org_campaigns
  for select to authenticated
  using ((select private.mo_can_see_campaign_unit(unit_id)));
revoke all on public.mass_org_campaigns from anon;
grant select on public.mass_org_campaigns to authenticated;

-- Secretary or president of a committee that has blocks / areas below it
-- (State, district).
create function private.mo_can_start_campaign(p_unit text)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.mass_org_roles r
                  where r.person_id = private.mo_my_person_id() and r.unit_id = p_unit
                    and r.ended_on is null and r.role in ('secretary', 'president'))
     and exists (select 1 from public.mass_org_units b
                   join public.mass_org_levels l on l.org_id = b.org_id and l.key = b.level_key
                  where l.reports_to_party and b.id <> p_unit and b.ancestors @> array[p_unit])
$$;

create function public.mo_start_campaign(
  p_unit text, p_title text, p_description text, p_kind text,
  p_starts date, p_ends date, p_id uuid default null
)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  u public.mass_org_units;
  v_id uuid;
  v_org text;
  v_today date := (now() at time zone 'Asia/Kolkata')::date;
begin
  select * into u from public.mass_org_units where id = p_unit;
  if u.id is null or not private.mo_can_start_campaign(p_unit) then
    raise exception 'Only the secretary or president of a State or district committee can start a campaign.';
  end if;
  if length(btrim(coalesce(p_title, ''))) < 3 then
    raise exception 'Give the campaign a name.';
  end if;
  if p_starts is null or p_ends is null or p_ends < p_starts then
    raise exception 'Choose when the campaign starts and ends.';
  end if;
  if p_ends < v_today then
    raise exception 'The campaign must end today or later.';
  end if;
  if p_ends > p_starts + 366 then
    raise exception 'A campaign can run for a year at most.';
  end if;
  if p_kind is not null and not exists (select 1 from public.mass_org_programme_kinds
                                         where org_id = u.org_id and key = p_kind) then
    raise exception 'Choose the type of programme.';
  end if;

  if p_id is null then
    insert into public.mass_org_campaigns (org_id, unit_id, title, description, kind, starts_on, ends_on, created_by)
    values (u.org_id, p_unit, btrim(p_title), btrim(coalesce(p_description, '')), p_kind, p_starts, p_ends,
            private.mo_my_person_id())
    returning id into v_id;
    select short_name into v_org from public.mass_orgs where id = u.org_id;
    -- Office-bearers below plan the programmes: they are told.
    perform private.mo_push_people(
      array(select r.person_id from public.mass_org_roles r
              join public.mass_org_units ru on ru.id = r.unit_id
             where r.ended_on is null and r.role in ('secretary', 'president', 'reporter')
               and ru.ancestors @> array[p_unit]),
      'New campaign: ' || btrim(p_title),
      v_org || ' ' || u.name || ' · ' || to_char(p_starts, 'FMDD Mon') || ' to ' || to_char(p_ends, 'FMDD Mon'),
      jsonb_build_object('type', 'mo_campaign', 'campaign_id', v_id));
    return v_id;
  end if;

  update public.mass_org_campaigns
     set title = btrim(p_title), description = btrim(coalesce(p_description, '')), kind = p_kind,
         starts_on = p_starts, ends_on = p_ends, updated_at = now()
   where id = p_id and unit_id = p_unit;
  if not found then raise exception 'This campaign can no longer be changed.'; end if;
  return p_id;
end $$;

create function public.mo_end_campaign(p_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare c public.mass_org_campaigns;
begin
  select * into c from public.mass_org_campaigns where id = p_id;
  if c.id is null or not private.mo_can_start_campaign(c.unit_id) then
    raise exception 'Only the secretary or president of a State or district committee can start a campaign.';
  end if;
  update public.mass_org_campaigns
     set ends_on = least(ends_on, greatest(starts_on, (now() at time zone 'Asia/Kolkata')::date)),
         ended_by = private.mo_my_person_id(), updated_at = now()
   where id = p_id;
end $$;

-- What came of a campaign, overall and for each block / area below.
create function public.mo_campaign_results(p_id uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  c public.mass_org_campaigns;
  v jsonb;
begin
  select * into c from public.mass_org_campaigns where id = p_id;
  if c.id is null or not private.mo_can_see_campaign_unit(c.unit_id) then
    raise exception 'This campaign is not for your committee.';
  end if;
  with units as (
    select id, ancestors from public.mass_org_units
     where ancestors @> array[c.unit_id] and level_key = 'unit'
  ),
  progs as (
    select p.*, pu.ancestors as unit_ancestors
      from public.mass_org_programmes p
      join public.mass_org_units pu on pu.id = p.unit_id
     where p.campaign_id = c.id and p.status <> 'cancelled'
  ),
  reporting as (
    select b.id, b.name
      from public.mass_org_units b
      join public.mass_org_levels l on l.org_id = b.org_id and l.key = b.level_key and l.reports_to_party
     where b.ancestors @> array[c.unit_id]
  )
  select jsonb_build_object(
    'units_total', (select count(*) from units),
    'units_took_part', (select count(distinct unit_id) from progs where status = 'held' and unit_id in (select id from units)),
    'held', (select count(*) from progs where status = 'held'),
    'planned', (select count(*) from progs where status = 'planned' and starts_at >= now()),
    'took_part', (select coalesce(sum(attended), 0) from progs where status = 'held'),
    'kind_count', (select sum(kind_count) from progs where status = 'held'),
    'committees', (select coalesce(jsonb_agg(x order by x->>'name'), '[]'::jsonb) from (
       select jsonb_build_object(
         'unit_id', r.id, 'name', r.name,
         'units_total', (select count(*) from units u where u.ancestors @> array[r.id]),
         'units_took_part', (select count(distinct p.unit_id) from progs p
                              where p.status = 'held' and p.unit_ancestors @> array[r.id]
                                and p.unit_id in (select id from units)),
         'held', (select count(*) from progs p where p.status = 'held' and p.unit_ancestors @> array[r.id]),
         'took_part', (select coalesce(sum(p.attended), 0) from progs p
                        where p.status = 'held' and p.unit_ancestors @> array[r.id])) x
         from reporting r) t)
  ) into v;
  return v;
end $$;

-- Planning a programme can now link it to a running campaign.
drop function public.mo_plan_programme(text, text, text, timestamptz, text, text, text, boolean, uuid);

create function public.mo_plan_programme(
  p_unit text, p_kind text, p_title text, p_starts_at timestamptz,
  p_venue text default '', p_campaign text default '', p_notes text default '',
  p_notify boolean default true, p_id uuid default null, p_campaign_id uuid default null
)
returns uuid language plpgsql security definer set search_path = ''
as $function$
declare
  u public.mass_org_units;
  old public.mass_org_programmes;
  kname text;
  pid uuid;
  camp public.mass_org_campaigns;
  v_campaign text := btrim(coalesce(p_campaign, ''));
  v_day date := (p_starts_at at time zone 'Asia/Kolkata')::date;
begin
  select * into u from public.mass_org_units where id = p_unit;
  if u.id is null or not private.mo_can_log(p_unit) then
    raise exception 'Only office-bearers and the reporter can plan programmes.' using errcode = 'P0001';
  end if;
  select k.name into kname from public.mass_org_programme_kinds k where k.org_id = u.org_id and k.key = p_kind;
  if kname is null then raise exception 'Choose the type of programme.' using errcode = 'P0001'; end if;
  if p_starts_at is null or p_starts_at < now() - interval '1 hour' then
    raise exception 'Choose a date and time still to come.' using errcode = 'P0001';
  end if;
  if p_starts_at > now() + interval '1 year' then
    raise exception 'Choose a date within the next year.' using errcode = 'P0001';
  end if;
  if p_campaign_id is not null then
    select * into camp from public.mass_org_campaigns where id = p_campaign_id;
    if camp.id is null or camp.org_id <> u.org_id or not (u.ancestors @> array[camp.unit_id]) then
      raise exception 'This campaign is not for your committee.' using errcode = 'P0001';
    end if;
    if v_day < camp.starts_on or v_day > camp.ends_on then
      raise exception 'The programme date is outside the campaign.' using errcode = 'P0001';
    end if;
    v_campaign := camp.title;
  end if;

  if p_id is null then
    insert into public.mass_org_programmes (org_id, unit_id, kind, title, starts_at, venue, campaign, campaign_id, notes, created_by)
    values (u.org_id, p_unit, p_kind, btrim(p_title), p_starts_at, btrim(coalesce(p_venue, '')),
            v_campaign, p_campaign_id, btrim(coalesce(p_notes, '')), private.mo_my_person_id())
    returning id into pid;
    if p_notify then
      perform private.mo_push(private.mo_programme_audience(p_unit),
        (select short_name from public.mass_orgs where id = u.org_id) || ' · ' || btrim(p_title),
        private.mo_when(p_starts_at, p_venue) || ' · ' || u.name, pid);
    end if;
    return pid;
  end if;

  select * into old from public.mass_org_programmes where id = p_id;
  if old.id is null or old.unit_id <> p_unit or old.status <> 'planned' then
    raise exception 'This programme can no longer be changed.' using errcode = 'P0001';
  end if;
  update public.mass_org_programmes
     set kind = p_kind, title = btrim(p_title), starts_at = p_starts_at, venue = btrim(coalesce(p_venue, '')),
         campaign = v_campaign, campaign_id = p_campaign_id, notes = btrim(coalesce(p_notes, '')), updated_at = now(),
         reminded_eve_at = case when starts_at <> p_starts_at then null else reminded_eve_at end,
         reminded_day_at = case when starts_at <> p_starts_at then null else reminded_day_at end
   where id = p_id;
  if p_notify and (old.starts_at <> p_starts_at or old.venue <> btrim(coalesce(p_venue, ''))) then
    perform private.mo_push(
      array(select x from unnest(private.mo_programme_audience(p_unit)) x
             where not exists (select 1 from public.mass_org_programme_responses r
                                where r.programme_id = p_id and r.person_id = x and r.answer = 'no')),
      'Changed: ' || btrim(p_title), private.mo_when(p_starts_at, p_venue), p_id);
  end if;
  return p_id;
end;
$function$;

revoke all on function private.mo_can_see_campaign_unit(text) from public, anon;
revoke all on function private.mo_can_start_campaign(text) from public, anon;
revoke all on function public.mo_start_campaign(text, text, text, text, date, date, uuid) from public, anon;
revoke all on function public.mo_end_campaign(uuid) from public, anon;
revoke all on function public.mo_campaign_results(uuid) from public, anon;
revoke all on function public.mo_plan_programme(text, text, text, timestamptz, text, text, text, boolean, uuid, uuid) from public, anon;
grant execute on function private.mo_can_see_campaign_unit(text) to authenticated;
grant execute on function public.mo_start_campaign(text, text, text, text, date, date, uuid) to authenticated;
grant execute on function public.mo_end_campaign(uuid) to authenticated;
grant execute on function public.mo_campaign_results(uuid) to authenticated;
grant execute on function public.mo_plan_programme(text, text, text, timestamptz, text, text, text, boolean, uuid, uuid) to authenticated;

-- ------------------------------------------------------------ sample data
-- Office-bearers for the State and Malappuram district committees, so the
-- view from above can be tried, and two State campaigns.

insert into public.mass_org_people (full_name, phone, adult_confirmed, is_demo) values
  ('R. Sreejith',       '919000000151', true, true),
  ('T. Fasil', '919000000152', true, true),
  ('N. Athira',     '919000000153', true, true),
  ('K. Nihal',     '919000000154', true, true);

insert into public.mass_org_roles (person_id, unit_id, role, started_on, is_demo)
select p.id, x.unit_id, x.role::public.mass_org_role, date '2025-11-01', true
  from (values ('919000000151', 'dyfi-kerala', 'secretary'),
               ('919000000152', 'dyfi-mlp', 'secretary'),
               ('919000000153', 'sfi-kerala', 'secretary'),
               ('919000000154', 'sfi-mlp', 'secretary')) as x (phone, unit_id, role)
  join public.mass_org_people p on p.phone = x.phone;

insert into public.mass_org_campaigns (org_id, unit_id, title, description, kind, starts_on, ends_on, created_by, is_demo)
select 'dyfi', 'dyfi-kerala', 'Drop of life',
       'Blood donation camps in every unit before the end of January. Note how many gave blood.',
       'blood_donation', date '2026-12-01', date '2027-01-31', p.id, true
  from public.mass_org_people p where p.phone = '919000000151';

insert into public.mass_org_campaigns (org_id, unit_id, title, description, kind, starts_on, ends_on, created_by, is_demo)
select 'sfi', 'sfi-kerala', 'Fair fees for all',
       'Campus campaigns against the fee hike in self-financing colleges: meetings, signatures, memoranda.',
       'campus_campaign', date '2026-12-01', date '2027-01-15', p.id, true
  from public.mass_org_people p where p.phone = '919000000153';

update public.mass_org_programmes p
   set campaign_id = c.id, campaign = c.title
  from public.mass_org_campaigns c
 where c.title = 'Drop of life' and p.campaign = 'Drop of life';

update public.mass_org_programmes p
   set campaign_id = c.id, campaign = c.title
  from public.mass_org_campaigns c
 where c.title = 'Fair fees for all' and p.title = 'Fee hike: campus campaign';
