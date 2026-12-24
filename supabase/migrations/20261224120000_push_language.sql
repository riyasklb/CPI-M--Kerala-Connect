-- Each phone's app language, so send-push can word its notifications in
-- Malayalam or English. The app sends it when it saves the phone's address
-- and again when the member switches language. An older app that does not
-- send it leaves the language as it was.

alter table public.device_tokens
  add column if not exists lang text not null default 'en'
  constraint device_tokens_lang_check check (lang in ('en', 'ml'));

drop function if exists public.register_push_token(text, text);
drop function if exists private.register_push_token(text, text);

create function private.register_push_token(p_token text, p_platform text, p_lang text)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_lang text := case when p_lang in ('en', 'ml') then p_lang end;
begin
  if (select auth.uid()) is null then
    raise exception 'Not signed in';
  end if;
  if p_token is null or length(p_token) < 20 or length(p_token) > 4096 then
    raise exception 'Not a push token';
  end if;
  insert into public.device_tokens as d (token, user_id, platform, lang)
  values (p_token, (select auth.uid()), coalesce(p_platform, 'android'), coalesce(v_lang, 'en'))
  on conflict (token) do update
    set user_id = excluded.user_id,
        platform = excluded.platform,
        lang = coalesce(v_lang, d.lang),
        updated_at = now();
end;
$function$;

create function public.register_push_token(p_token text, p_platform text default 'android', p_lang text default null)
returns void
language sql
set search_path to ''
as $function$ select private.register_push_token(p_token, p_platform, p_lang); $function$;

revoke all on function private.register_push_token(text, text, text) from public, anon;
grant execute on function private.register_push_token(text, text, text) to authenticated;
revoke all on function public.register_push_token(text, text, text) from public, anon;
grant execute on function public.register_push_token(text, text, text) to authenticated, service_role;

notify pgrst, 'reload schema';
