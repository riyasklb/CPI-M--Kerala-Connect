-- Circulars: drafts for the State office, PDF/photo attachments, and live
-- updates so secretaries see a new circular as soon as it is sent.

-- ------------------------------------------------------------ attachments
-- Each circular (and each kept version) carries a list of files:
-- [{"path": "files/<id>/<name>", "name": "...", "mime": "...", "size": 123}]
alter table public.circulars
  add column if not exists attachments jsonb not null default '[]'::jsonb;
alter table public.circular_versions
  add column if not exists attachments jsonb not null default '[]'::jsonb;

create or replace function private.check_circular_attachments(p jsonb)
returns void
language plpgsql
immutable
set search_path to ''
as $$
declare
  a jsonb;
begin
  if p is null then return; end if;
  if jsonb_typeof(p) <> 'array' then
    raise exception 'Attachments must be a list.' using errcode = 'P0001';
  end if;
  if jsonb_array_length(p) > 5 then
    raise exception 'Attach at most 5 files.' using errcode = 'P0001';
  end if;
  for a in select * from jsonb_array_elements(p) loop
    if coalesce(a->>'path', '') !~ '^files/[0-9a-f-]{36}/[^/]+$'
       or coalesce(a->>'name', '') = ''
       or coalesce(a->>'mime', '') not in ('application/pdf', 'image/jpeg', 'image/png', 'image/webp', 'image/heic') then
      raise exception 'One of the attached files is not valid.' using errcode = 'P0001';
    end if;
  end loop;
end $$;

-- ------------------------------------------------------------ file storage
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('circular-files', 'circular-files', false, 10485760,
        array['application/pdf', 'image/jpeg', 'image/png', 'image/webp', 'image/heic'])
on conflict (id) do update
  set public = false, file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- Who may open a file: the State office, or anyone who can see a circular
-- (or one of its earlier versions) that carries it.
create or replace function private.can_read_circular_file(p_name text)
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select (select private.is_state_office())
      or exists (
           select 1 from public.circulars c
           where c.id = any ((select private.visible_circular_ids())::uuid[])
             and c.attachments @> jsonb_build_array(jsonb_build_object('path', p_name)))
      or exists (
           select 1 from public.circular_versions v
           where v.circular_id = any ((select private.visible_circular_ids())::uuid[])
             and v.attachments @> jsonb_build_array(jsonb_build_object('path', p_name)))
$$;

drop policy if exists "State office uploads circular files" on storage.objects;
create policy "State office uploads circular files" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'circular-files' and (select private.is_state_office()));

drop policy if exists "State office removes circular files" on storage.objects;
create policy "State office removes circular files" on storage.objects
  for delete to authenticated
  using (bucket_id = 'circular-files' and (select private.is_state_office()));

drop policy if exists "Readers open circular files" on storage.objects;
create policy "Readers open circular files" on storage.objects
  for select to authenticated
  using (bucket_id = 'circular-files' and private.can_read_circular_file(name));

