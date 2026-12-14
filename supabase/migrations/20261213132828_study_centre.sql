-- Party Study Centre (concept note, phase 1): five sections, add → approve
-- by someone else, study admins, history with sources, news sources,
-- reading progress, bookmarks and notes, and Manglish search.

-- ------------------------------------------------------------ helpers

-- Manglish-friendly search key: Malayalam and English both become a
-- consonant skeleton ("ഭൂപരിഷ്കരണം" and "bhooparishkaranam" → "bprskrnm").
create or replace function private.study_key(t text)
returns text
language sql
immutable parallel safe
set search_path = ''
as $$
  select regexp_replace(replace(private.lat_skel(private.ml_latin(coalesce(t, ''))), 'h', ''), '([a-z])\1+', '\1', 'g')
$$;

create or replace function private.level_rank(l public.org_level)
returns int
language sql
immutable
set search_path = ''
as $$
  select case l when 'state' then 1 when 'district' then 2 when 'area' then 3 when 'local' then 4 else 5 end
$$;

-- ------------------------------------------------------------ study admins

create table if not exists public.study_admins (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references public.members(id) on delete cascade,
  -- The admin acts for this committee and everything below it.
  unit_id text not null references public.units(id) on delete cascade,
  granted_by uuid references public.members(id) on delete set null,
  created_at timestamptz not null default now(),
  revoked_at timestamptz,
  revoked_by uuid references public.members(id) on delete set null
);
create unique index if not exists study_admins_active on public.study_admins (member_id, unit_id) where revoked_at is null;
create index if not exists study_admins_member on public.study_admins (member_id) where revoked_at is null;
alter table public.study_admins enable row level security;

-- Units the signed-in member is a study admin for (scope roots).
create or replace function private.my_study_admin_unit_ids()
returns text[]
language sql
stable security definer
set search_path = ''
as $$
  select coalesce(array_agg(a.unit_id), '{}')
  from public.study_admins a
  where a.member_id = (select private.my_member_id()) and a.revoked_at is null
$$;

-- Committees the member may add study material for: their own committees
-- from local level up (as secretary), and the committees they are a study
-- admin for.
create or replace function private.study_post_unit_ids()
returns text[]
language sql
stable security definer
set search_path = ''
as $$
  select coalesce(array_agg(distinct u.id), '{}')
  from public.units u
  where (u.id = any (private.my_secretary_unit_ids()) and u.level <> 'branch')
     or u.id = any (private.my_study_admin_unit_ids())
$$;

-- Does the signed-in member's study-admin scope (or State office) cover a unit?
create or replace function private.study_admin_covers(p_unit text)
returns boolean
language sql
stable security definer
set search_path = ''
as $$
  select private.is_state_office()
      or exists (select 1 from public.units u
                 where u.id = p_unit and u.ancestors && private.my_study_admin_unit_ids())
$$;

-- May the signed-in member appoint or remove study admins for a unit?
-- Its secretary or any secretary above it, or a study admin covering it.
create or replace function private.can_manage_study_admins(p_unit text)
returns boolean
language sql
stable security definer
set search_path = ''
as $$
  select p_unit = any (private.managed_unit_ids()) or private.study_admin_covers(p_unit)
$$;

create policy "Members see study admins" on public.study_admins
  for select to authenticated using (true);

-- ------------------------------------------------------------ study items

alter table public.study_items drop constraint if exists study_items_section_check;
alter table public.study_items drop constraint if exists study_items_check;
alter table public.study_items drop constraint if exists study_items_file_path_link_url_check;
do $$
declare c record;
begin
  for c in select conname from pg_constraint
           where conrelid = 'public.study_items'::regclass and contype = 'c'
             and (pg_get_constraintdef(oid) like '%section%' or pg_get_constraintdef(oid) like '%file_path IS NOT NULL%')
  loop
    execute format('alter table public.study_items drop constraint %I', c.conname);
  end loop;
end $$;

