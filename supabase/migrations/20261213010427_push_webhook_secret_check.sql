-- Lets the send-push Edge Function check that a call really came from this
-- database (the trigger sends the Vault secret in the x-push-secret header).
-- Only the service role (the Edge Function's own key) may call it.
create function public.push_webhook_secret_matches(p_secret text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from vault.decrypted_secrets
    where name = 'push_webhook_secret' and decrypted_secret = p_secret
  );
$$;
revoke execute on function public.push_webhook_secret_matches(text) from public, anon, authenticated;
grant execute on function public.push_webhook_secret_matches(text) to service_role;
