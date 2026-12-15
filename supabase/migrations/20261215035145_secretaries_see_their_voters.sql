-- Committee secretaries look after the voters of their own branches
-- (Electoral plan, "who can do what").
--
--   see voters        every secretary: the branches under their committee
--   update, families  branch and local secretaries (and voter admins as before)
--   link houses       local secretaries and above
--   upload ECI rolls  local secretaries and above, in their district
--
-- People with a voter role (admin, team lead, coordinator) keep the whole of
-- their panchayat or constituency, and the State office sees everything.
-- A voter whose house has no branch yet is seen by a secretary only in a booth
-- already shared with their branches, or one whose roll they uploaded and
-- nobody has linked.

-- 1. All districts and assembly constituencies --------------------------------

insert into public.districts (name, name_ml)
select x.name, x.ml from (values
  ('Kasaragod', 'കാസർഗോഡ്'), ('Kannur', 'കണ്ണൂർ'), ('Wayanad', 'വയനാട്'), ('Kozhikode', 'കോഴിക്കോട്'),
  ('Malappuram', 'മലപ്പുറം'), ('Palakkad', 'പാലക്കാട്'), ('Thrissur', 'തൃശ്ശൂർ'), ('Ernakulam', 'എറണാകുളം'),
  ('Idukki', 'ഇടുക്കി'), ('Kottayam', 'കോട്ടയം'), ('Alappuzha', 'ആലപ്പുഴ'), ('Pathanamthitta', 'പത്തനംതിട്ട'),
  ('Kollam', 'കൊല്ലം'), ('Thiruvananthapuram', 'തിരുവനന്തപുരം')) x (name, ml)
where not exists (select 1 from public.districts d where d.name = x.name);

insert into public.assembly_constituencies (district_id, ac_number, name)
select d.id, x.first_no + n.i - 1, n.name
from (values
  ('Kasaragod', 1, array['Manjeshwaram','Kasaragod','Udma','Kanhangad','Thrikaripur']),
  ('Kannur', 6, array['Payyanur','Kalliasseri','Taliparamba','Irikkur','Azhikode','Kannur','Dharmadom','Thalassery','Kuthuparamba','Mattanur','Peravoor']),
  ('Wayanad', 17, array['Mananthavady','Sulthan Bathery','Kalpetta']),
  ('Kozhikode', 20, array['Vatakara','Kuttiady','Nadapuram','Koyilandy','Perambra','Balussery','Elathur','Kozhikode North','Kozhikode South','Beypore','Kunnamangalam','Koduvally','Thiruvambady']),
  ('Malappuram', 33, array['Kondotty','Eranad','Nilambur','Wandoor','Manjeri','Perinthalmanna','Mankada','Malappuram','Vengara','Vallikkunnu','Tirurangadi','Tanur','Tirur','Kottakkal','Thavanur','Ponnani']),
  ('Palakkad', 49, array['Thrithala','Pattambi','Shornur','Ottapalam','Kongad','Mannarkkad','Malampuzha','Palakkad','Tarur','Chittur','Nenmara','Alathur']),
  ('Thrissur', 61, array['Chelakkara','Kunnamkulam','Guruvayur','Manalur','Wadakkanchery','Ollur','Thrissur','Nattika','Kaipamangalam','Irinjalakuda','Puthukkad','Chalakudy','Kodungallur']),
  ('Ernakulam', 74, array['Perumbavoor','Angamaly','Aluva','Kalamassery','Paravur','Vypin','Kochi','Thrippunithura','Ernakulam','Thrikkakara','Kunnathunad','Piravom','Muvattupuzha','Kothamangalam']),
  ('Idukki', 88, array['Devikulam','Udumbanchola','Thodupuzha','Idukki','Peerumade']),
  ('Kottayam', 93, array['Pala','Kaduthuruthy','Vaikom','Ettumanoor','Kottayam','Puthuppally','Changanassery','Kanjirappally','Poonjar']),
  ('Alappuzha', 102, array['Aroor','Cherthala','Alappuzha','Ambalappuzha','Kuttanad','Haripad','Kayamkulam','Mavelikara','Chengannur']),
  ('Pathanamthitta', 111, array['Thiruvalla','Ranni','Aranmula','Konni','Adoor']),
  ('Kollam', 116, array['Karunagapally','Chavara','Kunnathur','Kottarakkara','Pathanapuram','Punalur','Chadayamangalam','Kundara','Kollam','Eravipuram','Chathannoor']),
  ('Thiruvananthapuram', 127, array['Varkala','Attingal','Chirayinkeezhu','Nedumangad','Vamanapuram','Kazhakkoottam','Vattiyoorkavu','Thiruvananthapuram','Nemom','Aruvikkara','Parassala','Kattakkada','Kovalam','Neyyattinkara'])
) x (district, first_no, names)
cross join lateral unnest(x.names) with ordinality n (name, i)
join public.districts d on d.name = x.district
where not exists (select 1 from public.assembly_constituencies a where a.ac_number = x.first_no + n.i - 1);

