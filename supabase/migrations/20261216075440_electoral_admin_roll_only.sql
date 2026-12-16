-- An electoral admin looks after the roll, not the visits: uploads rolls,
-- links houses to branches, checks duplicates and suspicious votes, and sees
-- the voters. House visits and families are noted by those who know them: the
-- branch secretary, the local secretary and the voter admins (and the State
-- office). Someone who is both keeps what their own branches give them.

-- Whole booths where I may note visits without a branch: the State office only.
create function private.visit_part_ids()
returns uuid[]
language sql stable security definer set search_path to ''
as $$
  select case when private.is_state_office() then private.voter_full_part_ids() else '{}'::uuid[] end
$$;
revoke all on function private.visit_part_ids() from public;

do $$
declare
  d text;
  f text;
begin
  -- The same rule as for checking the roll, without the electoral admin.
  d := pg_get_functiondef('private.require_voter_change(uuid[])'::regprocedure);
  if strpos(d, 'private.voter_full_part_ids()') = 0 then raise exception 'require_voter_change is not as expected.'; end if;
  execute replace(replace(d, 'private.require_voter_change(', 'private.require_visit_change('),
                  'private.voter_full_part_ids()', 'private.visit_part_ids()');
  execute 'revoke all on function private.require_visit_change(uuid[]) from public';

  -- Visits, and everything about families.
  foreach f in array array['public.voter_set_note(uuid,text,text,text[],text,text,text,jsonb)', 'public.voter_person_match(uuid,boolean)',
                           'private.family_part(uuid[])', 'private.family_change(uuid)'] loop
    d := pg_get_functiondef(f::regprocedure);
    if strpos(d, 'private.require_voter_change(') = 0 then raise exception '% is not as expected.', f; end if;
    d := replace(d, 'private.require_voter_change(', 'private.require_visit_change(');
    if f like 'private.family_change%' then
      if strpos(d, 'private.voter_full_part_ids()') = 0 then raise exception '% is not as expected.', f; end if;
      d := replace(d, 'private.voter_full_part_ids()', 'private.visit_part_ids()');
    end if;
    execute d;
  end loop;

  -- Today's work is for those who visit. Houses come from their own branches.
  d := pg_get_functiondef('public.voter_today()'::regprocedure);
  if strpos(d, '(full_parts = ''{}'' and mine = ''{}'')') = 0
     or strpos(d, 'where x.ac_part_id = any (full_parts) or x.branch_id = any (mine)') = 0
     or strpos(d, '(hh.ac_part_id = any (full_parts) or mv.branch_id = any (mine))') = 0 then
    raise exception 'voter_today is not as expected.';
  end if;
  d := replace(d, '(full_parts = ''{}'' and mine = ''{}'')', 'mine = ''{}''');
  d := replace(d, 'where x.ac_part_id = any (full_parts) or x.branch_id = any (mine)', 'where x.branch_id = any (mine)');
  d := replace(d, '(hh.ac_part_id = any (full_parts) or mv.branch_id = any (mine))', 'mv.branch_id = any (mine)');
  execute d;
end $$;

delete from public.access_role_permissions where role_code = 'electoral_admin' and permission_code in ('voters.update', 'families.add');
update public.access_roles
set description = 'Uploads rolls, links houses to branches and checks the roll of a constituency or panchayat',
    responsibilities = array_remove(responsibilities, 'Mark a voter''s stand only from what you saw or heard yourself')
where code = 'electoral_admin';
