-- The map shows each front in its own colour, so it needs UDF and BJP apart.
-- voter_overview() gives them together ("opposed"). A small count beside it,
-- so that function and the apps that use it stay as they are. Numbers only,
-- for the same booths the person may already count.

create or replace function public.voter_side_counts()
 returns table(part_id uuid, udf bigint, bjp bigint)
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  full_parts uuid[] := private.voter_full_part_ids();
  my_branches text[] := private.voter_branch_ids();
  open_parts uuid[] := private.voter_open_part_ids();
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  select v.ac_part_id,
         count(*) filter (where f.side = 'udf'),
         count(*) filter (where f.side = 'bjp')
  from public.voter_field_notes f join public.voters v on v.id = f.voter_id
  where f.side in ('udf', 'bjp')
    and (v.ac_part_id = any (full_parts) or v.branch_id = any (my_branches)
         or (v.branch_id is null and v.ac_part_id = any (open_parts)))
  group by v.ac_part_id;
end $function$;

revoke execute on function public.voter_side_counts() from public, anon;
grant execute on function public.voter_side_counts() to authenticated;
