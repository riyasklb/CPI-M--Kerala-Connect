-- The before-insert trigger records who added an item; the column default
-- called a function the server's news job may not run.
alter table public.study_items alter column created_by drop default;
