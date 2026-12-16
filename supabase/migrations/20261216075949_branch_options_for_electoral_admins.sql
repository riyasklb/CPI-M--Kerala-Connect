-- "Link houses" over everything I look after: an electoral admin had no
-- branches to choose from, because only a secretary's own district was looked
-- up. Now also the districts of the booths they look after.
do $$
declare
  d text;
  a text := '    where p_local_body_id is null and s.id = any (array(select unnest(private.my_secretary_unit_ids())))
';
begin
  d := pg_get_functiondef('public.voter_branch_options(uuid)'::regprocedure);
  if strpos(d, a) = 0 then raise exception 'voter_branch_options is not as expected.'; end if;
  execute replace(d, a, a || '    union
    select du.id from public.ac_polling_parts p
    join public.assembly_constituencies c on c.id = p.ac_id
    join public.districts d on d.id = c.district_id
    join public.units du on du.level = ''district'' and lower(coalesce(du.place, du.name)) = lower(d.name)
    where p_local_body_id is null and p.id = any (array(select unnest(private.voter_full_part_ids())))
');
end $$;
