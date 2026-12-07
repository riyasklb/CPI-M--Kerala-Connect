-- People with an app login or a Booths & wards role who are in no branch
-- and on no committee (e.g. a booth data admin) had nobody who could manage
-- them. The State office can: put them in a branch, give them a seat, edit
-- their details.
create or replace function private.can_manage_member(p_member uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.members m
    where m.id = p_member
      and (m.home_branch_id = any ((select private.managed_unit_ids())::text[])
           or exists (select 1 from public.seats s
                      where s.member_id = m.id
                        and s.unit_id = any ((select private.managed_unit_ids())::text[]))
           or (m.home_branch_id is null
               and not exists (select 1 from public.seats s where s.member_id = m.id)
               and (select private.is_state_office())))
  )
$$;

-- ...and can see them, so search and "Add to committee" find them.
create policy "State office sees people in no branch" on public.members for select to authenticated
  using (home_branch_id is null and (select private.is_state_office()));
