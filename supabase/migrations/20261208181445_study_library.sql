-- Party study library for members: party class notes, documents, books and
-- periodicals, as PDFs (private bucket "study-files") or links. The State
-- and District committees add them (their secretaries); every signed-in
-- member reads what is published. Nothing here is visible to the public.

-- True when the caller is secretary of this unit and it is the State or a
-- District committee.
create function private.can_post_study(p_unit_id text) returns boolean
language sql stable security definer set search_path = '' as $$
  select p_unit_id = any (private.my_secretary_unit_ids())
     and exists (select 1 from public.units u
                 where u.id = p_unit_id and u.level in ('state', 'district'))
$$;
revoke all on function private.can_post_study(text) from public;
grant execute on function private.can_post_study(text) to authenticated;

create table public.study_items (
  id uuid primary key default gen_random_uuid(),
  unit_id text not null references public.units (id) on delete cascade,
  section text not null default 'document'
    check (section in ('class', 'document', 'book', 'periodical')),
  title text not null check (length(trim(title)) > 0),
  author text not null default '',
  description text not null default '' check (length(description) <= 2000),
  -- A PDF in the study-files bucket, under the committee's folder.
  file_path text,
  file_name text,
  file_size int,
  link_url text check (link_url is null or link_url ~ '^https://'),
  is_published boolean not null default true,
  created_by uuid references public.members (id) on delete set null
    default private.my_member_id(),
  created_at timestamptz not null default now(),
  constraint study_items_has_content check (file_path is not null or link_url is not null)
);

create index study_items_feed_idx on public.study_items (created_at desc) where is_published;
create index study_items_unit_id_idx on public.study_items (unit_id);
create index study_items_created_by_idx on public.study_items (created_by);

alter table public.study_items enable row level security;

create policy "Members read the study library" on public.study_items
  for select to authenticated
  using (is_published or (select private.can_post_study(unit_id)));
create policy "State and District add study items" on public.study_items
  for insert to authenticated
  with check ((select private.can_post_study(unit_id)));
create policy "State and District edit study items" on public.study_items
  for update to authenticated
  using ((select private.can_post_study(unit_id)))
  with check ((select private.can_post_study(unit_id)));
create policy "State and District remove study items" on public.study_items
  for delete to authenticated
  using ((select private.can_post_study(unit_id)));

grant select, insert, update, delete on public.study_items to authenticated;

-- ------------------------------------------------------------ PDF storage
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('study-files', 'study-files', false, 26214400, array['application/pdf'])
on conflict (id) do update
  set public = false, file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

create policy "Members open study files" on storage.objects
  for select to authenticated
  using (bucket_id = 'study-files');
create policy "State and District upload study files" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'study-files'
              and (select private.can_post_study((storage.foldername(name))[1])));
create policy "State and District remove study files" on storage.objects
  for delete to authenticated
  using (bucket_id = 'study-files'
         and (select private.can_post_study((storage.foldername(name))[1])));
