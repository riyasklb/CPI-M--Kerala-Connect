-- Circular audiences (concept note, flow 11): who receives a circular is a
-- list of levels, each with the roles that receive it (secretary,
-- secretariat, committee member), optionally limited to some districts.
-- The default, "all committee secretaries", is what circulars did before.
-- Also: a half-marked general body is not "low attendance" until the next day.

alter table public.circulars
  add column if not exists audience jsonb,
  add column if not exists districts text[];

create table if not exists public.circular_audience_presets (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) > 0),
  audience jsonb not null,
  districts text[],
  created_by uuid references public.members (id) on delete set null,
  created_at timestamptz not null default now()
);
alter table public.circular_audience_presets enable row level security;
drop policy if exists "State office keeps audience presets" on public.circular_audience_presets;
create policy "State office keeps audience presets" on public.circular_audience_presets
  for all to authenticated
  using ((select private.is_state_office()))
  with check ((select private.is_state_office()));
revoke all on public.circular_audience_presets from anon;
grant select, insert, update, delete on public.circular_audience_presets to authenticated;

create or replace function private.audience_units(p_audience jsonb, p_districts text[])
returns table (unit_id text, level text)
language sql stable security definer set search_path = '' as $$
  select u.id, u.level::text
  from public.units u
  where exists (select 1 from jsonb_array_elements(p_audience) a where a->>'level' = u.level::text)
    and (coalesce(array_length(p_districts, 1), 0) = 0
         or u.level = 'state'
         or u.ancestors && p_districts)
$$;

create or replace function private.audience_members(p_audience jsonb, p_districts text[])
returns table (member_id uuid)
language sql stable security definer set search_path = '' as $$
  select distinct s.member_id
  from private.audience_units(p_audience, p_districts) au
  join public.seats s on s.unit_id = au.unit_id
  join public.members m on m.id = s.member_id and m.status = 'active'
  where exists (select 1 from jsonb_array_elements(p_audience) a
                where a->>'level' = au.level and (a->'roles') ? s.role::text)
$$;

create or replace function private.check_audience(p_audience jsonb)
returns void language plpgsql immutable set search_path = '' as $$
declare a jsonb;
begin
  if p_audience is null or jsonb_typeof(p_audience) <> 'array' or jsonb_array_length(p_audience) = 0 then
    raise exception 'Choose who receives the circular.' using errcode = 'P0001';
  end if;
  for a in select * from jsonb_array_elements(p_audience) loop
    if (a->>'level') not in ('state', 'district', 'area', 'local', 'branch')
       or jsonb_typeof(a->'roles') <> 'array' or jsonb_array_length(a->'roles') = 0
       or exists (select 1 from jsonb_array_elements_text(a->'roles') r
                  where r not in ('secretary', 'secretariat', 'member')) then
      raise exception 'Choose who receives the circular.' using errcode = 'P0001';
    end if;
  end loop;
end $$;

