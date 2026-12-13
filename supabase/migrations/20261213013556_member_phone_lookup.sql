-- Before adding a member, a secretary checks whether the mobile number is
-- already in the app, so nobody is entered twice. Secretaries only; the
-- answer is the one match (name, home branch, status) and whether it is
-- inside the caller's own area (so the app can offer "add to committee" or
-- "transfer here" instead of a second record).

create or replace function public.lookup_member_by_phone(p_phone text)
returns table (
  id uuid,
  full_name text,
  home_branch_id text,
  status public.member_status,
  in_my_area boolean
)
language plpgsql stable security definer set search_path = '' as $$
declare
  v_phone text := private.normalize_phone(p_phone);
begin
  if coalesce(array_length((select private.managed_unit_ids()), 1), 0) = 0 then
    raise exception 'Only secretaries can look up members.' using errcode = 'P0001';
  end if;
  if v_phone is null then
    return;
  end if;
  return query
    select m.id, m.full_name, m.home_branch_id, m.status, private.can_manage_member(m.id)
    from public.members m
    where m.phone = v_phone
    limit 1;
end $$;

revoke all on function public.lookup_member_by_phone(text) from public, anon;
grant execute on function public.lookup_member_by_phone(text) to authenticated;
