-- Voters step 6: above the local committee, numbers only.
--
-- Voter names (lists, families, houses, roll checks, polling-day lists) are
-- seen by: the branch secretary, the local secretary, the branch's voter
-- admin, the booth secretary, and those with whole booths (electoral admins,
-- the State office: unchanged for now). Area and district secretaries keep
-- every count, chart and the committee tree, but no names.
--
-- Every function that returns names used private.voter_branch_ids() (all
-- committee levels) and private.voter_open_part_ids() (no-branch houses for
-- local, area and district). They now use the two helpers below, limited to
-- branch and local. Functions that return only counts are not changed.

create or replace function private.voter_name_branch_ids()
returns text[]
language sql stable security definer set search_path = ''
as $$ select private.voter_branch_ids('{branch,local}') $$;

create or replace function private.voter_name_open_part_ids()
returns uuid[]
language sql stable security definer set search_path = ''
as $$
  select coalesce(array_agg(distinct x.id), '{}') from (
    select r.ac_part_id as id from public.house_branch_rules r
    where r.branch_id = any (array(select unnest(private.voter_branch_ids('{local}'))))
    union
    select c.ac_part_id from public.branch_booths c
    where c.ended_at is null
      and c.branch_id = any (array(select unnest(private.voter_branch_ids('{local}'))))
    union
    select p.id
    from public.roll_import_jobs j
    join public.assembly_constituencies a on a.ac_number = j.ac_number
    join public.ac_polling_parts p on p.ac_id = a.id and p.part_number = j.part_number
    where j.created_by = (select auth.uid()) and j.status = 'done'
      and not exists (select 1 from public.house_branch_rules r where r.ac_part_id = p.id)
      and exists (select 1 from public.units u where u.id = any (array(select unnest(private.my_secretary_unit_ids())))
                  and u.level = 'local')
  ) x
$$;

revoke all on function private.voter_name_branch_ids(), private.voter_name_open_part_ids() from public, anon, authenticated;

do $$
declare
  f record;
  def text;
  n int := 0;
begin
  for f in
    select p.oid, n.nspname, p.proname
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where (n.nspname, p.proname) in (
      ('private', 'family_part'), ('private', 'family_visible'), ('private', 'flag_visible'),
      ('private', 'related_families'), ('private', 'visible_duplicates'), ('private', 'voter_visible'),
      ('public', 'booth_poll'), ('public', 'voter_branch_houses'), ('public', 'voter_branch_booth'),
      ('public', 'voter_crowded_houses'), ('public', 'voter_family_suggestions'), ('public', 'voter_flag_list'),
      ('public', 'voter_households'), ('public', 'voter_life_events'), ('public', 'voter_list'),
      ('public', 'voter_recent_updates'))
  loop
    def := pg_get_functiondef(f.oid);
    def := replace(def, 'private.voter_branch_ids()', 'private.voter_name_branch_ids()');
    def := replace(def, 'private.voter_open_part_ids()', 'private.voter_name_open_part_ids()');
    execute def;
    n := n + 1;
  end loop;
  if n <> 16 then raise exception 'Expected 16 functions, found %', n; end if;
end $$;

-- Tell the app, so it shows numbers instead of empty lists.
create or replace function private.sees_voter_names()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select private.voter_name_branch_ids() <> '{}'
      or private.voter_full_part_ids() <> '{}'
      or private.voter_name_open_part_ids() <> '{}'
$$;
revoke all on function private.sees_voter_names() from public, anon, authenticated;

do $$
declare def text;
begin
  def := pg_get_functiondef('public.voter_my_access()'::regprocedure);
  if position('''sees_names''' in def) = 0 then
    def := replace(def, '''can_update'',', '''sees_names'', private.sees_voter_names(),' || chr(10) || '    ''can_update'',');
    execute def;
  end if;
end $$;
