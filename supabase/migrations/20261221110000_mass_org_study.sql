-- DYFI / SFI Study: each organisation's own library, built like the party's
-- Study Centre (books & documents, news & media, learning documents,
-- history). Party material stays party-only.
--
-- Who adds: secretaries and presidents of committees above unit level, and
-- study admins. Who approves: never the person who added it; a study admin
-- covering it, the State secretary or president, the secretary or president
-- of a committee above it, or of another committee at the same level under
-- the same parent. Everyone in the organisation reads approved material.

create table public.mass_org_study_items (
  id uuid primary key default gen_random_uuid(),
  org_id text not null references public.mass_orgs (id),
  unit_id text not null references public.mass_org_units (id),
  section text not null default 'books' check (section in ('books', 'news', 'learning', 'history')),
  kind text not null default 'pdf' check (kind in ('pdf', 'link', 'video', 'photo', 'text', 'event', 'biography')),
  subtype text,
  title text not null check (char_length(btrim(title)) > 1),
  author text not null default '',
  description text not null default '',
  body text not null default '',
  source text not null default '',
  language text not null default 'ml',
  year integer,
  topics text[] not null default '{}',
  file_path text,
  file_name text,
  file_size integer,
  link_url text,
  photo_path text,
  page_count integer,
  read_minutes integer,
  event_date date,
  place text not null default '',
  meta jsonb not null default '{}',
  status text not null default 'pending' check (status in ('pending', 'approved', 'returned')),
  is_published boolean not null default true,
  submitted_by uuid references public.mass_org_people (id),
  created_by uuid references public.mass_org_people (id),
  reviewed_by uuid references public.mass_org_people (id),
  reviewed_at timestamptz,
  review_note text not null default '',
  featured_on date,
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  search_text text not null default '',
  search_key text not null default '',
  is_demo boolean not null default false
);
create index mass_org_study_items_org_idx on public.mass_org_study_items (org_id, status, published_at desc);

create table public.mass_org_study_pages (
  item_id uuid not null references public.mass_org_study_items (id) on delete cascade,
  page integer not null,
  body text not null default '',
  search_text text not null default '',
  search_key text not null default '',
  primary key (item_id, page)
);

create table public.mass_org_study_progress (
  person_id uuid not null references public.mass_org_people (id) on delete cascade,
  item_id uuid not null references public.mass_org_study_items (id) on delete cascade,
  page integer not null default 1,
  pages integer,
  finished boolean not null default false,
  updated_at timestamptz not null default now(),
  primary key (person_id, item_id)
);

create table public.mass_org_study_marks (
  id uuid primary key default gen_random_uuid(),
  person_id uuid not null references public.mass_org_people (id) on delete cascade,
  item_id uuid not null references public.mass_org_study_items (id) on delete cascade,
  page integer,
  quote text not null default '',
  note text not null default '',
  created_at timestamptz not null default now()
);
create index mass_org_study_marks_person_idx on public.mass_org_study_marks (person_id);

create table public.mass_org_study_admins (
  id uuid primary key default gen_random_uuid(),
  unit_id text not null references public.mass_org_units (id),
  person_id uuid not null references public.mass_org_people (id),
  given_by uuid references public.mass_org_people (id),
  given_at timestamptz not null default now(),
  ended_at timestamptz,
  ended_by uuid references public.mass_org_people (id),
  is_demo boolean not null default false
);
create unique index mass_org_study_admins_one on public.mass_org_study_admins (unit_id, person_id) where ended_at is null;

alter table public.mass_org_study_items enable row level security;
alter table public.mass_org_study_pages enable row level security;
alter table public.mass_org_study_progress enable row level security;
alter table public.mass_org_study_marks enable row level security;
alter table public.mass_org_study_admins enable row level security;

-- ---------------------------------------------------------------- helpers

-- Organisations I hold any role in.
create or replace function private.mo_my_org_ids() returns text[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct r.org_id), '{}') from public.mass_org_roles r
   where r.person_id = (select private.mo_my_person_id()) and r.ended_on is null
