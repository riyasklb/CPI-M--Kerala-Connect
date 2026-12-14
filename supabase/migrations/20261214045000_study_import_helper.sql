-- Bulk import of published documents (by web address) into the Study Centre,
-- through the study-import edge function (since retired). Database owner only.
create or replace function private.run_study_import(p_items jsonb)
returns bigint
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
  return net.http_post(
    url := replace(v_url, '/send-push', '/study-import'),
    body := jsonb_build_object('items', p_items),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', v_secret),
    timeout_milliseconds := 150000
  );
end $$;
revoke all on function private.run_study_import(jsonb) from public, anon, authenticated;
