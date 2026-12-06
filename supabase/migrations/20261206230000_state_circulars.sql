-- State circulars: the State office (State secretary and secretariat)
-- issues and edits circulars; every committee secretary below receives
-- them and replies. Every change is kept: earlier versions of the text in
-- circular_versions, and every step (issued, edited, read, acknowledged,
-- acted on) in circular_events.

alter table public.circulars
  add column if not exists ref_no text,
  add column if not exists category text not null default 'directive',
  add column if not exists version int not null default 1,
  add column if not exists updated_at timestamptz,
  add column if not exists updated_by uuid references public.members(id) on delete set null;

do $$ begin
  alter table public.circulars add constraint circulars_category_check
    check (category in ('directive', 'campaign', 'programme', 'information'));
exception when duplicate_object then null;
end $$;

alter table public.circular_targets
  add column if not exists read_at timestamptz,
  add column if not exists responded_by uuid references public.members(id) on delete set null;

create table if not exists public.circular_versions (
  id uuid primary key default gen_random_uuid(),
  circular_id uuid not null references public.circulars(id) on delete cascade,
  version int not null,
  subject text not null,
  body text not null,
  category text not null,
  urgent boolean not null,
  due_by date not null,
  edited_at timestamptz not null default now(),
  edited_by uuid references public.members(id) on delete set null,
  change_note text not null default '',
  unique (circular_id, version)
);

create table if not exists public.circular_events (
  id uuid primary key default gen_random_uuid(),
  circular_id uuid not null references public.circulars(id) on delete cascade,
  unit_id text references public.units(id) on delete cascade,
  member_id uuid references public.members(id) on delete set null,
  kind text not null check (kind in ('issued', 'edited', 'read', 'acknowledged', 'acted_on', 'reopened')),
  note text not null default '',
  at timestamptz not null default now()
);

create index if not exists circular_events_circular_at on public.circular_events (circular_id, at);
create index if not exists circular_versions_circular on public.circular_versions (circular_id, version);

alter table public.circular_versions enable row level security;
alter table public.circular_events enable row level security;

drop policy if exists "Members see circular versions in their area" on public.circular_versions;
create policy "Members see circular versions in their area" on public.circular_versions
  for select to authenticated
  using (circular_id = any ((select private.visible_circular_ids())::uuid[]));

drop policy if exists "Members see circular history in their area" on public.circular_events;
create policy "Members see circular history in their area" on public.circular_events
  for select to authenticated
  using (circular_id = any ((select private.visible_circular_ids())::uuid[]));

grant select on public.circular_versions, public.circular_events to authenticated;

-- Every change now goes through the functions below, so the history is
-- always written.
revoke insert, update, delete on public.circulars from authenticated;
revoke insert, update, delete on public.circular_targets from authenticated;

-- ------------------------------------------------------------------ helpers

-- The State secretary or a member of the State secretariat.
create or replace function private.is_state_office()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.seats s
    join public.units u on u.id = s.unit_id and u.parent_id is null
    where s.member_id = (select private.my_member_id())
      and s.role in ('secretary', 'secretariat')
  )
$$;

create or replace function private.require_state_office()
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_state_office() then
    raise exception 'Only the State office can issue or edit circulars.' using errcode = 'P0001';
  end if;
end $$;

create or replace function private.check_circular_fields(
  p_subject text, p_body text, p_category text, p_due_by date
) returns void language plpgsql immutable set search_path = '' as $$
begin
  if length(trim(coalesce(p_subject, ''))) < 5 then
    raise exception 'Give the circular a subject.' using errcode = 'P0001';
  end if;
  if length(trim(coalesce(p_body, ''))) < 20 then
    raise exception 'Write the circular (at least a sentence or two).' using errcode = 'P0001';
  end if;
  if p_category not in ('directive', 'campaign', 'programme', 'information') then
    raise exception 'Choose a kind of circular.' using errcode = 'P0001';
  end if;
  if p_due_by is null then
    raise exception 'Set a date for replies.' using errcode = 'P0001';
  end if;
end $$;

-- ------------------------------------------------------------ the actions

