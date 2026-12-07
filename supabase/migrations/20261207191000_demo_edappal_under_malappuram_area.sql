-- Edappal, Vattamkulam and Thavanur local committees sit under Malappuram Area Committee.
update public.units set parent_id = 'd-malappuram-malappuram'
 where id in ('d-malappuram-edappal-edappal', 'd-malappuram-edappal-vattamkulam', 'd-malappuram-edappal-thavanur');
-- Refresh the branches' ancestor paths.
update public.units set parent_id = parent_id where parent_id = 'd-malappuram-edappal-edappal';

-- The separate demo Edappal Area Committee is no longer needed: remove it
-- and the demo people who sat only on it.
do $$
declare ids uuid[];
begin
  select array_agg(s.member_id) into ids
    from public.seats s join public.members m on m.id = s.member_id
   where s.unit_id = 'd-malappuram-edappal' and m.is_demo and m.home_branch_id is null
     and not exists (select 1 from public.seats o where o.member_id = s.member_id and o.unit_id <> 'd-malappuram-edappal');
  delete from public.units where id = 'd-malappuram-edappal' and is_demo;
  if ids is not null then delete from public.members where id = any (ids) and is_demo; end if;
end $$;
