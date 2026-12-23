-- The same rule for the last three ways in: ticking "voted", and renaming a
-- tharavad. The State office and the local secretary could still do them.
do $do$
declare x record; d text;
begin
  for x in select * from (values
    ('public.voter_mark_voted', 'private.require_voter_change(', 'private.require_visit_change('),
    ('public.booth_poll', 'p_part = any (private.voter_full_part_ids())', 'p_part = any (private.visit_part_ids())'),
    ('public.voter_tharavad_rename', 'and private.family_visible(h.id)', $a$and (h.ac_part_id = any (private.visit_part_ids())
                   or exists (select 1 from public.voters v where v.household_id = h.id
                              and v.branch_id = any (array(select unnest(private.voter_branch_ids('{branch}'))))))$a$)
  ) v(fn, was, now) loop
    d := pg_get_functiondef(x.fn::regproc);
    if strpos(d, x.was) = 0 then raise exception '% has changed', x.fn; end if;
    execute replace(d, x.was, x.now);
  end loop;
end $do$;