$$;

-- Committees where I am secretary or president.
create or replace function private.mo_my_lead_unit_ids() returns text[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct r.unit_id), '{}') from public.mass_org_roles r
   where r.person_id = (select private.mo_my_person_id()) and r.ended_on is null
     and r.role in ('secretary', 'president')
$$;

-- Study admin committees, plus the State committee for its secretary and
-- president (they cover the whole organisation, like the party State office).
create or replace function private.mo_study_admin_unit_ids() returns text[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct x), '{}') from (
    select a.unit_id x from public.mass_org_study_admins a
     where a.person_id = (select private.mo_my_person_id()) and a.ended_at is null
    union
    select u.id from public.mass_org_units u
     where u.id = any (private.mo_my_lead_unit_ids()) and u.level_key = 'state'
  ) s
$$;

create or replace function private.mo_study_admin_covers(p_unit text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.mass_org_units u
                  where u.id = p_unit and u.ancestors && private.mo_study_admin_unit_ids())
$$;

-- Committees I may add material for: secretary / president above unit
-- level, or study admin.
create or replace function private.mo_study_post_unit_ids() returns text[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct u.id), '{}') from public.mass_org_units u
   where (u.id = any (private.mo_my_lead_unit_ids()) and u.level_key <> 'unit')
      or u.id = any (private.mo_study_admin_unit_ids())
$$;

create or replace function private.mo_can_review_study(p_item uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.mass_org_study_items i
      join public.mass_org_units u on u.id = i.unit_id
     where i.id = p_item
       and i.submitted_by is distinct from (select private.mo_my_person_id())
       and (private.mo_study_admin_covers(i.unit_id)
            or exists (select 1 from public.mass_org_units s
                        where s.id = any (private.mo_my_lead_unit_ids())
                          and s.level_key <> 'unit' and s.id <> u.id and s.org_id = u.org_id
                          and (s.id = any (u.ancestors)
                               or (s.parent_id is not distinct from u.parent_id and s.level_key = u.level_key)))))
$$;