alter table public.study_items
  add column if not exists kind text not null default 'pdf',
  add column if not exists subtype text,
  add column if not exists language text not null default 'ml',
  add column if not exists year int,
  add column if not exists topics text[] not null default '{}',
  add column if not exists source text not null default '',
  add column if not exists body text not null default '',
  add column if not exists status text not null default 'pending',
  add column if not exists submitted_by uuid references public.members(id) on delete set null,
  add column if not exists reviewed_by uuid references public.members(id) on delete set null,
  add column if not exists reviewed_at timestamptz,
  add column if not exists review_note text not null default '',
  add column if not exists page_count int,
  add column if not exists read_minutes int,
  add column if not exists photo_path text,
  add column if not exists event_date date,
  add column if not exists place text not null default '',
  add column if not exists meta jsonb not null default '{}',
  add column if not exists featured_on date,
  add column if not exists published_at timestamptz,
  add column if not exists news_source_id uuid,
  add column if not exists external_id text,
  add column if not exists updated_at timestamptz not null default now(),
  add column if not exists search_key text not null default '',
  add column if not exists search_text text not null default '';

alter table public.study_items
  add constraint study_items_section_ok check (section in ('books', 'news', 'research', 'learning', 'history')),
  add constraint study_items_kind_ok check (kind in ('pdf', 'link', 'video', 'photo', 'text', 'event', 'biography')),
  add constraint study_items_status_ok check (status in ('pending', 'approved', 'returned')),
  add constraint study_items_language_ok check (language in ('ml', 'en', 'other')),
  -- Nothing goes into History without a source.
  add constraint study_items_history_source check (section <> 'history' or length(trim(source)) > 0),
  add constraint study_items_body_len check (length(body) <= 20000),
  add constraint study_items_note_len check (length(review_note) <= 1000);

create unique index if not exists study_items_external on public.study_items (news_source_id, external_id)
  where external_id is not null;
create index if not exists study_items_section on public.study_items (section, status, published_at desc);
create index if not exists study_items_year on public.study_items (year) where section = 'history';

-- Before every write: who added it, the search keys, and the review rules.
create or replace function private.study_item_before()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := private.my_member_id();
  v_review boolean := coalesce(current_setting('study.review', true), '') = 'on';
  v_all text;
begin
  v_all := concat_ws(' ', new.title, new.author, new.description, array_to_string(new.topics, ' '),
                     new.source, new.place, left(new.body, 4000));
  new.search_text := private.ml_norm(v_all);
  new.search_key := private.study_key(v_all);
  new.updated_at := now();

  if tg_op = 'INSERT' then
    if v_me is not null then
      -- Added in the app: waits for someone else to approve it.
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

  if v_me is null or v_review then
    return new;  -- server jobs and the review function
  end if;

  if new.status is distinct from old.status or new.reviewed_by is distinct from old.reviewed_by
     or new.reviewed_at is distinct from old.reviewed_at or new.review_note is distinct from old.review_note
     or new.submitted_by is distinct from old.submitted_by or new.featured_on is distinct from old.featured_on then
    raise exception 'Only a reviewer can approve or return an item.' using errcode = 'P0001';
  end if;

  -- The person who added it may change it while it waits or was returned;
  -- a change sends it back for approval. Study admins may edit anything.
  if not private.study_admin_covers(old.unit_id) then
    if old.status = 'approved' then
      raise exception 'This is already approved. Ask a study admin to change it.' using errcode = 'P0001';
    end if;
    new.status := 'pending';
  end if;
  return new;
end $$;

drop trigger if exists study_items_before on public.study_items;
create trigger study_items_before before insert or update on public.study_items
  for each row execute function private.study_item_before();

-- May the signed-in member approve or return this item? Never the person
-- who added it. Study admins covering it, the State office, or a secretary
-- of a committee above it or of a committee at the same level under the
-- same parent.
create or replace function private.can_review_study(p_item uuid)
returns boolean
language sql
stable security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.study_items i
    join public.units u on u.id = i.unit_id
    where i.id = p_item
      and i.submitted_by is distinct from (select private.my_member_id())
      and (
        private.study_admin_covers(i.unit_id)
        or exists (
          select 1 from public.units s
          where s.id = any (private.my_secretary_unit_ids())
            and s.level <> 'branch'
            and s.id <> u.id
            and (s.id = any (u.ancestors)
                 or (s.parent_id is not distinct from u.parent_id and s.level = u.level))
        )
      )
  )
$$;

-- Old policies (State and District only) out; new ones in.
drop policy if exists "Members read the study library" on public.study_items;
drop policy if exists "State and District add study items" on public.study_items;
drop policy if exists "State and District edit study items" on public.study_items;
drop policy if exists "State and District remove study items" on public.study_items;

