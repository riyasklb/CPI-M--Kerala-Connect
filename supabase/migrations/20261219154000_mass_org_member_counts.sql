-- Applied to Supabase as migration mass_org_member_counts.
-- How many members each unit has, for office-bearers of that unit or any
-- committee above it: numbers only, no names or phones.
create function public.mo_member_counts()
returns table (unit_id text, members integer)
language sql stable security definer set search_path = ''
as $$
  select r.unit_id, count(*)::integer
    from public.mass_org_roles r
   where r.role = 'member' and r.ended_on is null
     and r.unit_id = any (private.mo_visible_unit_ids())
   group by r.unit_id
$$;
revoke all on function public.mo_member_counts() from public, anon;
grant execute on function public.mo_member_counts() to authenticated;
