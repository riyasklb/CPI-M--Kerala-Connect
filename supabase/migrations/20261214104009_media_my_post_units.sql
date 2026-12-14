-- Committees the signed-in member can post for in the Media Centre
-- (secretary seats, any level, plus media admin appointments).
create or replace function public.my_media_post_units()
returns table (unit_id text, unit_name text, unit_level text, as_admin boolean)
language sql stable security definer set search_path = '' as $$
  select u.id, u.name, u.level::text,
         not (u.id = any (private.my_secretary_unit_ids()))
  from public.units u
  where u.id = any (private.media_post_unit_ids())
  order by array_length(u.ancestors, 1), u.name
$$;
revoke execute on function public.my_media_post_units() from public, anon;
grant execute on function public.my_media_post_units() to authenticated;