create policy "Members read approved study material" on public.study_items
  for select to authenticated using (
    (status = 'approved' and is_published)
    or submitted_by = (select private.my_member_id())
    or (select private.can_review_study(id))
  );

create policy "Secretaries and study admins add study material" on public.study_items
  for insert to authenticated with check (
    unit_id = any ((select private.study_post_unit_ids())::text[])
  );

create policy "Adders and study admins change study material" on public.study_items
  for update to authenticated
  using (submitted_by = (select private.my_member_id()) or (select private.study_admin_covers(unit_id)))
  with check (submitted_by = (select private.my_member_id()) or (select private.study_admin_covers(unit_id)));

create policy "Adders and study admins remove study material" on public.study_items
  for delete to authenticated
  using (submitted_by = (select private.my_member_id()) or (select private.study_admin_covers(unit_id)));

-- Storage: the same people upload into their committee's folder.
drop policy if exists "State and District upload study files" on storage.objects;
drop policy if exists "State and District remove study files" on storage.objects;
create policy "Study posters upload study files" on storage.objects
  for insert to authenticated with check (
    bucket_id = 'study-files'
    and (storage.foldername(name))[1] = any ((select private.study_post_unit_ids())::text[])
  );
create policy "Study posters remove study files" on storage.objects
  for delete to authenticated using (
    bucket_id = 'study-files'
    and ((storage.foldername(name))[1] = any ((select private.study_post_unit_ids())::text[])
         or (select private.study_admin_covers((storage.foldername(name))[1])))
  );

-- Tell the reviewers when something new is waiting.
create or replace function private.study_item_notice()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_to uuid[];
  v_unit public.units;
  v_who text;
begin
  if new.submitted_by is null then return new; end if;
  select * into v_unit from public.units where id = new.unit_id;
  if tg_op = 'INSERT' or (old.status <> 'pending' and new.status = 'pending') then
    -- The secretary of the committee directly above, and study admins covering it.
    v_to := array(
      select distinct x from (
        select s.member_id x from public.seats s
        where s.unit_id = v_unit.parent_id and s.role = 'secretary'
        union
        select a.member_id from public.study_admins a
        where a.revoked_at is null and a.unit_id = any (v_unit.ancestors)
      ) t where x <> new.submitted_by);
    if cardinality(v_to) > 0 then
      select full_name into v_who from public.members where id = new.submitted_by;
      perform private.notify_push(jsonb_build_object(
        'type', 'direct', 'member_ids', to_jsonb(v_to),
        'title', 'Study Centre · waiting for review',
        'body', new.title || ' — ' || coalesce(v_who, v_unit.name),
        'data', jsonb_build_object('type', 'study_review', 'item_id', new.id)));
    end if;
  elsif new.status is distinct from old.status and new.status in ('approved', 'returned') then
    null;
  end if;
  if tg_op = 'UPDATE' and new.status is distinct from old.status and new.status in ('approved', 'returned') then
    perform private.notify_push(jsonb_build_object(
      'type', 'direct', 'member_ids', jsonb_build_array(new.submitted_by),
      'title', case when new.status = 'approved' then 'Approved for the Study Centre' else 'Returned with a note' end,
      'body', new.title || case when new.review_note <> '' then ' — ' || new.review_note else '' end,
      'data', jsonb_build_object('type', 'study', 'item_id', new.id)));
  end if;
  return new;
end $$;

drop trigger if exists study_items_notice on public.study_items;
create trigger study_items_notice after insert or update on public.study_items
  for each row execute function private.study_item_notice();

-- Approve or return (with a note).
create or replace function public.review_study_item(p_item uuid, p_approve boolean, p_note text default '')
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not private.can_review_study(p_item) then
    raise exception 'You cannot review this item.' using errcode = 'P0001';
  end if;
  if not p_approve and length(trim(coalesce(p_note, ''))) = 0 then
    raise exception 'Write what needs fixing.' using errcode = 'P0001';
  end if;
  perform set_config('study.review', 'on', true);
  update public.study_items
     set status = case when p_approve then 'approved' else 'returned' end,
         reviewed_by = private.my_member_id(),
         reviewed_at = now(),
         review_note = left(trim(coalesce(p_note, '')), 1000),
         published_at = case when p_approve and status <> 'approved' then now() else published_at end
   where id = p_item;
  perform set_config('study.review', 'off', true);