create or replace function private.mo_study_can_read(p_org text, p_status text, p_published boolean, p_submitted uuid, p_item uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select (p_status = 'approved' and p_published and p_org = any (private.mo_my_org_ids()))
      or p_submitted = (select private.mo_my_person_id())
      or private.mo_can_review_study(p_item)
$$;

revoke all on function private.mo_my_org_ids(), private.mo_my_lead_unit_ids(), private.mo_study_admin_unit_ids(),
  private.mo_study_admin_covers(text), private.mo_study_post_unit_ids(), private.mo_can_review_study(uuid),
  private.mo_study_can_read(text, text, boolean, uuid, uuid) from public;
grant execute on function private.mo_my_org_ids(), private.mo_study_admin_unit_ids(), private.mo_study_admin_covers(text),
  private.mo_study_post_unit_ids(), private.mo_can_review_study(uuid),
  private.mo_study_can_read(text, text, boolean, uuid, uuid), private.mo_my_person_id() to authenticated;

-- ---------------------------------------------------------------- rules

create policy "Organisation reads approved study material" on public.mass_org_study_items for select to authenticated
  using ((select private.mo_study_can_read(org_id, status, is_published, submitted_by, id)));
create policy "Secretaries and study admins add study material" on public.mass_org_study_items for insert to authenticated
  with check (unit_id = any ((select private.mo_study_post_unit_ids())::text[]));
create policy "Adders and study admins change study material" on public.mass_org_study_items for update to authenticated
  using (submitted_by = (select private.mo_my_person_id()) or (select private.mo_study_admin_covers(unit_id)))
  with check (submitted_by = (select private.mo_my_person_id()) or (select private.mo_study_admin_covers(unit_id)));
create policy "Adders and study admins remove study material" on public.mass_org_study_items for delete to authenticated
  using (submitted_by = (select private.mo_my_person_id()) or (select private.mo_study_admin_covers(unit_id)));

create policy "Pages of readable material" on public.mass_org_study_pages for select to authenticated
  using (exists (select 1 from public.mass_org_study_items i where i.id = item_id
                   and private.mo_study_can_read(i.org_id, i.status, i.is_published, i.submitted_by, i.id)));

create policy "Own reading place" on public.mass_org_study_progress for all to authenticated
  using (person_id = (select private.mo_my_person_id())) with check (person_id = (select private.mo_my_person_id()));
create policy "Own bookmarks and notes" on public.mass_org_study_marks for all to authenticated
  using (person_id = (select private.mo_my_person_id())) with check (person_id = (select private.mo_my_person_id()));

-- ---------------------------------------------------------------- triggers

create or replace function private.mo_study_item_before() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := private.mo_my_person_id();
  v_review boolean := coalesce(current_setting('study.review', true), '') = 'on';
  v_all text;
begin
  new.org_id := (select u.org_id from public.mass_org_units u where u.id = new.unit_id);
  v_all := concat_ws(' ', new.title, new.author, new.description, array_to_string(new.topics, ' '),
                     new.source, new.place, left(new.body, 4000));
  new.search_text := private.ml_norm(v_all);
  new.search_key := private.study_key(v_all);
  new.updated_at := now();
  if tg_op = 'INSERT' then
    if v_me is not null then
      new.submitted_by := v_me;
      new.created_by := v_me;
      new.status := 'pending';
      new.reviewed_by := null;
      new.reviewed_at := null;
      new.review_note := '';
      new.featured_on := null;
    end if;
    if new.published_at is null then new.published_at := now(); end if;
    return new;
  end if;
  if v_me is null or v_review then return new; end if;
  if new.unit_id is distinct from old.unit_id then
    raise exception 'The committee of an item cannot be changed.' using errcode = 'P0001';
  end if;
  if new.status is distinct from old.status or new.reviewed_by is distinct from old.reviewed_by
     or new.reviewed_at is distinct from old.reviewed_at or new.review_note is distinct from old.review_note
     or new.submitted_by is distinct from old.submitted_by or new.featured_on is distinct from old.featured_on then
    raise exception 'Only a reviewer can approve or return an item.' using errcode = 'P0001';
  end if;
  if not private.mo_study_admin_covers(old.unit_id) then
    if old.status = 'approved' then
      raise exception 'This is already approved. Ask a study admin to change it.' using errcode = 'P0001';
    end if;
    new.status := 'pending';
  end if;
  return new;
end $$;

create trigger mass_org_study_items_before before insert or update on public.mass_org_study_items
  for each row execute function private.mo_study_item_before();

create or replace function private.mo_study_page_before() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  new.search_text := private.ml_norm(new.body);
  new.search_key := private.study_key(new.body);
  return new;
end $$;

create trigger mass_org_study_pages_before before insert or update on public.mass_org_study_pages
  for each row execute function private.mo_study_page_before();

-- Reviewers are told when something waits; the person who added it is told
-- when it is approved or returned.
create or replace function private.mo_study_item_notice() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_unit public.mass_org_units;
  v_to uuid[];
  v_who text;
begin
  if new.submitted_by is null then return new; end if;
  select * into v_unit from public.mass_org_units where id = new.unit_id;
  if tg_op = 'INSERT' or (old.status <> 'pending' and new.status = 'pending') then
    select array_agg(distinct x) into v_to from (
      select r.person_id x from public.mass_org_roles r
       where r.ended_on is null and r.role in ('secretary', 'president') and r.unit_id = v_unit.parent_id
      union
      select a.person_id from public.mass_org_study_admins a
       where a.ended_at is null and a.unit_id = any (v_unit.ancestors)
    ) t where x <> new.submitted_by;
    if cardinality(v_to) > 0 then
      select full_name into v_who from public.mass_org_people where id = new.submitted_by;
      perform private.mo_push_people(v_to, 'Study · waiting for review',
        new.title || ' — ' || coalesce(v_who, v_unit.name),
        jsonb_build_object('type', 'mo_study_review', 'item_id', new.id, 'org_id', new.org_id));
    end if;
  end if;
  if tg_op = 'UPDATE' and new.status is distinct from old.status and new.status in ('approved', 'returned') then
    perform private.mo_push_people(array[new.submitted_by],
      case when new.status = 'approved' then 'Approved for the Study library' else 'Returned with a note' end,
      new.title || case when new.review_note <> '' then ' — ' || new.review_note else '' end,
      jsonb_build_object('type', 'mo_study', 'item_id', new.id, 'org_id', new.org_id));
  end if;
  return new;
end $$;

create trigger mass_org_study_items_notice after insert or update on public.mass_org_study_items
  for each row execute function private.mo_study_item_notice();

-- PDFs are read page by page (search inside books) by the study-extract
-- edge function, which handles both libraries.
create or replace function private.mo_study_extract_notice() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_url text; v_secret text;
begin
  if new.file_path is null or new.kind <> 'pdf' then return new; end if;
  if tg_op = 'UPDATE' and new.file_path is not distinct from old.file_path then return new; end if;
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'push_function_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'push_webhook_secret';
  if v_url is null or v_secret is null then return new; end if;
  perform net.http_post(
    url := replace(v_url, '/send-push', '/study-extract'),
    body := jsonb_build_object('item_id', new.id, 'scope', 'mass_org'),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', v_secret),
    timeout_milliseconds := 120000);
  return new;
exception when others then
  raise warning 'study extract not queued: %', sqlerrm;
  return new;
end $$;

create trigger mass_org_study_items_extract after insert or update on public.mass_org_study_items
  for each row execute function private.mo_study_extract_notice();

-- ---------------------------------------------------------------- functions

create or replace function public.mo_study_rights(p_org text) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'post_unit_ids', to_jsonb(coalesce((select array_agg(u.id) from public.mass_org_units u
                                         where u.id = any (private.mo_study_post_unit_ids()) and u.org_id = p_org), '{}')),
    'admin_unit_ids', to_jsonb(coalesce((select array_agg(u.id) from public.mass_org_units u
                                          where u.id = any (private.mo_study_admin_unit_ids()) and u.org_id = p_org), '{}')),
    'state_office', exists (select 1 from public.mass_org_units u
                             where u.id = any (private.mo_my_lead_unit_ids()) and u.level_key = 'state' and u.org_id = p_org),
    'review_count', (select count(*) from public.mass_org_study_items i
                      where i.org_id = p_org and i.status = 'pending' and private.mo_can_review_study(i.id)))
