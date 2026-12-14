-- A plain unique index so the news fetcher's upsert can skip items it has already added.
drop index if exists public.study_items_external;
create unique index study_items_external on public.study_items (news_source_id, external_id);

-- The party's YouTube channel (@CPIMKeralam). Deshabhimani, Chintha and the
-- party website have no public feed yet: admins add their links by hand.
insert into public.news_sources (name, kind, feed_url, site_url)
select 'CPIM Keralam (YouTube)', 'youtube',
       'https://www.youtube.com/feeds/videos.xml?channel_id=UC0r6rOR7ZjSY8ATlwrnaETw',
       'https://www.youtube.com/@CPIMKeralam'
where not exists (select 1 from public.news_sources where feed_url like '%UC0r6rOR7ZjSY8ATlwrnaETw%');

-- Calls the study-news edge function (same address as send-push, same secret).
create or replace function private.run_study_news()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url text;
  v_secret text;
begin
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'push_function_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'push_webhook_secret';
  if v_url is null or v_secret is null then return; end if;
  perform net.http_post(
    url := replace(v_url, '/send-push', '/study-news'),
    body := '{}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', v_secret),
    timeout_milliseconds := 60000
  );
end $$;

select cron.unschedule(jobid) from cron.job where jobname = 'study-news-hourly';
select cron.schedule('study-news-hourly', '7 * * * *', 'select private.run_study_news()');