do $$ begin
  if (select count(*) from public.assembly_constituencies) <> 140 or (select max(ac_number) from public.assembly_constituencies) <> 140 then
    raise exception 'Expected 140 constituencies.';
  end if;
end $$;

-- 2. Whose voters -------------------------------------------------------------

-- Whole booths: the State office, and people with a voter role.
create function private.voter_full_part_ids() returns uuid[]
language sql stable security definer set search_path to '' as $$
  select case when private.is_state_office()
              then (select coalesce(array_agg(id), '{}') from public.ac_polling_parts)
              else private.geo_part_ids(false) end
$$;

-- Branches under the committees I am secretary of (only committees of these levels, if given).
create function private.voter_branch_ids(p_levels text[] default null) returns text[]
language sql stable security definer set search_path to '' as $$
  select coalesce(array_agg(distinct b.id), '{}')
  from public.units s
  join public.units b on b.level = 'branch' and s.id = any (b.ancestors)
  where s.id = any (array(select unnest(private.my_secretary_unit_ids())))
    and (p_levels is null or s.level::text = any (p_levels))
$$;

-- Booths where I also see houses with no branch yet.
create function private.voter_open_part_ids() returns uuid[]
language sql stable security definer set search_path to '' as $$
  select coalesce(array_agg(distinct x.id), '{}') from (
    select r.ac_part_id as id from public.house_branch_rules r
    where r.branch_id = any (array(select unnest(private.voter_branch_ids('{local,area,district}'))))
    union
    select p.id
    from public.roll_import_jobs j
    join public.assembly_constituencies a on a.ac_number = j.ac_number
    join public.ac_polling_parts p on p.ac_id = a.id and p.part_number = j.part_number
    where j.created_by = (select auth.uid()) and j.status = 'done'
      and not exists (select 1 from public.house_branch_rules r where r.ac_part_id = p.id)
      and exists (select 1 from public.units u where u.id = any (array(select unnest(private.my_secretary_unit_ids())))
                  and u.level <> 'branch')
  ) x
$$;

-- Every booth with at least one voter I may see. Voter rows are narrowed further below.
create or replace function private.voter_part_ids() returns uuid[]
language sql stable security definer set search_path to '' as $$
  select coalesce(array_agg(distinct x.id), '{}') from (
    select unnest(private.voter_full_part_ids()) as id
    union select unnest(private.voter_open_part_ids())
    union select v.ac_part_id from public.voters v
          where v.branch_id = any (array(select unnest(private.voter_branch_ids())))
  ) x
$$;

create function private.voter_visible(p_voter uuid) returns boolean
language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.voters v where v.id = p_voter and (
    v.ac_part_id = any (array(select unnest(private.voter_full_part_ids())))
    or v.branch_id = any (array(select unnest(private.voter_branch_ids())))
    or (v.branch_id is null and v.ac_part_id = any (array(select unnest(private.voter_open_part_ids()))))))
