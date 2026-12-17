-- Circulars, made simple: to all secretaries, to all secretaries and
-- members, or to chosen committees and branches. Whoever a circular was
-- sent to can read it, ordinary members too; nobody else on the committee.

alter table public.circulars
  add column if not exists sent_units text[],
  add column if not exists sent_below boolean not null default false;
comment on column public.circulars.sent_units is 'The committees and branches chosen by the sender; null when sent to all.';
comment on column public.circulars.sent_below is 'Also sent to everything under sent_units.';

-- What was chosen on the Send to step of a draft:
-- {"mode": "secretaries"|"everyone"|"chosen", "units": [], "members": bool, "below": bool}
alter table public.circular_drafts add column if not exists send_to jsonb;

create or replace function private.circular_send_units(p_members boolean, p_units text[], p_below boolean)
returns table (unit_id text)
language sql stable security definer set search_path = '' as $$
  select u.id
  from public.units u
  where case
    -- All: the State secretary is the sender, so "all secretaries" starts
    -- at the districts.
    when p_units is null then coalesce(p_members, false) or u.parent_id is not null
    when coalesce(p_below, false) then u.ancestors && p_units
    else u.id = any (p_units)
  end
$$;

create or replace function private.circular_send_people(p_members boolean, p_units text[], p_below boolean)
returns table (member_id uuid)
language sql stable security definer set search_path = '' as $$
  select distinct s.member_id
  from private.circular_send_units(p_members, p_units, p_below) t
  join public.seats s on s.unit_id = t.unit_id
  join public.members m on m.id = s.member_id and m.status = 'active'
  where coalesce(p_members, false) or s.role = 'secretary'
$$;

create or replace function public.circular_reach(
  p_members boolean, p_units text[] default null, p_below boolean default false
) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.require_state_office();
  return jsonb_build_object(
    'committees', (select count(*) from private.circular_send_units(p_members, p_units, p_below)),
    'people', (select count(*) from private.circular_send_people(p_members, p_units, p_below)));
end $$;
revoke all on function public.circular_reach(boolean, text[], boolean) from public, anon;
grant execute on function public.circular_reach(boolean, text[], boolean) to authenticated;

create or replace function public.send_circular(
  p_subject text, p_body text, p_category text, p_urgent boolean, p_due_by date,
  p_members boolean, p_units text[] default null, p_below boolean default false,
  p_attachments jsonb default '[]'::jsonb, p_draft_id uuid default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_root text;
  v_id uuid;
  v_ref text;
  v_count int;
  v_people int;
  v_roles jsonb := case when coalesce(p_members, false)
                        then '["secretary","secretariat","member"]'::jsonb else '["secretary"]'::jsonb end;
  v_me uuid := (select private.my_member_id());
begin
  perform private.require_state_office();
  perform private.check_circular_fields(p_subject, p_body, p_category, p_due_by);
  perform private.check_circular_attachments(p_attachments);
  if p_due_by < current_date then
    raise exception 'The due date cannot be in the past.' using errcode = 'P0001';
  end if;
  if p_units is not null and cardinality(p_units) = 0 then
    raise exception 'Choose who receives the circular.' using errcode = 'P0001';
  end if;
  if exists (select 1 from unnest(p_units) x where not exists (select 1 from public.units u where u.id = x)) then
    raise exception 'One of the chosen committees is not there any more. Choose again.' using errcode = 'P0001';
  end if;
  select count(*) into v_people from private.circular_send_people(p_members, p_units, p_below);
  if v_people = 0 then
    raise exception 'Nobody in the app is in this group yet.' using errcode = 'P0001';
  end if;
  select id into v_root from public.units where parent_id is null;
  select 'SC/' || extract(year from now())::int || '/' || lpad((count(*) + 1)::text, 3, '0')
    into v_ref
    from public.circulars
   where from_unit_id = v_root and ref_no is not null
     and extract(year from issued_at) = extract(year from now());
  insert into public.circulars (from_unit_id, subject, body, urgent, due_by, created_by,
                                ref_no, category, version, attachments, audience, sent_units, sent_below)
  values (v_root, trim(p_subject), trim(p_body), coalesce(p_urgent, false), p_due_by, v_me,
          v_ref, p_category, 1, coalesce(p_attachments, '[]'::jsonb),
          (select jsonb_agg(jsonb_build_object('level', l, 'roles', v_roles))
             from unnest(array['state', 'district', 'area', 'local', 'branch']) l),
          p_units, p_units is not null and coalesce(p_below, false))
  returning id into v_id;
  insert into public.circular_targets (circular_id, unit_id)
  select v_id, t.unit_id from private.circular_send_units(p_members, p_units, p_below) t;
  get diagnostics v_count = row_count;
  insert into public.circular_events (circular_id, member_id, kind, note)
  values (v_id, v_me, 'issued', v_count || ' committees · ' || v_people || ' people');
  if p_draft_id is not null then
    delete from public.circular_drafts where id = p_draft_id;
  end if;
  return v_id;
end $$;
revoke all on function public.send_circular(text, text, text, boolean, date, boolean, text[], boolean, jsonb, uuid) from public, anon;
grant execute on function public.send_circular(text, text, text, boolean, date, boolean, text[], boolean, jsonb, uuid) to authenticated;

-- Who reads a circular: the State committee that sent it; the people it was
-- sent to (one for secretaries is for secretaries, not their members); and
-- the secretaries of the committees above those it was sent to.
create or replace function private.visible_circular_ids()
returns uuid[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct x.id), '{}')
  from (
    select c.id
    from public.circulars c
    where c.from_unit_id = any ((select private.visible_unit_ids())::text[])
    union all
    select c.id
    from public.members m
    join public.seats s on s.member_id = m.id
    join public.units u on u.id = s.unit_id
    join public.circular_targets t on t.unit_id = s.unit_id
    join public.circulars c on c.id = t.circular_id
    where m.user_id = (select auth.uid())
      and case when c.audience is null then s.role = 'secretary'
               else exists (select 1 from jsonb_array_elements(c.audience) a
                            where a->>'level' = u.level::text and (a->'roles') ? s.role::text) end
    union all
    select t.circular_id
    from public.units u
    join public.circular_targets t on t.unit_id = u.id
    where u.ancestors && (select private.my_secretary_unit_ids())::text[]
  ) x
$$;

-- Notifications go to exactly the committees it was addressed to.
create or replace function private.push_on_circular_targets()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_c record;
  v_ids uuid[];
  v_from text;
begin
  for v_c in
    select distinct c.id, c.audience, c.urgent, c.subject, c.from_unit_id, c.created_by
    from new_targets t
    join public.circulars c on c.id = t.circular_id
    where not coalesce(c.is_sample, false)
  loop
    if v_c.audience is null then
      perform private.notify_push(jsonb_build_object('type', 'circular', 'circular_id', v_c.id));
    else
      select array_agg(distinct s.member_id) into v_ids
      from new_targets t
      join public.units u on u.id = t.unit_id
      join public.seats s on s.unit_id = t.unit_id
      join public.members m on m.id = s.member_id and m.status = 'active'
      where t.circular_id = v_c.id
        and s.member_id is distinct from v_c.created_by
        and exists (select 1 from jsonb_array_elements(v_c.audience) a
                    where a->>'level' = u.level::text and (a->'roles') ? s.role::text);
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
