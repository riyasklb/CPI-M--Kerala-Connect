-- A booth belongs to one branch, with everyone in it: no streets to pick and
-- no shared booths. For the few people who belong to another branch, the
-- branch secretary (or the booth secretary) gives their houses to it by hand.

create unique index if not exists branch_booths_one_branch on public.branch_booths (ac_part_id) where ended_at is null;

-- Booths of the branches this person picks for.
create or replace function private.my_held_part_ids()
returns uuid[] language sql stable security definer set search_path to '' as $$
  select coalesce(array_agg(c.ac_part_id), '{}')
  from public.branch_booths c
  where c.ended_at is null and c.branch_id = any (private.my_pick_branch_ids())
$$;
revoke all on function private.my_held_part_ids() from public, anon, authenticated;

create or replace function private.require_booth_free(p_branch text, p_part uuid)
returns void language plpgsql stable security definer set search_path to '' as $$
declare v_name text;
begin
  select u.name into v_name from public.branch_booths c join public.units u on u.id = c.branch_id
  where c.ac_part_id = p_part and c.ended_at is null and c.branch_id <> p_branch limit 1;
  if v_name is not null then
    raise exception 'This booth is already with %. Its secretary can give you the houses that are yours.', v_name using errcode = '22023';
  end if;
end $$;
revoke all on function private.require_booth_free(text, uuid) from public, anon, authenticated;

create or replace function public.branch_booth_pick(p_branch text, p_part uuid, p_sections integer[] default null)
returns jsonb language plpgsql security definer set search_path to '' as $$
begin
  perform private.require_pick_branch(p_branch);
  if not private.branch_fits_part(p_branch, p_part) then
    raise exception 'Choose a booth in your district.' using errcode = '22023';
  end if;
  if not exists (select 1 from public.voters v where v.ac_part_id = p_part) then
    raise exception 'This booth has no voters loaded yet.' using errcode = '22023';
  end if;
  perform private.require_booth_free(p_branch, p_part);
  begin
    -- p_sections is what older apps send; the whole booth comes.
    insert into public.branch_booths (branch_id, ac_part_id, sections, picked_by)
    values (p_branch, p_part, null, private.my_member_id())
    on conflict (branch_id, ac_part_id) where ended_at is null do update set sections = null;
  exception when unique_violation then
    raise exception 'Another branch picked this booth just now.' using errcode = '22023';
  end;
  perform private.sync_booth_main(p_part);
  perform private.assign_branches(array[p_part]);
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values ('booth_pick', p_part, jsonb_build_object('branch', p_branch), 1);
  return jsonb_build_object('to_settle', 0, 'shared', false,
    'voters', (select count(*) from public.voters v where v.ac_part_id = p_part and v.branch_id = p_branch));
end $$;

-- Giving houses: the booth secretary as before, and now the secretary of the
-- branch that has the booth.
create or replace function private.require_house_pick(p_part uuid, p_families uuid[])
returns void language plpgsql stable security definer set search_path to '' as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if p_part = any (private.my_held_part_ids()) then return; end if;
  perform private.require_house_link(p_part);
end $$;

do $do$
declare
  d text;