$$;

create function private.family_visible(p_family uuid) returns boolean
language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.voters v where v.household_id = p_family and (
    v.ac_part_id = any (array(select unnest(private.voter_full_part_ids())))
    or v.branch_id = any (array(select unnest(private.voter_branch_ids())))
    or (v.branch_id is null and v.ac_part_id = any (array(select unnest(private.voter_open_part_ids()))))))
$$;

-- Updating voters and families: voter roles, branch and local secretaries.
create function private.require_voter_change(p_voters uuid[]) returns void
language plpgsql stable security definer set search_path to '' as $$
begin
  if exists (
    select 1 from public.voters v where v.id = any (p_voters)
      and not (v.ac_part_id = any (array(select unnest(private.voter_full_part_ids())))
        or coalesce(v.branch_id = any (array(select unnest(private.voter_branch_ids('{branch,local}')))), false)
        or (v.branch_id is null and v.ac_part_id = any (array(select unnest(private.voter_open_part_ids())))
            and exists (select 1 from public.units u where u.level = 'local'
                        and u.id = any (array(select unnest(private.my_secretary_unit_ids()))))))
  ) then
    raise exception 'Only the branch or local secretary, or a voter admin, can change this voter.' using errcode = '42501';
  end if;
end $$;

-- 3. Put the rule into every function that reads or changes voters --------------

do $mig$
declare
  vis constant text := $v$(v.ac_part_id = any (array(select unnest(private.voter_full_part_ids())))
      or v.branch_id = any (array(select unnest(private.voter_branch_ids())))
      or (v.branch_id is null and v.ac_part_id = any (array(select unnest(private.voter_open_part_ids())))))$v$;
  d text;
  r record;
  last_fn text := '';
