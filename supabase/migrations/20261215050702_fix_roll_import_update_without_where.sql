-- Every roll import stopped with "UPDATE requires a WHERE clause": the API
-- refuses an UPDATE without WHERE, and the family grouping step had one.
-- The added condition is true for every row, so the grouping is unchanged.
do $$
declare
  src text := pg_get_functiondef('private.regroup_guess_households(uuid[])'::regprocedure);
  old_part text := 'else ''v#'' || id end;';
begin
  if position('else ''v#'' || id end where id is not null;' in src) > 0 then return; end if;
  if (length(src) - length(replace(src, old_part, ''))) / length(old_part) <> 1 then
    raise exception 'regroup_guess_households is not as expected; nothing changed.';
  end if;
  execute replace(src, old_part, 'else ''v#'' || id end where id is not null;');
end $$;
