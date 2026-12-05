-- Supabase's helper that turns on RLS for new tables runs from an event
-- trigger; nobody needs to call it through the API.
revoke execute on function public.rls_auto_enable() from public, anon, authenticated;
