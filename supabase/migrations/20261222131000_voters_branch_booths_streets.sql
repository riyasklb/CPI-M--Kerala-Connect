-- Voters step 4, fix: only printed streets count as streets.
-- Roll "sections" with no printed name (supplementary additions) and the
-- overseas list (numbered 900 and above) are not streets: their voters follow
-- the booth's first branch, are never "to settle", and the booth secretary can
-- move them by house number or one by one.

create or replace function private.booth_section_list(p_part uuid)
returns table (section_number integer, name text, voters bigint, houses bigint)
language sql stable security definer set search_path = ''
as $$
  select v.section_number, coalesce(nullif(s.section_name_en, ''), s.section_name_ml),
         count(*), count(distinct v.household_id)
  from public.voters v
  join public.ac_part_sections s on s.part_id = v.ac_part_id and s.section_number = v.section_number
  where v.ac_part_id = p_part and s.section_number < 900
    and coalesce(nullif(s.section_name_en, ''), nullif(s.section_name_ml, '')) is not null
  group by v.section_number, s.section_name_en, s.section_name_ml
$$;

create or replace function private.booth_section_map(p_parts uuid[])
returns table (part_id uuid, section_number integer, claims text[], owner text, decided boolean, settle boolean)
language sql stable security definer set search_path = ''
as $$
  with secs as (
    select distinct v.ac_part_id, v.section_number,
           exists (select 1 from public.ac_part_sections s
                   where s.part_id = v.ac_part_id and s.section_number = v.section_number and s.section_number < 900
                     and coalesce(nullif(s.section_name_en, ''), nullif(s.section_name_ml, '')) is not null) as street
    from public.voters v
    where v.ac_part_id = any (p_parts)
      and exists (select 1 from public.branch_booths c where c.ac_part_id = v.ac_part_id and c.ended_at is null)
  ), cl as (
    select s.ac_part_id, s.section_number, s.street,
           array_agg(c.branch_id order by c.picked_at, c.branch_id) filter (where c.id is not null) as claims
    from secs s
    left join public.branch_booths c on c.ac_part_id = s.ac_part_id and c.ended_at is null
      and (c.sections is null or not s.street or s.section_number = any (c.sections))
    group by s.ac_part_id, s.section_number, s.street
  )
  select cl.ac_part_id, cl.section_number, coalesce(cl.claims, '{}'),
         coalesce(case when cl.street then o.branch_id end, cl.claims[1]),
         cl.street and o.branch_id is not null,
         cl.street and o.branch_id is null and cardinality(coalesce(cl.claims, '{}')) > 1
  from cl
  left join public.booth_section_owners o on o.ac_part_id = cl.ac_part_id and o.section_number = cl.section_number
    and o.branch_id = any (coalesce(cl.claims, '{}'))
$$;

create or replace function public.branch_booth_pick(p_branch text, p_part uuid, p_sections integer[] default null)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.my_member_id();
  v_all integer[];
  v_secs integer[];
  v_before int;
  v_after int;
  v_label text;
  v_branch text;
begin
  perform private.require_pick_branch(p_branch);
  if not private.branch_fits_part(p_branch, p_part) then
    raise exception 'Choose a booth in your district.' using errcode = '22023';
  end if;
  if not exists (select 1 from public.voters v where v.ac_part_id = p_part) then
    raise exception 'This booth has no voters loaded yet.' using errcode = '22023';
  end if;
  select array_agg(s.section_number order by s.section_number) into v_all from private.booth_section_list(p_part) s;
  if p_sections is not null and v_all is not null then
    select array_agg(distinct x order by x) into v_secs from unnest(p_sections) x where x = any (v_all);
    if v_secs is null then raise exception 'Choose at least one street.' using errcode = '22023'; end if;
    if v_secs = v_all then v_secs := null; end if;
  end if;
  select count(*) into v_before from private.booth_section_map(array[p_part]) m where m.settle;

  insert into public.branch_booths (branch_id, ac_part_id, sections, picked_by)
  values (p_branch, p_part, v_secs, me)
  on conflict (branch_id, ac_part_id) where ended_at is null do update set sections = excluded.sections;

  perform private.sync_booth_main(p_part);
  perform private.assign_branches(array[p_part]);
  select count(*) into v_after from private.booth_section_map(array[p_part]) m where m.settle;

  if v_after > v_before then
    select 'Booth ' || p.part_number into v_label from public.ac_polling_parts p where p.id = p_part;
    select u.name into v_branch from public.units u where u.id = p_branch;
    perform private.notify_push(jsonb_build_object(
      'type', 'direct',
      'member_ids', (select coalesce(jsonb_agg(s.member_id), '[]') from public.booth_secretaries s
                     where s.ac_part_id = p_part and s.revoked_at is null),
      'title', coalesce(v_label, 'A booth') || ' is shared',
      'body', coalesce(v_branch, 'Another branch') || ' also picked it. Give each street to one branch.',
      'data', jsonb_build_object('type', 'voter_admin')));
  end if;
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values ('booth_pick', p_part, jsonb_build_object('branch', p_branch, 'sections', to_jsonb(v_secs)), 1);
  return jsonb_build_object('to_settle', v_after, 'shared',
    (select count(*) from public.branch_booths c where c.ac_part_id = p_part and c.ended_at is null) > 1);
