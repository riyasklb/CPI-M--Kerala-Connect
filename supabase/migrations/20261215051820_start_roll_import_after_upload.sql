-- Starts the roll importer on GitHub within a minute of an upload, instead of
-- waiting for its hourly run (which stays as a fallback).
-- Needs one Vault secret, added by hand in the Supabase dashboard:
--   github_roll_import_token  a GitHub fine-grained token for this repository
--                             only, with "Actions: Read and write".
-- Without the secret nothing is started and the hourly run carries on.

create table if not exists private.roll_import_start (
  one boolean primary key default true check (one),
  last_start timestamptz,
  request_id bigint,
  http_status int,
  tries int not null default 0
);
alter table private.roll_import_start enable row level security;
revoke all on private.roll_import_start from public, anon, authenticated;
insert into private.roll_import_start (one) values (true) on conflict do nothing;

create or replace function private.start_roll_import()
returns text
language plpgsql security definer set search_path to ''
as $function$
declare
  s private.roll_import_start;
  v_token text;
  v_token_at timestamptz;
  v_wait interval;
begin
  select * into s from private.roll_import_start where one for update;

  -- What GitHub answered last time (204 or 200 means started).
  if s.request_id is not null and s.http_status is null then
    select coalesce(r.status_code, 0) into s.http_status from net._http_response r where r.id = s.request_id;
    update private.roll_import_start set http_status = s.http_status where one;
  end if;

  if not exists (select 1 from public.roll_import_jobs where status = 'queued') then return 'nothing waiting'; end if;
  -- A run that is reading takes the next waiting rolls by itself.
  if exists (select 1 from public.roll_import_jobs where status = 'processing' and started_at > now() - interval '50 minutes') then
    return 'already reading';
  end if;

  select decrypted_secret, updated_at into v_token, v_token_at
  from vault.decrypted_secrets where name = 'github_roll_import_token';
  if nullif(trim(v_token), '') is null then return 'no token'; end if;

  -- The last run read something, or there is a newer upload: count again from 0.
  if exists (select 1 from public.roll_import_jobs where greatest(started_at, created_at) > s.last_start) then s.tries := 0; end if;
  -- A run needs a few minutes to get going. If it keeps failing, slow down so
  -- that GitHub minutes are not used up.
  v_wait := case when v_token_at > s.last_start then interval '0'
                 when s.http_status is not null and s.http_status not between 200 and 299 then interval '30 minutes'
                 when s.tries >= 3 then interval '60 minutes'
                 else interval '5 minutes' end;
  if s.last_start is not null and s.last_start + v_wait > now() then return 'started already'; end if;

  update private.roll_import_start set
    last_start = now(), http_status = null, tries = s.tries + 1,
    request_id = net.http_post(
      url := 'https://api.github.com/repos/riyasklb/CPI-M--Kerala-Connect/actions/workflows/import-rolls.yml/dispatches',
      body := jsonb_build_object('ref', 'main'),
      headers := jsonb_build_object('Content-Type', 'application/json', 'Accept', 'application/vnd.github+json',
        'X-GitHub-Api-Version', '2022-11-28', 'User-Agent', 'kerala-connect-roll-import',
        'Authorization', 'Bearer ' || trim(v_token)),
      timeout_milliseconds := 15000)
  where one;
  return 'started';
end $function$;
revoke all on function private.start_roll_import() from public, anon, authenticated;

-- The app asks this to know what to tell people: "in a few minutes" or the hourly time.
create or replace function public.roll_import_starts_itself()
returns boolean
language sql stable security definer set search_path to ''
as $function$
  select auth.uid() is not null
    and exists (select 1 from vault.decrypted_secrets where name = 'github_roll_import_token' and nullif(trim(decrypted_secret), '') is not null)
    and coalesce((select http_status is null or http_status between 200 and 299 from private.roll_import_start where one), true)
$function$;
revoke all on function public.roll_import_starts_itself() from public, anon;
grant execute on function public.roll_import_starts_itself() to authenticated;

select cron.schedule('start-roll-import', '* * * * *', 'select private.start_roll_import()');
