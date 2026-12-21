-- Notifications panel: every notification sent to named people is also kept
-- in the app for 30 days, one row per person, so it can be read again after
-- the phone's notification is swiped away. Chats are left out (they have
-- their own unread count).

create table if not exists public.notifications (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  kind text not null default 'notice',
  title text not null default '',
  body text not null default '',
  data jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  read_at timestamptz
);

comment on table public.notifications is
  'A copy of each push sent to a person, for the in-app Notifications page. Kept 30 days.';

create index if not exists notifications_user_time on public.notifications (user_id, created_at desc);
create index if not exists notifications_unread on public.notifications (user_id) where read_at is null;

alter table public.notifications enable row level security;

drop policy if exists "Own notifications" on public.notifications;
create policy "Own notifications" on public.notifications
  for select to authenticated
  using (user_id = (select auth.uid()));

revoke all on public.notifications from anon, authenticated;
grant select on public.notifications to authenticated;

-- One place every notification already goes through: keep a copy, then push.
create or replace function private.notify_push(p_payload jsonb)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  v_url text;
  v_secret text;
begin
  -- Keep a copy for each person named (party members and DYFI / SFI logins).
  if p_payload->>'type' = 'direct' and coalesce(p_payload->'data'->>'type', '') <> 'chat' then
    begin
      insert into public.notifications (user_id, kind, title, body, data)
      select distinct u.uid,
             coalesce(nullif(p_payload->'data'->>'type', ''), 'notice'),
             coalesce(p_payload->>'title', ''),
             coalesce(p_payload->>'body', ''),
             coalesce(p_payload->'data', '{}'::jsonb)
      from (
        select m.user_id as uid
        from public.members m
        where m.user_id is not null
          and m.id::text in (select jsonb_array_elements_text(coalesce(p_payload->'member_ids', '[]'::jsonb)))
        union
        select a.id
        from auth.users a
        where a.id::text in (select jsonb_array_elements_text(coalesce(p_payload->'user_ids', '[]'::jsonb)))
      ) u
      where u.uid is not null;
    exception when others then
      raise warning 'notification not kept: %', sqlerrm;
    end;
  end if;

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
$function$;

-- The signed-in person's notifications from the last 30 days, newest first.
create or replace function public.my_notifications()
 returns table (id bigint, kind text, title text, body text, data jsonb, created_at timestamptz, is_read boolean)
 language sql
 stable
 security definer
 set search_path to ''
as $function$
  select n.id, n.kind, n.title, n.body, n.data, n.created_at, n.read_at is not null
  from public.notifications n
  where n.user_id = (select auth.uid())
    and n.created_at > now() - interval '30 days'
  order by n.created_at desc
  limit 200
$function$;

-- Marks the person's own notifications read: the ones in p_ids, the ones
-- whose data contains p_match (a tapped phone notification), or all.
create or replace function public.mark_notifications_read(p_ids bigint[] default null, p_match jsonb default null)
 returns integer
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  v_count integer;
begin
  if (select auth.uid()) is null then
    raise exception 'Please sign in again.';
  end if;
  update public.notifications n
     set read_at = now()
   where n.user_id = (select auth.uid())
     and n.read_at is null
     and ((p_ids is null and p_match is null)
          or n.id = any (p_ids)
          or (p_match is not null and n.data @> p_match));
  get diagnostics v_count = row_count;
  return v_count;
end;
$function$;

revoke execute on function public.my_notifications() from public, anon;
revoke execute on function public.mark_notifications_read(bigint[], jsonb) from public, anon;
grant execute on function public.my_notifications() to authenticated;
grant execute on function public.mark_notifications_read(bigint[], jsonb) to authenticated;

-- Older than 30 days: removed every night (3 am IST).
select cron.unschedule('notifications-cleanup')
where exists (select 1 from cron.job where jobname = 'notifications-cleanup');
select cron.schedule('notifications-cleanup', '30 21 * * *',
  $$delete from public.notifications where created_at < now() - interval '30 days'$$);