end $$;

create or replace function public.booth_split(p_part uuid)
returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_settle boolean := private.is_state_office() or p_part = any (private.my_booth_part_ids());
  v_pick text[] := private.my_pick_branch_ids();
  v_out jsonb;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if not (v_settle or p_part = any (private.voter_part_ids())
          or exists (select 1 from public.branch_booths c where c.ac_part_id = p_part and c.ended_at is null
                     and c.branch_id = any (v_pick))) then
    raise exception 'You can only open booths in your own area.' using errcode = '42501';
  end if;
  with streets as (select s.section_number from private.booth_section_list(p_part) s)
  select jsonb_build_object(
    'part_id', p.id, 'part_number', p.part_number, 'ac_number', a.ac_number,
    'station', coalesce(nullif(p.polling_station_name_en, ''), p.polling_station_name_ml, ''),
    'local_body', coalesce(lb.name, lb.name_ml),
    'can_settle', v_settle,
    'can_link', p.id = any (private.house_link_part_ids()),
    'secretary', (select m.full_name from public.booth_secretaries s join public.members m on m.id = s.member_id
                  where s.ac_part_id = p.id and s.revoked_at is null limit 1),
    'voters', (select count(*) from public.voters v where v.ac_part_id = p.id),
    'houses', (select count(distinct v.household_id) from public.voters v where v.ac_part_id = p.id),
    'no_branch', (select count(distinct v.household_id) from public.voters v where v.ac_part_id = p.id and v.branch_id is null),
    'no_branch_voters', (select count(*) from public.voters v where v.ac_part_id = p.id and v.branch_id is null),
    'by_hand', (select count(distinct v.household_id) from public.voters v where v.ac_part_id = p.id and v.branch_source in ('hand', 'numbers', 'prefix')),
    'no_street', (select count(*) from public.voters v where v.ac_part_id = p.id
                  and v.section_number not in (select section_number from streets)),
    'branches', (select coalesce(jsonb_agg(jsonb_build_object(
                    'id', c.branch_id, 'name', u.name, 'sections', to_jsonb(c.sections),
                    'can_pick', c.branch_id = any (v_pick),
                    'voters', (select count(*) from public.voters v where v.ac_part_id = p.id and v.branch_id = c.branch_id),
                    'houses', (select count(distinct v.household_id) from public.voters v where v.ac_part_id = p.id and v.branch_id = c.branch_id))
                  order by c.picked_at), '[]')
                 from public.branch_booths c join public.units u on u.id = c.branch_id
                 where c.ac_part_id = p.id and c.ended_at is null),
    'sections', (select coalesce(jsonb_agg(jsonb_build_object(
                    'number', s.section_number, 'name', s.name, 'voters', s.voters, 'houses', s.houses,
                    'claims', (select coalesce(jsonb_agg(jsonb_build_object('id', t.x, 'name', u.name) order by t.o), '[]')
                               from unnest(m.claims) with ordinality t(x, o) join public.units u on u.id = t.x),
                    'owner_id', m.owner, 'owner_name', (select u.name from public.units u where u.id = m.owner),
                    'decided', coalesce(m.decided, false), 'settle', coalesce(m.settle, false))
                  order by s.section_number), '[]')
                 from private.booth_section_list(p.id) s
                 left join private.booth_section_map(array[p.id]) m on m.section_number = s.section_number))
  into v_out
  from public.ac_polling_parts p
  join public.assembly_constituencies a on a.id = p.ac_id
  left join public.local_bodies lb on lb.id = p.local_body_id
  where p.id = p_part;
  return v_out;
end $$;
