-- Owner, 23 December 2026: the branch secretary chooses the booth secretary,
-- not the local secretary. A booth has one booth secretary, so for a booth
-- several branches picked, it is the branch that picked it first.
create or replace function private.my_lead_booths()
 returns table(part_id uuid, branch_id text) language sql stable security definer set search_path to ''
as $function$
  select f.ac_part_id, f.branch_id
  from (select distinct on (c.ac_part_id) c.ac_part_id, c.branch_id
        from public.branch_booths c where c.ended_at is null
        order by c.ac_part_id, c.picked_at, c.branch_id) f
  where f.branch_id = any (private.my_own_branch_ids())
$function$;
revoke all on function private.my_lead_booths() from public;

create or replace function private.require_booth_lead(p_part uuid)
 returns text language plpgsql stable security definer set search_path to ''
as $function$
declare v_branch text;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  select l.branch_id into v_branch from private.my_lead_booths() l where l.part_id = p_part;
  if v_branch is null then
    raise exception 'Only the secretary of the branch that picked this booth first can choose its booth secretary.' using errcode = '42501';
  end if;
  return v_branch;
end $function$;

do $do$
declare x record; d text;
begin
  for x in select * from (values
    ('public.booth_secretary_set', 'Choose an active member of your local committee.', 'Choose an active member of your branch.'),
    ('public.booth_secretary_list', 'select l.id as local_id, unnest(private.local_booth_part_ids(l.id)) as part_id
    from unnest(private.my_local_secretary_ids()) l(id)', 'select l.branch_id as local_id, l.part_id from private.my_lead_booths() l'),
    ('public.voter_my_access', $a$'booth_lead', private.my_local_secretary_ids() <> '{}'$a$, $a$'booth_lead', private.my_own_branch_ids() <> '{}'$a$)
  ) v(fn, was, now) loop
    d := pg_get_functiondef(x.fn::regproc);
    if strpos(d, x.was) = 0 then raise exception '% has changed', x.fn; end if;
    execute replace(d, x.was, x.now);
  end loop;
end $do$;
notify pgrst, 'reload schema';