$$;

create or replace function public.mo_review_study_item(p_item uuid, p_approve boolean, p_note text default '') returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.mo_can_review_study(p_item) then
    raise exception 'You cannot review this item.' using errcode = 'P0001';
  end if;
  if not p_approve and length(trim(coalesce(p_note, ''))) = 0 then
    raise exception 'Write what needs fixing.' using errcode = 'P0001';
  end if;
  perform set_config('study.review', 'on', true);
  update public.mass_org_study_items
     set status = case when p_approve then 'approved' else 'returned' end,
         reviewed_by = private.mo_my_person_id(),
         reviewed_at = now(),
         review_note = left(trim(coalesce(p_note, '')), 1000),
         published_at = case when p_approve and status <> 'approved' then now() else published_at end
   where id = p_item;
  perform set_config('study.review', 'off', true);
end $$;

create or replace function public.mo_feature_study_item(p_item uuid, p_day date) returns void
language plpgsql security definer set search_path = '' as $$
declare v_unit text;
begin
  select unit_id into v_unit from public.mass_org_study_items where id = p_item and status = 'approved';
  if v_unit is null or not private.mo_study_admin_covers(v_unit) then
    raise exception 'Only a study admin can choose today''s reading.' using errcode = 'P0001';
  end if;
  perform set_config('study.review', 'on', true);
  update public.mass_org_study_items set featured_on = p_day where id = p_item;
  perform set_config('study.review', 'off', true);
