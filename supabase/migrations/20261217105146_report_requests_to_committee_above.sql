-- Reports page: "Needs your attention". A request for help is shown to the
-- committee directly above the one that asked; only serious reports are
-- shown to every committee above. Serious ones come first within the limit.
do $m$
declare d text; n text;
begin
  select pg_get_functiondef('public.report_tree(text,date,date)'::regprocedure) into d;
  n := replace(d, $a$              where l.health = 'serious' or l.help_needed <> ''
              order by l.starts_at desc limit 40) q)$a$, $b$              -- A request goes to the committee directly above; only
              -- serious reports are shown to every committee above.
              where l.health = 'serious' or (l.help_needed <> '' and t.parent_id = p_unit)
              order by (l.health = 'serious') desc, l.starts_at desc limit 40) q)$b$);
  if n = d then raise exception 'report_tree: text not found'; end if;
  execute n;
end $m$;