end $$;

-- Study admins pick "Today's reading".
create or replace function public.feature_study_item(p_item uuid, p_day date)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_unit text;
begin
  select unit_id into v_unit from public.study_items where id = p_item and status = 'approved';
  if v_unit is null or not private.study_admin_covers(v_unit) then
    raise exception 'Only a study admin can choose today''s reading.' using errcode = 'P0001';
  end if;
  perform set_config('study.review', 'on', true);
  update public.study_items set featured_on = p_day where id = p_item;
  perform set_config('study.review', 'off', true);
end $$;

-- What may the signed-in member do in the Study Centre?
create or replace function public.my_study_rights()
returns jsonb
language sql
stable security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'post_unit_ids', to_jsonb(private.study_post_unit_ids()),
    'admin_unit_ids', to_jsonb(private.my_study_admin_unit_ids()),
    'state_office', private.is_state_office(),
    'manage_unit_ids', to_jsonb(private.managed_unit_ids() || private.my_study_admin_unit_ids()),
    'review_count', (select count(*) from public.study_items i
                     where i.status = 'pending' and private.can_review_study(i.id))
  )
$$;

-- ------------------------------------------------------------ admins: appoint / remove

create or replace function public.appoint_study_admin(p_member uuid, p_unit text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare v_id uuid;
begin
  if not private.can_manage_study_admins(p_unit) then
    raise exception 'You can appoint study admins only for your own committee or those below it.' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.members where id = p_member and status = 'active') then
    raise exception 'That member was not found.' using errcode = 'P0001';
  end if;
  select id into v_id from public.study_admins where member_id = p_member and unit_id = p_unit and revoked_at is null;
  if v_id is not null then return v_id; end if;
  insert into public.study_admins (member_id, unit_id, granted_by)
  values (p_member, p_unit, private.my_member_id()) returning id into v_id;
  perform private.notify_push(jsonb_build_object(
    'type', 'direct', 'member_ids', jsonb_build_array(p_member),
    'title', 'You are now a Study Centre admin',
    'body', (select name from public.units where id = p_unit),
    'data', jsonb_build_object('type', 'study_admin')));
  return v_id;
end $$;