end $$;

create or replace function public.mo_study_search(p_org text, p_query text, p_section text default null, p_limit integer default 60)
returns table (item_id uuid, in_title boolean, page_hits integer, snippets jsonb)
language plpgsql stable security definer set search_path = '' as $$
declare
  q_norm text := private.ml_norm(trim(coalesce(p_query, '')));
  words text[];
  keys text[];
  first_word text;
begin
  if length(q_norm) < 2 or not (p_org = any (private.mo_my_org_ids())) then return; end if;
  select array_agg(w), array_agg(private.study_key(w)) into words, keys
    from (select distinct w from regexp_split_to_table(q_norm, '\s+') w where length(w) >= 2) x;
  if words is null then return; end if;
  first_word := (select w from regexp_split_to_table(q_norm, '\s+') w where length(w) >= 2 order by length(w) desc limit 1);
  return query
  with hits as (
    select i.id,
           (i.search_text like '%' || q_norm || '%'
            or not exists (select 1 from unnest(words, keys) as k(w, kk)
                            where not (i.search_text like '%' || k.w || '%'
                                       or (length(k.kk) >= 3 and i.search_key like '%' || k.kk || '%')))) as t
      from public.mass_org_study_items i
     where i.org_id = p_org and i.status = 'approved' and i.is_published
       and (p_section is null or i.section = p_section)
  ), pages as (
    select p.item_id, p.page, p.body,
           greatest(position(q_norm in p.search_text), position(first_word in p.search_text)) as pos
      from public.mass_org_study_pages p
      join public.mass_org_study_items i on i.id = p.item_id
     where i.org_id = p_org and i.status = 'approved' and i.is_published
       and (p_section is null or i.section = p_section)
       and not exists (select 1 from unnest(words, keys) as k(w, kk)
                        where not (p.search_text like '%' || k.w || '%'
                                   or (length(k.kk) >= 3 and p.search_key like '%' || k.kk || '%')))
  ), page_sum as (
    select pg.item_id, count(*)::int n,
           jsonb_agg(jsonb_build_object('page', pg.page,
             'text', case when pg.pos > 0 then substr(pg.body, greatest(1, pg.pos - 60), 180) else left(pg.body, 160) end)
             order by pg.page) as s
      from pages pg group by pg.item_id
  )
  select h.id, h.t, coalesce(ps.n, 0),
         coalesce((select jsonb_agg(e) from (select e from jsonb_array_elements(ps.s) e limit 4) x), '[]'::jsonb)
    from hits h left join page_sum ps on ps.item_id = h.id
   where h.t or ps.n > 0
   order by h.t desc, coalesce(ps.n, 0) desc
   limit p_limit;
end $$;

-- Study admins: named by the secretary or president of the committee or any
-- committee above it, or by a study admin who covers it.
create or replace function public.mo_study_admins(p_org text)
returns table (id uuid, unit_id text, unit_name text, person_id uuid, full_name text, given_at timestamptz, given_by_name text, can_end boolean)
language sql stable security definer set search_path = '' as $$
  select a.id, a.unit_id, u.name, a.person_id, pe.full_name, a.given_at, g.full_name,
         u.ancestors && private.mo_my_lead_unit_ids() or private.mo_study_admin_covers(u.id) or a.person_id = private.mo_my_person_id()
    from public.mass_org_study_admins a
    join public.mass_org_units u on u.id = a.unit_id
    join public.mass_org_people pe on pe.id = a.person_id
    left join public.mass_org_people g on g.id = a.given_by
   where a.ended_at is null and u.org_id = p_org and p_org = any (private.mo_my_org_ids())
   order by array_length(u.ancestors, 1), u.name, pe.full_name