-- ------------------------------------------------------------------ drafts
create table if not exists public.circular_drafts (
  id uuid primary key default gen_random_uuid(),
  subject text not null default '',
  body text not null default '',
  category text not null default 'directive'
    check (category in ('directive', 'campaign', 'programme', 'information')),
  urgent boolean not null default false,
  due_by date,
  levels public.org_level[] not null default array['district', 'area', 'local', 'branch']::public.org_level[],
  attachments jsonb not null default '[]'::jsonb,
  created_by uuid references public.members(id) on delete set null,
  updated_by uuid references public.members(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists circular_drafts_updated_idx on public.circular_drafts (updated_at desc);
create index if not exists circular_drafts_created_by_idx on public.circular_drafts (created_by);
create index if not exists circular_drafts_updated_by_idx on public.circular_drafts (updated_by);

alter table public.circular_drafts enable row level security;

-- Drafts are shared by the whole State office (secretary and secretariat).
drop policy if exists "State office reads drafts" on public.circular_drafts;
create policy "State office reads drafts" on public.circular_drafts
  for select to authenticated using ((select private.is_state_office()));
drop policy if exists "State office writes drafts" on public.circular_drafts;
create policy "State office writes drafts" on public.circular_drafts
  for insert to authenticated with check ((select private.is_state_office()));
drop policy if exists "State office updates drafts" on public.circular_drafts;
create policy "State office updates drafts" on public.circular_drafts
  for update to authenticated
  using ((select private.is_state_office())) with check ((select private.is_state_office()));
drop policy if exists "State office deletes drafts" on public.circular_drafts;
create policy "State office deletes drafts" on public.circular_drafts
  for delete to authenticated using ((select private.is_state_office()));

grant select, insert, update, delete on public.circular_drafts to authenticated;

-- Stamp who saved it and when.
create or replace function private.stamp_circular_draft()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
begin
  perform private.check_circular_attachments(new.attachments);
  new.updated_at := now();
  new.updated_by := (select private.my_member_id());
  if tg_op = 'INSERT' then
    new.created_by := new.updated_by;
    new.created_at := now();
  end if;
  return new;
end $$;

drop trigger if exists circular_drafts_stamp on public.circular_drafts;
create trigger circular_drafts_stamp
  before insert or update on public.circular_drafts
  for each row execute function private.stamp_circular_draft();

-- ------------------------------------------------------------ issue / edit
drop function if exists public.issue_circular(text, text, text, boolean, date, public.org_level[]);
create function public.issue_circular(
  p_subject text, p_body text, p_category text, p_urgent boolean, p_due_by date,
  p_levels public.org_level[], p_attachments jsonb default '[]'::jsonb, p_draft_id uuid default null)
returns uuid
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_root text;
  v_id uuid;
  v_ref text;
  v_count int;
  v_me uuid := (select private.my_member_id());
begin
  perform private.require_state_office();
  perform private.check_circular_fields(p_subject, p_body, p_category, p_due_by);
  perform private.check_circular_attachments(p_attachments);
  if p_due_by < current_date then
    raise exception 'The due date cannot be in the past.' using errcode = 'P0001';
  end if;
  select id into v_root from public.units where parent_id is null;
  if coalesce(array_length(p_levels, 1), 0) = 0 then
    raise exception 'Choose who receives the circular.' using errcode = 'P0001';
  end if;
  select 'SC/' || extract(year from now())::int || '/' ||
         lpad((count(*) + 1)::text, 3, '0')
    into v_ref
    from public.circulars
   where from_unit_id = v_root and ref_no is not null
     and extract(year from issued_at) = extract(year from now());
  insert into public.circulars (from_unit_id, subject, body, urgent, due_by, created_by,
                                ref_no, category, version, attachments)
  values (v_root, trim(p_subject), trim(p_body), coalesce(p_urgent, false), p_due_by, v_me,
          v_ref, p_category, 1, coalesce(p_attachments, '[]'::jsonb))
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
  -- The draft it came from is done with.
  if p_draft_id is not null then
    delete from public.circular_drafts where id = p_draft_id;
  end if;
  return v_id;
end $function$;

drop function if exists public.edit_circular(uuid, text, text, text, boolean, date, text);
create function public.edit_circular(
  p_circular_id uuid, p_subject text, p_body text, p_category text, p_urgent boolean,
  p_due_by date, p_change_note text, p_attachments jsonb default null)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  c public.circulars;
  v_me uuid := (select private.my_member_id());
  v_files jsonb;
begin
  perform private.require_state_office();
  select * into c from public.circulars where id = p_circular_id for update;
  if not found or c.from_unit_id <> (select id from public.units where parent_id is null) then
    raise exception 'Only circulars issued by the State can be edited here.' using errcode = 'P0001';
  end if;
  perform private.check_circular_fields(p_subject, p_body, p_category, p_due_by);
  perform private.check_circular_attachments(p_attachments);
  v_files := coalesce(p_attachments, c.attachments);
  if length(trim(coalesce(p_change_note, ''))) < 3 then
    raise exception 'Say briefly what you changed.' using errcode = 'P0001';
  end if;
  if trim(p_subject) = c.subject and trim(p_body) = c.body and p_category = c.category
     and coalesce(p_urgent, false) = c.urgent and p_due_by = c.due_by
     and v_files = c.attachments then
    raise exception 'Nothing has changed.' using errcode = 'P0001';
  end if;
  insert into public.circular_versions (circular_id, version, subject, body, category, urgent, due_by,
                                        edited_at, edited_by, change_note, attachments)
  values (c.id, c.version, c.subject, c.body, c.category, c.urgent, c.due_by,
          coalesce(c.updated_at, c.issued_at), coalesce(c.updated_by, c.created_by), '', c.attachments);
  update public.circulars
     set subject = trim(p_subject), body = trim(p_body), category = p_category,
         urgent = coalesce(p_urgent, false), due_by = p_due_by, attachments = v_files,
         version = c.version + 1, updated_at = now(), updated_by = v_me
   where id = c.id;
  insert into public.circular_events (circular_id, member_id, kind, note)
  values (c.id, v_me, 'edited', 'Version ' || (c.version + 1) || ': ' || trim(p_change_note));
end $function$;

revoke execute on function public.issue_circular(text, text, text, boolean, date, public.org_level[], jsonb, uuid) from public, anon;
revoke execute on function public.edit_circular(uuid, text, text, text, boolean, date, text, jsonb) from public, anon;
grant execute on function public.issue_circular(text, text, text, boolean, date, public.org_level[], jsonb, uuid) to authenticated;
grant execute on function public.edit_circular(uuid, text, text, text, boolean, date, text, jsonb) to authenticated;

-- ------------------------------------------------------------ live updates
-- Every issue, edit and opening is a circular_events row; readers only get
-- the rows their circular policy lets them see.
do $$
begin
  if not exists (select 1 from pg_publication_tables
                 where pubname = 'supabase_realtime' and tablename = 'circular_events') then
    alter publication supabase_realtime add table public.circular_events;
  end if;
end $$;
