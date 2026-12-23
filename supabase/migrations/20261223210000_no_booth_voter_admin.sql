-- Owner, 23 December 2026: a booth secretary chooses no voter admin. Voters are
-- updated by the branch secretary, the branch's one voter admin and the booth
-- secretary. The table stays for the history.
update public.booth_voter_admins set revoked_at = now(), end_reason = 'no longer used' where revoked_at is null;

create or replace function private.my_booth_admin_part_ids()
 returns uuid[] language sql stable security definer set search_path to ''
as $function$ select '{}'::uuid[] $function$;

create or replace function public.booth_voter_admin_set(p_part uuid, p_member uuid)
 returns void language plpgsql security definer set search_path to ''
as $function$
begin
  raise exception 'A booth has no voter admin. The branch secretary chooses the voter admin of the branch.' using errcode = 'P0001';
end $function$;

create or replace function private.walk_team(p_branch text, p_part uuid)
 returns table (member_id uuid, member_name text, role text, ord int)
 language sql stable security definer set search_path to ''
as $function$
  select distinct on (x.id) x.id, m.full_name, x.role, x.ord
  from (
    select s.member_id as id, 'Branch secretary' as role, 1 as ord from public.seats s
      where s.unit_id = p_branch and s.role = 'secretary'
    union all
    select a.member_id, 'Branch voter admin', 2 from public.branch_voter_admins a
      where a.branch_id = p_branch and a.revoked_at is null and (a.ends_at is null or a.ends_at > now())
    union all
    select b.member_id, 'Booth secretary', 3 from public.booth_secretaries b
      where b.ac_part_id = p_part and b.revoked_at is null
  ) x join public.members m on m.id = x.id and m.status = 'active'
  order by x.id, x.ord
$function$;
notify pgrst, 'reload schema';
