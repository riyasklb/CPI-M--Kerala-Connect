-- Family events (birthdays, weddings, turning 18, deaths) are for the people
-- close to the families: branch secretary, voter admins, local secretary, and
-- an electoral admin of a single panchayat. Not for anyone above the local
-- committee: area, district, State, or an electoral admin of a constituency.

-- Booths of the panchayats I look after by a panchayat role.
create function private.event_part_ids()
returns uuid[]
language sql stable security definer set search_path to ''
as $$
  select coalesce(array_agg(p.id), '{}')
  from public.ac_polling_parts p
  where p.id = any (array(select unnest(private.voter_full_part_ids())))
    and p.local_body_id in (select r.local_body_id from public.geo_roles r
                            where r.member_id = (select private.my_member_id()) and r.active and r.scope = 'local_body')
$$;
revoke all on function private.event_part_ids() from public;

do $$
declare
  d text;
begin
  -- The Family events page.
  d := pg_get_functiondef('public.voter_life_events()'::regprocedure);
  if strpos(d, 'private.voter_full_part_ids()') = 0 or strpos(d, 'private.voter_branch_ids()') = 0
     or strpos(d, '(e.branch_id is null and e.ac_part_id = any (array(select unnest(private.voter_open_part_ids()))))') = 0 then
    raise exception 'voter_life_events is not as expected.';
  end if;
  d := replace(d, 'private.voter_full_part_ids()', 'private.event_part_ids()');
  d := replace(d, 'private.voter_branch_ids()', 'private.voter_branch_ids(''{branch,local}'')');
  d := replace(d, '(e.branch_id is null and e.ac_part_id = any (array(select unnest(private.voter_open_part_ids()))))',
    '(e.branch_id is null and e.ac_part_id = any (array(select unnest(private.voter_open_part_ids())))
          and exists (select 1 from public.units s where s.level = ''local''
                      and s.id = any (array(select unnest(private.my_secretary_unit_ids())))))');
  execute d;

  -- The counts in Today's work; sees_events tells the app to show the line.
  d := pg_get_functiondef('public.voter_today()'::regprocedure);
  if (length(d) - length(replace(d, '(e.ac_part_id = any (full_parts)', ''))) / length('(e.ac_part_id = any (full_parts)') <> 2
     or strpos(d, '''events'', (select') = 0 or strpos(d, '  out jsonb;') = 0 then
    raise exception 'voter_today is not as expected.';
  end if;
  d := replace(d, '(e.ac_part_id = any (full_parts)', '(e.ac_part_id = any (event_parts)');
  d := replace(d, '  out jsonb;', '  event_parts uuid[] := private.event_part_ids();
  out jsonb;');
  d := replace(d, '''events'', (select', '''sees_events'', event_parts <> ''{}'' or mine <> ''{}'',
    ''events'', (select');
  execute d;
end $$;
