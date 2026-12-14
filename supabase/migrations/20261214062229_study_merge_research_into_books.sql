-- 14 Dec 2026: "Research & Articles" is merged into "Books & Documents".
-- Reports, studies and articles keep their kind (subtype), so members can
-- still filter for them inside the one shelf.
select set_config('study.review', 'on', true);
update public.study_items set section = 'books' where section = 'research';

alter table public.study_items drop constraint study_items_section_ok;
alter table public.study_items add constraint study_items_section_ok
  check (section = any (array['books', 'news', 'learning', 'history']));
