-- Applied to Supabase as migration mass_org_state_secretary_and_member_privacy.
-- Members' names and phones are seen only by the office-bearers of their own
-- unit and of the committee just above it (mekhala / local). District and
-- State office-bearers see office-bearers and counts. Also adds P. S. Sanjeev
-- (918888888888) as Secretary of the SFI Kerala State Committee.

create function private.mo_member_unit_ids()
returns text[] language sql stable security definer set search_path = ''
as $$
  with mine as (select private.mo_my_office_unit_ids() as ids)
  select coalesce(array_agg(u.id), '{}')
    from public.mass_org_units u, mine
   where u.id = any (mine.ids) or u.parent_id = any (mine.ids)
$$;
revoke all on function private.mo_member_unit_ids() from public, anon;
grant execute on function private.mo_member_unit_ids() to authenticated;

drop policy "Roles by tree" on public.mass_org_roles;
create policy "Roles by tree" on public.mass_org_roles
  for select to authenticated
  using (
    person_id = (select private.mo_my_person_id())
    or (role = 'member' and unit_id = any ((select private.mo_member_unit_ids())::text[]))
    or (role <> 'member' and (
          unit_id = any ((select private.mo_visible_unit_ids())::text[])
       or unit_id = any ((select private.mo_my_upward_unit_ids())::text[])
       or unit_id = any ((select private.mo_party_unit_ids())::text[])))
  );

drop policy "People by tree" on public.mass_org_people;
create policy "People by tree" on public.mass_org_people
  for select to authenticated
  using (
    user_id = (select auth.uid())
    or exists (
      select 1 from public.mass_org_roles r
       where r.person_id = mass_org_people.id and r.ended_on is null
         and ((r.role = 'member' and r.unit_id = any ((select private.mo_member_unit_ids())::text[]))
           or (r.role <> 'member' and (
                 r.unit_id = any ((select private.mo_visible_unit_ids())::text[])
              or r.unit_id = any ((select private.mo_my_upward_unit_ids())::text[])
              or r.unit_id = any ((select private.mo_party_unit_ids())::text[])))))
  );

update public.mass_org_roles set ended_on = current_date
 where unit_id = 'sfi-kerala' and role = 'secretary' and ended_on is null;

with p as (
  insert into public.mass_org_people (full_name, phone, adult_confirmed)
  values ('P. S. Sanjeev', '918888888888', true)
  on conflict (phone) do update set full_name = excluded.full_name
  returning id
)
insert into public.mass_org_roles (person_id, unit_id, role, started_on)
select id, 'sfi-kerala', 'secretary', current_date from p;