create or replace function public.remove_study_admin(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_unit text;
begin
  select unit_id into v_unit from public.study_admins where id = p_id and revoked_at is null;
  if v_unit is null or not private.can_manage_study_admins(v_unit) then
    raise exception 'You cannot remove this study admin.' using errcode = 'P0001';
  end if;
  update public.study_admins set revoked_at = now(), revoked_by = private.my_member_id() where id = p_id;
end $$;

-- ------------------------------------------------------------ news sources

create table if not exists public.news_sources (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  kind text not null check (kind in ('daily', 'weekly', 'website', 'youtube')),
  feed_url text not null check (feed_url ~ '^https://'),
  site_url text,
  active boolean not null default true,
  last_fetched_at timestamptz,
  last_error text,
  created_by uuid references public.members(id) on delete set null,
  created_at timestamptz not null default now()
);
alter table public.news_sources enable row level security;
alter table public.study_items
  add constraint study_items_news_source_fk foreign key (news_source_id) references public.news_sources(id) on delete set null;

create policy "Members see news sources" on public.news_sources for select to authenticated using (true);
-- Choosing news sources is for State-level study admins and the State office.
create policy "State study admins manage news sources" on public.news_sources for all to authenticated
  using ((select private.is_state_office())
         or exists (select 1 from public.units u where u.parent_id is null
                    and u.id = any ((select private.my_study_admin_unit_ids())::text[])))
  with check ((select private.is_state_office())
         or exists (select 1 from public.units u where u.parent_id is null
                    and u.id = any ((select private.my_study_admin_unit_ids())::text[])));

-- ------------------------------------------------------------ reading progress, bookmarks, notes

create table if not exists public.study_progress (
  member_id uuid not null references public.members(id) on delete cascade,
  item_id uuid not null references public.study_items(id) on delete cascade,
  page int not null default 1,
  pages int,
  finished boolean not null default false,
  updated_at timestamptz not null default now(),
  primary key (member_id, item_id)
);
alter table public.study_progress enable row level security;
create policy "Members keep their own reading place" on public.study_progress for all to authenticated
  using (member_id = (select private.my_member_id()))
  with check (member_id = (select private.my_member_id()));

create table if not exists public.study_marks (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references public.members(id) on delete cascade,
  item_id uuid not null references public.study_items(id) on delete cascade,
  page int,
  quote text not null default '' check (length(quote) <= 2000),
  note text not null default '' check (length(note) <= 4000),
  created_at timestamptz not null default now()
);
create index if not exists study_marks_member on public.study_marks (member_id, created_at desc);
alter table public.study_marks enable row level security;
create policy "Members keep their own bookmarks and notes" on public.study_marks for all to authenticated
  using (member_id = (select private.my_member_id()))
  with check (member_id = (select private.my_member_id()));

-- ------------------------------------------------------------ text inside PDFs (search inside books)

create table if not exists public.study_pages (
  item_id uuid not null references public.study_items(id) on delete cascade,
  page int not null,
  body text not null,
  search_key text not null default '',
  search_text text not null default '',
  primary key (item_id, page)
);
alter table public.study_pages enable row level security;
create policy "Members read pages of approved material" on public.study_pages for select to authenticated
  using (exists (select 1 from public.study_items i where i.id = item_id
                 and ((i.status = 'approved' and i.is_published) or i.submitted_by = (select private.my_member_id()))));

create or replace function private.study_page_before()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.search_text := private.ml_norm(new.body);
  new.search_key := private.study_key(new.body);
  return new;
end $$;
drop trigger if exists study_pages_before on public.study_pages;
create trigger study_pages_before before insert or update on public.study_pages
  for each row execute function private.study_page_before();

-- ------------------------------------------------------------ search

-- One search over all sections: titles, authors, topics and sources, and
-- the text inside PDFs, in Malayalam, English or Manglish. Returns the
-- matching items with how many pages matched and the first few snippets.
create or replace function public.study_search(p_query text, p_section text default null, p_limit int default 60)
returns table (item_id uuid, in_title boolean, page_hits int, snippets jsonb)
language plpgsql
stable security invoker
set search_path = ''
as $$
declare
  q_norm text := private.ml_norm(trim(coalesce(p_query, '')));
  q_key text := private.study_key(trim(coalesce(p_query, '')));
begin
  if length(q_norm) < 2 then return; end if;
  return query
  with hits as (
    select i.id,
           (i.search_text like '%' || q_norm || '%' or (length(q_key) >= 3 and i.search_key like '%' || q_key || '%')) as t
    from public.study_items i
    where i.status = 'approved' and i.is_published
      and (p_section is null or i.section = p_section)
  ), pages as (
    select p.item_id, p.page, p.body,
           position(q_norm in p.search_text) as pos
    from public.study_pages p
    join public.study_items i on i.id = p.item_id
    where i.status = 'approved' and i.is_published
      and (p_section is null or i.section = p_section)
      and (p.search_text like '%' || q_norm || '%' or (length(q_key) >= 3 and p.search_key like '%' || q_key || '%'))
  ), page_sum as (
    select pg.item_id, count(*)::int n,
           jsonb_agg(jsonb_build_object('page', pg.page,
             'text', case when pg.pos > 0 then substr(pg.body, greatest(1, pg.pos - 60), 180)
                          else left(pg.body, 160) end) order by pg.page) filter (where true) as s
    from pages pg group by pg.item_id
  )
  select h.id, h.t, coalesce(ps.n, 0),
         coalesce((select jsonb_agg(e) from (select e from jsonb_array_elements(ps.s) e limit 4) x), '[]'::jsonb)
  from hits h
  left join page_sum ps on ps.item_id = h.id
  where h.t or ps.n > 0
  order by h.t desc, coalesce(ps.n, 0) desc
  limit p_limit;
end $$;

grant execute on function public.study_search(text, text, int) to authenticated;
grant execute on function public.review_study_item(uuid, boolean, text) to authenticated;
grant execute on function public.feature_study_item(uuid, date) to authenticated;
grant execute on function public.my_study_rights() to authenticated;
grant execute on function public.appoint_study_admin(uuid, text) to authenticated;
grant execute on function public.remove_study_admin(uuid) to authenticated;
