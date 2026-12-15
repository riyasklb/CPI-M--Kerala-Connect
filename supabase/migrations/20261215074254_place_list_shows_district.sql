-- Several places share a name (Pallickal is in three districts), so the list
-- for giving access shows the district too.
do $$
declare
  src text := pg_get_functiondef('public.my_manageable_places(text)'::regprocedure);
  old_part text := $a$select 'local_body', lb.id, lb.name, coalesce(lb.body_type, 'Local body')$a$;
begin
  if position('from public.districts dd' in src) > 0 then return; end if;
  if (length(src) - length(replace(src, old_part, ''))) / length(old_part) <> 1 then
    raise exception 'my_manageable_places is not as expected; nothing changed.';
  end if;
  execute replace(src, old_part, $b$select 'local_body', lb.id, lb.name, coalesce(lb.body_type, 'Local body')
         || coalesce(' · ' || (select dd.name from public.districts dd where dd.id = lb.district_id), '')$b$);
end $$;
