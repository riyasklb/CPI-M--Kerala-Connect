-- Thavanur and Vattamkulam local committees come under Malappuram Area
-- Committee; the demo Thavanur Area Committee and the demo people who sat
-- only on it go.
update public.units set parent_id = 'd-malappuram-malappuram'
 where id in ('d-malappuram-edappal-thavanur', 'd-malappuram-edappal-vattamkulam');
update public.units set parent_id = parent_id
 where parent_id in ('d-malappuram-edappal-thavanur', 'd-malappuram-edappal-vattamkulam');

do $$
declare ids uuid[];
begin
  select array_agg(s.member_id) into ids
    from public.seats s join public.members m on m.id = s.member_id
   where s.unit_id = 'd-malappuram-thavanur' and m.is_demo and m.home_branch_id is null
     and not exists (select 1 from public.seats o where o.member_id = s.member_id and o.unit_id <> 'd-malappuram-thavanur');
  delete from public.units where id = 'd-malappuram-thavanur' and is_demo
    and not exists (select 1 from public.units c where c.parent_id = 'd-malappuram-thavanur');
  if ids is not null then delete from public.members where id = any (ids) and is_demo; end if;
end $$;