begin
  for r in
    select * from (values
    (1, 'public.voter_list', 'where v.ac_part_id = any (parts)', E'where v.ac_part_id = any (parts)\n    and {VIS}'),
    (2, 'public.voter_list', 'and p_ward_id is null then', 'and p_ward_id is null and p_branch_id is null then'),
    (3, 'public.voter_summary', 'where v.ac_part_id = any (private.voter_part_ids())', 'where {VIS}'),
    (4, 'public.voter_summary', 'or p_ward_id is not null)', 'or p_ward_id is not null or p_branch_id is not null)'),
    (5, 'public.voter_households', 'where h.ac_part_id = any (parts)', E'where h.ac_part_id = any (parts)\n    and {VIS}'),
    (6, 'public.voter_households', 'and (p_part_id is not null or p_local_body_id is not null)', 'and (p_part_id is not null or p_local_body_id is not null or p_branch_id is not null)'),
    (7, 'public.voter_crowded_houses', 'where v.ac_part_id = any (parts)', E'where v.ac_part_id = any (parts)\n      and {VIS}'),
    (8, 'public.voter_duplicates', 'where v.ac_part_id = any (parts)', E'where v.ac_part_id = any (parts)\n      and {VIS}'),
    (9, 'public.voter_overview', 'where v.ac_part_id = any (private.voter_part_ids())', 'where {VIS}'),
    (10, 'public.voter_recent_updates', 'where v.ac_part_id = any (private.voter_part_ids())', 'where {VIS}'),
    (11, 'public.voter_workers', 'where v.ac_part_id = any (private.voter_part_ids())', 'where {VIS}'),
    (12, 'private.related_families', 'and v.ac_part_id = any (private.voter_part_ids())', 'and {VIS}'),
    (13, 'private.family_part', '  return v_parts[1];', E'  if exists (select 1 from public.voters v where v.id = any (p_voter_ids) and (\n      {VIS}) is not true) then\n    raise exception ''You can only change families in your own area.'' using errcode = ''42501'';\n  end if;\n  perform private.require_voter_change(p_voter_ids);\n  return v_parts[1];'),
    (14, 'private.family_area', 'if not (v_part = any (private.voter_part_ids())) then', 'if not private.family_visible(p_household_id) then'),
    (15, 'public.voter_family_suggestions', 'not (v_part = any (private.voter_part_ids())) then', 'not private.family_visible(p_household_id) then'),
    (16, 'public.voter_family_suggestions', 'where v.ac_part_id = v_part and v.household_id is distinct from p_household_id', E'where v.ac_part_id = v_part and v.household_id is distinct from p_household_id\n      and {VIS}'),
    (17, 'public.voter_tharavad', 'h.ac_part_id = any (private.voter_part_ids())', 'private.family_visible(h.id)'),
    (18, 'public.voter_tharavad_link', 'x.ac_part_id = any (private.voter_part_ids())', 'private.family_visible(x.id)'),
    (19, 'public.voter_tharavad_link', 'loop perform private.family_area(h); end loop;', 'loop perform private.family_change(h); end loop;'),
    (20, 'public.voter_tharavad_unlink', 'perform private.family_area(p_household_id);', 'perform private.family_change(p_household_id);'),
    (21, 'public.voter_tharavad_rename', 'h.ac_part_id = any (private.voter_part_ids())', 'private.family_visible(h.id)'),
    (22, 'public.voter_influence_add', 'perform private.family_area(p_household_id);', 'perform private.family_change(p_household_id);'),
    (23, 'public.voter_influence_add', 'not (v_part = any (private.voter_part_ids())) then', 'not private.voter_visible(p_voter_id) then'),
    (24, 'public.voter_influence_remove', 'perform private.family_area(v_h);', 'perform private.family_change(v_h);'),
    (25, 'public.voter_family_set_key', 'perform private.family_area(p_household_id);', 'perform private.family_change(p_household_id);'),
    (26, 'public.voter_family_update', 'not (v_part = any (private.voter_part_ids())) then', 'not private.family_visible(p_household_id) then'),
    (27, 'public.voter_family_update', '  if nullif(trim(coalesce(p_label, '''')), '''') is not null then', E'  perform private.family_change(p_household_id);\n  if nullif(trim(coalesce(p_label, '''')), '''') is not null then'),
    (28, 'public.voter_family_move', 'h.ac_part_id = v_part) then', 'h.ac_part_id = v_part and private.family_visible(h.id)) then'),
    (29, 'public.voter_family_circle', 'where v.household_id = p_household_id)', 'where v.household_id = p_household_id and private.family_visible(i.household_id))'),
    (30, 'public.voter_set_note', 'v.ac_part_id = any (private.voter_part_ids())', '{VIS}'),
    (31, 'public.voter_set_note', '  if ph is not null and length(ph) = 12', E'  perform private.require_voter_change(array[p_voter_id]);\n  if ph is not null and length(ph) = 12'),
    (32, 'public.voter_branch_overview', 'where p.local_body_id = p_local_body_id and p.id = any (seen)', E'where (p_local_body_id is null or p.local_body_id = p_local_body_id) and p.id = any (seen)\n    and {VIS}'),
    (33, 'public.voter_branch_booth', '(select * from private.house_facts(array[p_part_id]))', E'(\n    select x.* from private.house_facts(array[p_part_id]) x join public.voters v on v.id = x.voter_id\n    where {VIS})'),
    (34, 'public.voter_branch_booth', 'where v.ac_part_id = p_part_id group by', 'where v.ac_part_id = p_part_id and {VIS} group by'),
    (35, 'public.voter_branch_houses', '(select * from private.house_facts(array[p_part_id]))', E'(\n    select x.* from private.house_facts(array[p_part_id]) x join public.voters v on v.id = x.voter_id\n    where {VIS})'),
    (36, 'public.voter_branch_set_houses', 'perform private.require_house_link(v_part);', 'perform private.require_house_pick(v_part, p_family_ids);'),
    (37, 'public.roll_import_retry', 'and j.ac_number = any (private.geo_ac_numbers())', 'and (j.ac_number = any (private.geo_ac_numbers()) or j.created_by = (select auth.uid()))')
    ) x (n, fn, find, put) order by n
  loop
    if r.fn <> last_fn then
      if last_fn <> '' then execute d; end if;
      select pg_get_functiondef(r.fn::regproc) into strict d;
      last_fn := r.fn;
    end if;
    if (length(d) - length(replace(d, r.find, ''))) / length(r.find) <> 1 then
      raise exception 'Step %: expected one match in %', r.n, r.fn;
    end if;
    d := replace(d, r.find, replace(r.put, '{VIS}', vis));
  end loop;
  execute d;
