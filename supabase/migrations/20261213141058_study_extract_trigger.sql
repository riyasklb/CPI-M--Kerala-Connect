-- When a PDF is added or replaced, read its text for search-inside-books.
create or replace function private.study_extract_notice()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url text;
  v_secret text;
begin
  if new.file_path is null or new.kind <> 'pdf' then return new; end if;
  if tg_op = 'UPDATE' and new.file_path is not distinct from old.file_path then return new; end if;
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'push_function_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'push_webhook_secret';
  if v_url is null or v_secret is null then return new; end if;
  perform net.http_post(
    url := replace(v_url, '/send-push', '/study-extract'),
    body := jsonb_build_object('item_id', new.id),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', v_secret),
    timeout_milliseconds := 120000
  );
  return new;
exception when others then
  raise warning 'study extract not queued: %', sqlerrm;
  return new;
end $$;

drop trigger if exists study_items_extract on public.study_items;
create trigger study_items_extract after insert or update of file_path on public.study_items
  for each row execute function private.study_extract_notice();