create or replace function public.circular_audience_count(p_audience jsonb, p_districts text[] default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.require_state_office();
  perform private.check_audience(p_audience);
  return jsonb_build_object(
    'committees', (select count(*) from private.audience_units(p_audience, p_districts)),
    'people', (select count(*) from private.audience_members(p_audience, p_districts)));
end $$;
revoke all on function public.circular_audience_count(jsonb, text[]) from public, anon;
grant execute on function public.circular_audience_count(jsonb, text[]) to authenticated;

create or replace function public.issue_circular_to(
  p_subject text, p_body text, p_category text, p_urgent boolean, p_due_by date,
  p_audience jsonb, p_districts text[] default null,
  p_attachments jsonb default '[]'::jsonb, p_draft_id uuid default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_root text;
  v_id uuid;
  v_ref text;
  v_count int;
  v_people int;
  v_me uuid := (select private.my_member_id());
begin
  perform private.require_state_office();
  perform private.check_circular_fields(p_subject, p_body, p_category, p_due_by);
  perform private.check_circular_attachments(p_attachments);
  perform private.check_audience(p_audience);
  if p_due_by < current_date then
    raise exception 'The due date cannot be in the past.' using errcode = 'P0001';
  end if;
  select id into v_root from public.units where parent_id is null;
  select count(*) into v_people from private.audience_members(p_audience, p_districts);
  if v_people = 0 then
    raise exception 'Nobody in the app is in this group yet.' using errcode = 'P0001';
  end if;
  select 'SC/' || extract(year from now())::int || '/' || lpad((count(*) + 1)::text, 3, '0')
    into v_ref
    from public.circulars
   where from_unit_id = v_root and ref_no is not null
     and extract(year from issued_at) = extract(year from now());
  insert into public.circulars (from_unit_id, subject, body, urgent, due_by, created_by,
                                ref_no, category, version, attachments, audience, districts)
  values (v_root, trim(p_subject), trim(p_body), coalesce(p_urgent, false), p_due_by, v_me,
          v_ref, p_category, 1, coalesce(p_attachments, '[]'::jsonb), p_audience,
          case when coalesce(array_length(p_districts, 1), 0) = 0 then null else p_districts end)
  returning id into v_id;
  insert into public.circular_targets (circular_id, unit_id)
  select v_id, au.unit_id from private.audience_units(p_audience, p_districts) au;
  get diagnostics v_count = row_count;
  insert into public.circular_events (circular_id, member_id, kind, note)
  values (v_id, v_me, 'issued', v_count || ' committees · ' || v_people || ' people');
  if p_draft_id is not null then
    delete from public.circular_drafts where id = p_draft_id;
  end if;
  return v_id;
end $$;
revoke all on function public.issue_circular_to(text, text, text, boolean, date, jsonb, text[], jsonb, uuid) from public, anon;
grant execute on function public.issue_circular_to(text, text, text, boolean, date, jsonb, text[], jsonb, uuid) to authenticated;

create or replace function private.visible_circular_ids()
returns uuid[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct c.id), '{}')
  from public.circulars c
  left join public.circular_targets t on t.circular_id = c.id
  where c.from_unit_id = any ((select private.visible_unit_ids())::text[])
     or (c.audience is null and t.unit_id = any ((select private.visible_unit_ids())::text[]))
     or (c.audience is not null and exists (
           select 1
           from public.seats s
           join public.members m on m.id = s.member_id and m.user_id = (select auth.uid())
           join public.units u on u.id = s.unit_id
           where s.unit_id = t.unit_id
             and exists (select 1 from jsonb_array_elements(c.audience) a
                         where a->>'level' = u.level::text and (a->'roles') ? s.role::text)))
$$;

create or replace function private.push_on_circular_targets()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_c record;
  v_ids uuid[];
  v_from text;
begin
  for v_c in
    select distinct c.id, c.audience, c.districts, c.urgent, c.subject, c.from_unit_id, c.created_by
    from new_targets t
    join public.circulars c on c.id = t.circular_id
    where not coalesce(c.is_sample, false)
  loop
    if v_c.audience is null then
      perform private.notify_push(jsonb_build_object('type', 'circular', 'circular_id', v_c.id));
    else
      select array_agg(member_id) into v_ids
      from private.audience_members(v_c.audience, v_c.districts)
      where member_id is distinct from v_c.created_by;
      select name into v_from from public.units where id = v_c.from_unit_id;
      if v_ids is not null then
        perform private.notify_push(jsonb_build_object(
          'type', 'direct', 'member_ids', to_jsonb(v_ids),
          'title', case when v_c.urgent then 'Urgent circular' else 'New circular' end
                   || coalesce(' from ' || v_from, ''),
          'body', coalesce(v_c.subject, ''),
          'data', jsonb_build_object('type', 'circular', 'circular_id', v_c.id)));
      end if;
    end if;
  end loop;
  return null;
end $$;

-- org_attention's one-day rule for general bodies is folded into the
-- organisation_phase1 migration file, so a fresh database gets it too.