end $mig$;

create function private.family_change(p_family uuid) returns uuid
language plpgsql stable security definer set search_path to '' as $$
declare v_part uuid := private.family_area(p_family);
begin
  perform private.require_voter_change(array(select v.id from public.voters v where v.household_id = p_family));
  return v_part;
end $$;

-- 4. Linking houses: local secretaries and above -------------------------------

-- Booths whose rules I may change: my role covers the booth, its main branch
-- is under my committee, or it has no main branch and is open to me.
create or replace function private.house_link_part_ids() returns uuid[]
language sql stable security definer set search_path to '' as $$
  select coalesce(array_agg(p.id), '{}')
  from public.ac_polling_parts p
  join public.assembly_constituencies a on a.id = p.ac_id
  left join public.house_branch_rules r on r.ac_part_id = p.id and r.house_from is null and r.house_prefix is null
  where (select private.is_state_office())
     or exists (
       select 1 from private.my_grants_with('houses.link') g
       where g.place_type = 'state'
          or (g.place_type = 'district' and g.district_id = a.district_id)
          or (g.place_type = 'assembly_constituency' and g.ac_id = p.ac_id)
          or (g.place_type = 'local_body' and g.local_body_id = p.local_body_id))
     or r.branch_id = any (array(select unnest(private.voter_branch_ids('{local,area,district}'))))
     or (r.id is null and p.id = any (array(select unnest(private.voter_open_part_ids()))))
$$;

-- Moving single houses: in those booths, or houses already with my branches.
create function private.require_house_pick(p_part uuid, p_families uuid[]) returns void
language plpgsql stable security definer set search_path to '' as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if p_part = any (private.voter_full_part_ids()) then
    perform private.require_house_link(p_part);
  elsif exists (
    select 1 from public.voters v where v.household_id = any (p_families) and v.ac_part_id = p_part
      and not (coalesce(v.branch_id = any (array(select unnest(private.voter_branch_ids('{local,area,district}')))), false)
               or (v.branch_id is null and p_part = any (array(select unnest(private.voter_open_part_ids())))))
  ) then
    raise exception 'You cannot link houses to branches in this booth.' using errcode = '42501';
  end if;
end $$;

-- No panchayat given: every branch in the secretary's district, theirs first.
create or replace function public.voter_branch_options(p_local_body_id uuid)
returns table (id text, name text, local_id text, local_name text, voters bigint)
language plpgsql stable security definer set search_path to '' as $$
declare
  mine text[] := private.voter_branch_ids();
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  with parts as (
    select p.id from public.ac_polling_parts p
    where (p_local_body_id is null or p.local_body_id = p_local_body_id) and p.id = any (private.voter_part_ids())
  ), used as (
    select v.branch_id, count(*) as n from public.voters v
    where v.ac_part_id in (select parts.id from parts) and v.branch_id is not null
      and (v.ac_part_id = any (array(select unnest(private.voter_full_part_ids()))) or v.branch_id = any (mine))
    group by v.branch_id
  ), home as (
    select du.id from public.local_bodies lb
    join public.districts d on d.id = lb.district_id
    join public.units du on du.level = 'district' and lower(coalesce(du.place, du.name)) = lower(d.name)
    where lb.id = p_local_body_id and exists (select 1 from parts)
    union
    select du.id from public.units s join public.units du on du.level = 'district' and du.id = any (s.ancestors)
    where p_local_body_id is null and s.id = any (array(select unnest(private.my_secretary_unit_ids())))
  )
  select b.id, b.name, l.id, l.name, coalesce(used.n, 0)
  from home
  join public.units b on b.level = 'branch' and home.id = any (b.ancestors)
  left join public.units l on l.id = b.parent_id
  left join used on used.branch_id = b.id
  order by (b.id = any (mine)) desc, (used.n is null), l.name, b.name;
