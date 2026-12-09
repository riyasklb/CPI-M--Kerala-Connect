-- Posters & videos for members to share on WhatsApp, Facebook and
-- Instagram. A secretary posts for the committee they run; every signed-in
-- member sees what is published. Posters live in the public-media bucket
-- (under the committee's folder, same upload rule as news photos); videos
-- are links (YouTube, Facebook, ...) with an optional cover picture.

create table public.share_items (
  id uuid primary key default gen_random_uuid(),
  unit_id text not null references public.units (id) on delete cascade,
  kind text not null check (kind in ('poster', 'video')),
  title text not null check (length(trim(title)) > 0),
  -- The text that goes with it when shared (hashtags, message).
  caption text not null default '',
  image_path text,
  video_url text check (video_url is null or video_url ~ '^https://'),
  is_published boolean not null default true,
  created_by uuid references public.members (id) on delete set null
    default private.my_member_id(),
  created_at timestamptz not null default now(),
  constraint share_items_has_content check (
    (kind = 'poster' and image_path is not null)
    or (kind = 'video' and video_url is not null)
  )
);

create index share_items_feed_idx on public.share_items (created_at desc) where is_published;
create index share_items_unit_id_idx on public.share_items (unit_id);
create index share_items_created_by_idx on public.share_items (created_by);

alter table public.share_items enable row level security;

create policy "Members see published share items" on public.share_items
  for select to authenticated
  using (
    is_published
    or unit_id = any ((select private.my_secretary_unit_ids())::text[])
  );
create policy "Secretaries add share items" on public.share_items
  for insert to authenticated
  with check (unit_id = any ((select private.my_secretary_unit_ids())::text[]));
create policy "Secretaries edit share items" on public.share_items
  for update to authenticated
  using (unit_id = any ((select private.my_secretary_unit_ids())::text[]))
  with check (unit_id = any ((select private.my_secretary_unit_ids())::text[]));
create policy "Secretaries remove share items" on public.share_items
  for delete to authenticated
  using (unit_id = any ((select private.my_secretary_unit_ids())::text[]));

grant select, insert, update, delete on public.share_items to authenticated;
