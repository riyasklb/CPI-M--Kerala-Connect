-- Visitors (anon) cannot run the private helper functions, so reading is
-- split: visitors get published items only; signed-in users also see their
-- own committee's hidden items.

drop policy "Anyone reads published news" on public.news_posts;
drop policy "Anyone reads published programmes" on public.public_events;
drop policy "Anyone reads published photos" on public.gallery_photos;

create policy "Visitors read published news" on public.news_posts
  for select to anon using (is_published);
create policy "Members read published and own news" on public.news_posts
  for select to authenticated
  using (is_published or unit_id = any ((select private.my_secretary_unit_ids())::text[]));

create policy "Visitors read published programmes" on public.public_events
  for select to anon using (is_published);
create policy "Members read published and own programmes" on public.public_events
  for select to authenticated
  using (is_published or unit_id = any ((select private.my_secretary_unit_ids())::text[]));

create policy "Visitors read published photos" on public.gallery_photos
  for select to anon using (is_published);
create policy "Members read published and own photos" on public.gallery_photos
  for select to authenticated
  using (is_published or unit_id = any ((select private.my_secretary_unit_ids())::text[]));
