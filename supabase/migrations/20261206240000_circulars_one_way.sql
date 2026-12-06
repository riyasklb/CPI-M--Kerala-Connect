-- Circulars go one way: the State sends, secretaries read. Opening one
-- (mark_circular_read) is the only thing a receiving committee records.
revoke execute on function public.respond_circular(uuid, text, reply_status, text) from authenticated, anon, public;

-- The circular's date is now "due by", not "reply by".
do $$
declare
  f regprocedure;
  d text;
begin
  for f in
    select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('public', 'private') and p.prosrc ilike '%reply date%'
  loop
    d := replace(replace(pg_get_functiondef(f), 'The reply date', 'The due date'), 'the reply date', 'the due date');
    execute d;
  end loop;
end $$;