begin
  -- voter_branch_rule_set: the main branch only of a booth nobody has.
  d := pg_get_functiondef('public.voter_branch_rule_set'::regproc);
  if position('insert into public.branch_booths' in d) = 0 then raise exception 'voter_branch_rule_set has changed'; end if;
  execute replace(d, '    insert into public.branch_booths', E'    perform private.require_booth_free(p_branch_id, p_part_id);\n    insert into public.branch_booths');

  -- voter_branch_houses: the branch that has the booth still sees the houses it gave away.
  d := pg_get_functiondef('public.voter_branch_houses'::regproc);
  if position($a$(v.ac_part_id = any (array(select unnest(private.voter_full_part_ids())))$a$ in d) = 0
     or position($a$(p_show = 'none' and fam.unlinked)$a$ in d) = 0 then raise exception 'voter_branch_houses has changed'; end if;
  d := replace(d, $a$(v.ac_part_id = any (array(select unnest(private.voter_full_part_ids())))$a$,
    $a$((v.branch_source = 'hand' and v.ac_part_id = any (array(select unnest(private.my_held_part_ids()))))
      or v.ac_part_id = any (array(select unnest(private.voter_full_part_ids())))$a$);
  d := replace(d, $a$(p_show = 'none' and fam.unlinked)$a$,
    $a$(p_show = 'none' and fam.unlinked)
         or (p_show = 'given' and fam.bid <> coalesce((select c.branch_id from public.branch_booths c
               where c.ac_part_id = p_part_id and c.ended_at is null), ''))$a$);
  execute d;

  -- booth_split: who else has people here, and who may give houses.
  d := pg_get_functiondef('public.booth_split'::regproc);
  if position($a$    'secretary', (select m.full_name$a$ in d) = 0 then raise exception 'booth_split has changed'; end if;
  execute replace(d, $a$    'secretary', (select m.full_name$a$,
    $a$    'can_give', p.id = any (private.house_link_part_ids()) or p.id = any (private.my_held_part_ids()),
    'given', (select coalesce(jsonb_agg(jsonb_build_object('id', g.branch_id, 'name', u.name, 'voters', g.n, 'houses', g.h) order by g.n desc), '[]')
              from (select v.branch_id, count(*) as n, count(distinct v.household_id) as h
                    from public.voters v where v.ac_part_id = p.id and v.branch_id is not null
                      and v.branch_id not in (select c.branch_id from public.branch_booths c where c.ac_part_id = p.id and c.ended_at is null)
                    group by v.branch_id) g join public.units u on u.id = g.branch_id),
    'secretary', (select m.full_name$a$);

  -- branch_booth_choices: also the booths where another branch gave us houses.
  d := pg_get_functiondef('public.branch_booth_choices'::regproc);
  if position($a$        or (q is null and p.local_body_id in (select local_body_id from near_bodies))$a$ in d) = 0 then
    raise exception 'branch_booth_choices has changed'; end if;
  execute replace(d, $a$        or (q is null and p.local_body_id in (select local_body_id from near_bodies))$a$,
    $a$        or (q is null and p.local_body_id in (select local_body_id from near_bodies))
        or (q is null and p.id in (select v.ac_part_id from public.voters v where v.branch_id = p_branch))$a$);

  -- voter_my_access: "shared" now means some people there are with another branch.
  d := pg_get_functiondef('public.voter_my_access'::regproc);
  if position($a$'shared', (select count(*) from public.branch_booths x where x.ac_part_id = p.id and x.ended_at is null) > 1$a$ in d) = 0 then
    raise exception 'voter_my_access has changed'; end if;
  execute replace(d, $a$'shared', (select count(*) from public.branch_booths x where x.ac_part_id = p.id and x.ended_at is null) > 1$a$,
    $a$'shared', exists (select 1 from public.voters x where x.ac_part_id = p.id and x.branch_id is not null
                         and x.branch_id not in (select c2.branch_id from public.branch_booths c2 where c2.ac_part_id = p.id and c2.ended_at is null))$a$);

  -- voter_branch_set_houses: tell the branch that gets them.
  d := pg_get_functiondef('public.voter_branch_set_houses'::regproc);
  if position($a$  perform private.assign_branches(v_parts);$a$ in d) = 0 then raise exception 'voter_branch_set_houses has changed'; end if;
  execute replace(d, $a$  perform private.assign_branches(v_parts);$a$, $a$  perform private.assign_branches(v_parts);
  if p_branch_id is not null then
    perform private.notify_push(jsonb_build_object(
      'type', 'direct',
      'member_ids', (select coalesce(jsonb_agg(distinct s.member_id), '[]') from public.seats s
                     where s.unit_id = p_branch_id and s.role = 'secretary' and s.member_id is distinct from private.my_member_id()),
      'title', cardinality(p_family_ids) || case when cardinality(p_family_ids) = 1 then ' house' else ' houses' end || ' given to your branch',
      'body', (select 'Booth ' || min(p.part_number) from public.ac_polling_parts p where p.id = any (v_parts)) || ' · open the Voters tab',
      'data', jsonb_build_object('type', 'voter_admin')));
  end if;$a$);
end $do$;
notify pgrst, 'reload schema';
