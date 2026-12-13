-- Push notifications (Firebase Cloud Messaging).
-- Phones save their FCM token here after login. When a circular is addressed
-- or a chat message is sent, a trigger calls the send-push Edge Function,
-- which finds who should hear about it and sends to their tokens.
--
-- Vault holds two values this needs (set once, outside migrations):
--   push_function_url   = https://<project>.supabase.co/functions/v1/send-push
--   push_webhook_secret = a long random string (checked by send-push)

create extension if not exists pg_net with schema extensions;

-- One row per phone. Only the RPCs below and the Edge Function (service role)
-- touch this table; the app cannot read anyone's tokens.
create table public.device_tokens (
  token text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  platform text not null default 'android' check (platform in ('android', 'ios', 'web')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index device_tokens_user_id_idx on public.device_tokens (user_id);
alter table public.device_tokens enable row level security;
revoke all on public.device_tokens from anon, authenticated;

-- Save this phone's token for the signed-in person. If someone else used this
-- phone before, the token moves to the new person.
create function private.register_push_token(p_token text, p_platform text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select auth.uid()) is null then
    raise exception 'Not signed in';
  end if;
  if p_token is null or length(p_token) < 20 or length(p_token) > 4096 then
    raise exception 'Not a push token';
  end if;
  insert into public.device_tokens (token, user_id, platform)
  values (p_token, (select auth.uid()), coalesce(p_platform, 'android'))
  on conflict (token) do update
    set user_id = excluded.user_id,
        platform = excluded.platform,
        updated_at = now();
end;
$$;

-- Logging out: this phone stops getting the person's pushes.
create function private.unregister_push_token(p_token text)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.device_tokens
  where token = p_token and user_id = (select auth.uid());
$$;

revoke execute on function private.register_push_token(text, text) from public, anon;
revoke execute on function private.unregister_push_token(text) from public, anon;
grant execute on function private.register_push_token(text, text) to authenticated;
grant execute on function private.unregister_push_token(text) to authenticated;

-- What the app calls (supabase.rpc). They only pass the call on.
create function public.register_push_token(p_token text, p_platform text default 'android')
returns void
language sql
security invoker
set search_path = ''
as $$ select private.register_push_token(p_token, p_platform); $$;

create function public.unregister_push_token(p_token text)
returns void
language sql
security invoker
set search_path = ''
as $$ select private.unregister_push_token(p_token); $$;

revoke execute on function public.register_push_token(text, text) from public, anon;
revoke execute on function public.unregister_push_token(text) from public, anon;
grant execute on function public.register_push_token(text, text) to authenticated;
grant execute on function public.unregister_push_token(text) to authenticated;

-- Calls the send-push Edge Function in the background (pg_net does not wait,
-- so a slow or failed push never blocks sending a circular or a message).
-- The function's address and shared secret live in Vault, not in this file.
create function private.notify_push(p_payload jsonb)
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
  if v_url is null or v_secret is null then
    return; -- pushes not set up yet
  end if;
  perform net.http_post(
    url := v_url,
    body := p_payload,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', v_secret),
    timeout_milliseconds := 10000
  );
exception when others then
  raise warning 'push not queued: %', sqlerrm;
end;
$$;
revoke execute on function private.notify_push(jsonb) from public, anon, authenticated;

-- New chat message: tell the others in the chat.
create function private.push_on_chat_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.deleted_at is null then
    perform private.notify_push(jsonb_build_object('type', 'chat', 'message_id', new.id));
  end if;
  return null;
end;
$$;

create trigger chat_messages_push
after insert on public.chat_messages
for each row execute function private.push_on_chat_message();

-- A circular is addressed (the app adds all its committees in one insert):
-- one push job per circular, not one per committee.
create function private.push_on_circular_targets()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  for v_id in
    select distinct t.circular_id
    from new_targets t
    join public.circulars c on c.id = t.circular_id
    where not coalesce(c.is_sample, false)
  loop
    perform private.notify_push(jsonb_build_object('type', 'circular', 'circular_id', v_id));
  end loop;
  return null;
end;
$$;

create trigger circular_targets_push
after insert on public.circular_targets
referencing new table as new_targets
for each statement execute function private.push_on_circular_targets();
