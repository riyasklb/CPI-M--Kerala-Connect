-- Index short items (history, biographies, notes) before long reports, and
-- run the indexer every 2 minutes while there is a backlog (it exits at once
-- when there is nothing to do).
create or replace function public.study_ai_todo(p_limit int default 10)
returns setof public.study_items
language sql stable security definer set search_path = '' as $$
  select * from public.study_items
  where status = 'approved' and is_published and ai_indexed_at is null
  order by coalesce(page_count, 0), created_at
  limit p_limit
$$;
revoke all on function public.study_ai_todo(int) from public, anon, authenticated;
grant execute on function public.study_ai_todo(int) to service_role;

select cron.unschedule(jobid) from cron.job where jobname = 'study-embed';
select cron.schedule('study-embed', '*/2 * * * *', $$select private.run_study_embed()$$);
