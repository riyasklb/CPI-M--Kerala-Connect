-- "Our booths" counted every voter of a shared booth as the branch's. The voters
-- the branch has now come with each booth.
do $do$
declare
  d text := pg_get_functiondef('public.branch_booth_choices'::regproc);
  was text := $a$    'houses', (select count(distinct v.household_id) from public.voters v where v.ac_part_id = c.id),$a$;
begin
  if (length(d) - length(replace(d, was, ''))) / length(was) <> 1 then raise exception 'branch_booth_choices has changed'; end if;
  execute replace(d, was, was || $a$
    'my_voters', (select count(*) from public.voters v where v.ac_part_id = c.id and v.branch_id = p_branch),$a$);
end $do$;
notify pgrst, 'reload schema';
