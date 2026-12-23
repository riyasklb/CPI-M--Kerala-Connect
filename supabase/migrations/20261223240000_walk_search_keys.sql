-- Search inside a group of voters: the walk also carries the serial number and
-- the English spelling of each name and house, so the app can search as one types.
do $do$
declare
  d text := pg_get_functiondef('public.voter_walk'::regproc);
  a text := $a$v.name_ml, v.house_raw, f.voter_id as noted$a$;
  b text := $a$'name', vv.name_ml, 'side', vv.side$a$;
  c text := $a$'part_id', h.ac_part_id, 'part_number', p.part_number, 'branch_id', h.branch_id,$a$;
begin
  if position(a in d) = 0 or position(b in d) = 0 or position(c in d) = 0 then raise exception 'voter_walk has changed'; end if;
  d := replace(d, a, $a$v.name_ml, v.name_key, v.house_raw, f.voter_id as noted$a$);
  d := replace(d, b, $a$'name', vv.name_ml, 'key', vv.name_key, 'sn', vv.serial_no, 'side', vv.side$a$);
  d := replace(d, c, c || $a$ 'key', o.label_key,$a$);
  execute d;
end $do$;
notify pgrst, 'reload schema';