end $$;

-- 5. Uploading ECI rolls --------------------------------------------------------

create function private.roll_upload_ac_numbers() returns int[]
language sql stable security definer set search_path to '' as $$
  select coalesce(array_agg(distinct x.n), '{}') from (
    select unnest(private.geo_ac_numbers()) as n
    union
    select a.ac_number
    from public.units s
    join public.units du on du.level = 'district' and du.id = any (s.ancestors)
    join public.districts d on lower(d.name) = lower(coalesce(du.place, du.name))
    join public.assembly_constituencies a on a.district_id = d.id
    where s.id = any (array(select unnest(private.my_secretary_unit_ids()))) and s.level <> 'branch'
  ) x
$$;

alter policy "Area admins queue imports in their constituencies" on public.roll_import_jobs
  with check (created_by = (select auth.uid()) and status = 'queued'
              and ac_number = any ((select private.roll_upload_ac_numbers())::int[]));
alter policy "Area admins upload roll PDFs for their constituencies" on storage.objects
  with check (bucket_id = 'electoral-rolls'
              and (storage.foldername(name))[1] in (select n::text from unnest((select private.roll_upload_ac_numbers())) n));

-- A booth another committee already works on is not replaced by a secretary's upload.
create function private.guard_roll_upload() returns trigger
language plpgsql security definer set search_path to '' as $$
declare v_part uuid;
begin
  if auth.uid() is null or new.ac_number = any (private.geo_ac_numbers()) then return new; end if;
  select p.id into v_part from public.ac_polling_parts p
  join public.assembly_constituencies a on a.id = p.ac_id
  where a.ac_number = new.ac_number and p.part_number = new.part_number;
  if v_part is not null and not (v_part = any (private.voter_part_ids()))
     and exists (select 1 from public.voters v where v.ac_part_id = v_part) then
    raise exception 'This booth is already loaded. Ask the committee above to link its houses to your branches.' using errcode = 'P0001';
  end if;
  return new;
end $$;
create trigger roll_import_jobs_guard before insert on public.roll_import_jobs
  for each row execute function private.guard_roll_upload();

-- 6. What the app may show this person ------------------------------------------

create function public.voter_my_access() returns jsonb
language sql stable security definer set search_path to '' as $$
  select jsonb_build_object(
    'secretary', u.id is not null,
    'unit_id', u.id, 'unit_name', u.name, 'level', u.level,
    'can_link', coalesce(u.level <> 'branch', false),
    'can_update', exists (select 1 from public.units x where x.level in ('branch', 'local')
                          and x.id = any (array(select unnest(private.my_secretary_unit_ids())))),
    'upload_acs', to_jsonb(private.roll_upload_ac_numbers()))
  from (select 1) one
  left join lateral (
    select s.id, s.name, s.level from public.units s
    where s.id = any (array(select unnest(private.my_secretary_unit_ids())))
    order by cardinality(s.ancestors) limit 1) u on true
$$;

do $grant$
declare f regprocedure;
begin
  revoke all on function public.voter_my_access() from public, anon;
  grant execute on function public.voter_my_access() to authenticated, service_role;
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private' and p.proname in ('voter_full_part_ids', 'voter_branch_ids', 'voter_open_part_ids',
      'voter_visible', 'family_visible', 'require_voter_change', 'family_change', 'require_house_pick', 'guard_roll_upload')
  loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $grant$;
-- Used inside row rules, so signed-in people need to run it.
revoke all on function private.roll_upload_ac_numbers() from public, anon;
grant execute on function private.roll_upload_ac_numbers() to authenticated;

notify pgrst, 'reload schema';
