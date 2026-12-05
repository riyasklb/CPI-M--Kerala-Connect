-- Start from nothing, then grant only what the app uses. RLS still filters rows.
revoke all on all tables in schema public from anon, authenticated;

grant select on public.units to anon, authenticated;
grant select on public.members, public.seats to authenticated;
grant select, insert, update, delete on public.meetings, public.action_items to authenticated;
grant select, insert on public.circulars to authenticated;
grant select, insert, update on public.circular_targets to authenticated;

grant insert on public.membership_applications, public.volunteer_signups, public.public_issues to anon;
grant select, insert, update on public.membership_applications, public.volunteer_signups, public.public_issues to authenticated;

-- New tables made by the postgres role are no longer opened to the app automatically.
alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on functions from anon, authenticated, public;
alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated;