-- Issues a circular from the State to every committee at the chosen
-- levels. Returns its id.
create or replace function public.issue_circular(
  p_subject text, p_body text, p_category text, p_urgent boolean,
  p_due_by date, p_levels public.org_level[]
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_root text;
  v_id uuid;
  v_ref text;
  v_count int;
  v_me uuid := (select private.my_member_id());
begin
  perform private.require_state_office();
  perform private.check_circular_fields(p_subject, p_body, p_category, p_due_by);
  if p_due_by < current_date then
    raise exception 'The reply date cannot be in the past.' using errcode = 'P0001';
  end if;
  select id into v_root from public.units where parent_id is null;
  if coalesce(array_length(p_levels, 1), 0) = 0 then
    raise exception 'Choose who receives the circular.' using errcode = 'P0001';
  end if;
  -- SC/2026/007: the State Committee's running number for the year.
  select 'SC/' || extract(year from now())::int || '/' ||
         lpad((count(*) + 1)::text, 3, '0')
    into v_ref
    from public.circulars
   where from_unit_id = v_root and ref_no is not null
     and extract(year from issued_at) = extract(year from now());
  insert into public.circulars (from_unit_id, subject, body, urgent, due_by, created_by,
                                ref_no, category, version)
  values (v_root, trim(p_subject), trim(p_body), coalesce(p_urgent, false), p_due_by, v_me,
          v_ref, p_category, 1)
  returning id into v_id;
  insert into public.circular_targets (circular_id, unit_id)
  select v_id, u.id from public.units u
   where u.id <> v_root and u.level = any (p_levels);
  get diagnostics v_count = row_count;
  if v_count = 0 then
    raise exception 'There are no committees at the chosen levels.' using errcode = 'P0001';
  end if;
  insert into public.circular_events (circular_id, member_id, kind, note)
  values (v_id, v_me, 'issued', v_count || ' committees');
  return v_id;
end $$;

-- Edits a State circular. The text before the edit is kept as a version.
create or replace function public.edit_circular(
  p_circular_id uuid, p_subject text, p_body text, p_category text,
  p_urgent boolean, p_due_by date, p_change_note text
) returns void language plpgsql security definer set search_path = '' as $$
declare
  c public.circulars;
  v_me uuid := (select private.my_member_id());
begin
  perform private.require_state_office();
  select * into c from public.circulars where id = p_circular_id for update;
  if not found or c.from_unit_id <> (select id from public.units where parent_id is null) then
    raise exception 'Only circulars issued by the State can be edited here.' using errcode = 'P0001';
  end if;
  perform private.check_circular_fields(p_subject, p_body, p_category, p_due_by);
  if length(trim(coalesce(p_change_note, ''))) < 3 then
    raise exception 'Say briefly what you changed.' using errcode = 'P0001';
  end if;
  if trim(p_subject) = c.subject and trim(p_body) = c.body and p_category = c.category
     and coalesce(p_urgent, false) = c.urgent and p_due_by = c.due_by then
    raise exception 'Nothing has changed.' using errcode = 'P0001';
  end if;
  insert into public.circular_versions (circular_id, version, subject, body, category, urgent, due_by,
                                        edited_at, edited_by, change_note)
  values (c.id, c.version, c.subject, c.body, c.category, c.urgent, c.due_by,
          coalesce(c.updated_at, c.issued_at), coalesce(c.updated_by, c.created_by), '');
  update public.circulars
     set subject = trim(p_subject), body = trim(p_body), category = p_category,
         urgent = coalesce(p_urgent, false), due_by = p_due_by,
         version = c.version + 1, updated_at = now(), updated_by = v_me
   where id = c.id;
  insert into public.circular_events (circular_id, member_id, kind, note)
  values (c.id, v_me, 'edited', 'Version ' || (c.version + 1) || ': ' || trim(p_change_note));
end $$;

-- A secretary opened the circular: marks it read for their committees.
create or replace function public.mark_circular_read(p_circular_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := (select private.my_member_id());
  r record;
begin
  for r in
    update public.circular_targets
       set read_at = now()
     where circular_id = p_circular_id and read_at is null
       and unit_id = any ((select private.my_secretary_unit_ids())::text[])
    returning unit_id
  loop
    insert into public.circular_events (circular_id, unit_id, member_id, kind)
    values (p_circular_id, r.unit_id, v_me, 'read');
  end loop;
end $$;

-- The secretary of a receiving committee replies for it.
create or replace function public.respond_circular(
  p_circular_id uuid, p_unit_id text, p_status public.reply_status, p_note text default ''
) returns void language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := (select private.my_member_id());
begin
  if not (p_unit_id = any ((select private.my_secretary_unit_ids())::text[])) then
    raise exception 'Only the secretary of this committee can reply for it.' using errcode = 'P0001';
  end if;
  update public.circular_targets
     set status = p_status,
         note = coalesce(trim(p_note), ''),
         responded_at = case when p_status = 'pending' then null else now() end,
         responded_by = case when p_status = 'pending' then null else v_me end,
         read_at = coalesce(read_at, now())
   where circular_id = p_circular_id and unit_id = p_unit_id;
  if not found then
    raise exception 'This circular was not sent to your committee.' using errcode = 'P0001';
  end if;
  insert into public.circular_events (circular_id, unit_id, member_id, kind, note)
  values (p_circular_id, p_unit_id, v_me,
          case p_status when 'acknowledged' then 'acknowledged'
                        when 'acted_on' then 'acted_on'
                        else 'reopened' end,
          coalesce(trim(p_note), ''));
end $$;

revoke all on function public.issue_circular(text, text, text, boolean, date, public.org_level[]) from public, anon;
revoke all on function public.edit_circular(uuid, text, text, text, boolean, date, text) from public, anon;
revoke all on function public.mark_circular_read(uuid) from public, anon;
revoke all on function public.respond_circular(uuid, text, public.reply_status, text) from public, anon;
grant execute on function public.issue_circular(text, text, text, boolean, date, public.org_level[]) to authenticated;
grant execute on function public.edit_circular(uuid, text, text, text, boolean, date, text) to authenticated;
grant execute on function public.mark_circular_read(uuid) to authenticated;
grant execute on function public.respond_circular(uuid, text, public.reply_status, text) to authenticated;

-- Existing circulars: give them a history to start from.
insert into public.circular_events (circular_id, member_id, kind, note, at)
select c.id, c.created_by, 'issued',
       (select count(*) from public.circular_targets t where t.circular_id = c.id) || ' committees',
       c.issued_at
  from public.circulars c
 where not exists (select 1 from public.circular_events e where e.circular_id = c.id and e.kind = 'issued');

insert into public.circular_events (circular_id, unit_id, kind, note, at)
select t.circular_id, t.unit_id,
       case t.status when 'acknowledged' then 'acknowledged' else 'acted_on' end,
       coalesce(t.note, ''), t.responded_at
  from public.circular_targets t
 where t.status <> 'pending' and t.responded_at is not null
   and not exists (select 1 from public.circular_events e
                   where e.circular_id = t.circular_id and e.unit_id = t.unit_id
                     and e.kind in ('acknowledged', 'acted_on'));