$$;

create or replace function public.mo_set_study_admin(p_unit text, p_person uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_unit public.mass_org_units;
  v_id uuid;
begin
  select * into v_unit from public.mass_org_units where id = p_unit;
  if v_unit.id is null or v_unit.level_key = 'unit'
     or not (v_unit.ancestors && private.mo_my_lead_unit_ids() or private.mo_study_admin_covers(p_unit)) then
    raise exception 'Only a secretary, president or study admin of this committee or a committee above can name a study admin here.' using errcode = 'P0001';
  end if;
  if not exists (select 1 from private.mo_tree_people(p_unit) t where t.person_id = p_person) then
    raise exception 'A study admin must be in this committee or below it.' using errcode = 'P0001';
  end if;
  insert into public.mass_org_study_admins (unit_id, person_id, given_by)
  values (p_unit, p_person, private.mo_my_person_id())
  on conflict (unit_id, person_id) where ended_at is null do nothing
  returning id into v_id;
  if v_id is not null then
    perform private.mo_push_people(array[p_person], 'You are a study admin',
      'You can add and approve material in the Study library for ' || v_unit.name || '.',
      jsonb_build_object('type', 'mo_study', 'org_id', v_unit.org_id));
  end if;
  return v_id;
end $$;

create or replace function public.mo_end_study_admin(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v public.mass_org_study_admins; v_unit public.mass_org_units;
begin
  select * into v from public.mass_org_study_admins where id = p_id and ended_at is null;
  if v.id is null then return; end if;
  select * into v_unit from public.mass_org_units where id = v.unit_id;
  if v.person_id <> private.mo_my_person_id()
     and not (v_unit.ancestors && private.mo_my_lead_unit_ids() or private.mo_study_admin_covers(v_unit.id)) then
    raise exception 'Only a secretary, president or study admin above can remove a study admin.' using errcode = 'P0001';
  end if;
  update public.mass_org_study_admins set ended_at = now(), ended_by = private.mo_my_person_id() where id = p_id;
end $$;

revoke all on function public.mo_study_rights(text), public.mo_review_study_item(uuid, boolean, text),
  public.mo_feature_study_item(uuid, date), public.mo_study_search(text, text, text, integer),
  public.mo_study_admins(text), public.mo_set_study_admin(text, uuid), public.mo_end_study_admin(uuid) from public, anon;
grant execute on function public.mo_study_rights(text), public.mo_review_study_item(uuid, boolean, text),
  public.mo_feature_study_item(uuid, date), public.mo_study_search(text, text, text, integer),
  public.mo_study_admins(text), public.mo_set_study_admin(text, uuid), public.mo_end_study_admin(uuid) to authenticated;

-- ---------------------------------------------------------------- files

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('mass-org-study', 'mass-org-study', false, 26214400, array['application/pdf', 'image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

-- Path: <committee id>/<id>/<file name>.
create policy "DYFI / SFI study: add files" on storage.objects for insert to authenticated
  with check (bucket_id = 'mass-org-study' and (storage.foldername(name))[1] = any (private.mo_study_post_unit_ids()));
create policy "DYFI / SFI study: open files" on storage.objects for select to authenticated
  using (bucket_id = 'mass-org-study' and exists (
           select 1 from public.mass_org_units u
            where u.id = (storage.foldername(name))[1] and u.org_id = any (private.mo_my_org_ids())));
create policy "DYFI / SFI study: remove files" on storage.objects for delete to authenticated
  using (bucket_id = 'mass-org-study' and ((storage.foldername(name))[1] = any (private.mo_study_post_unit_ids())
         or private.mo_study_admin_covers((storage.foldername(name))[1])));

grant select, insert, update, delete on public.mass_org_study_items to authenticated;
grant select on public.mass_org_study_pages to authenticated;
grant select, insert, update, delete on public.mass_org_study_progress to authenticated;
grant select, insert, update, delete on public.mass_org_study_marks to authenticated;
