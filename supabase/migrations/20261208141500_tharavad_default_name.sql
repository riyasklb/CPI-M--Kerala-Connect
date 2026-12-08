-- Default tharavad name: the house name without its number or the letter
-- after the number ("389 ബി നെടിയോടത്ത് വളപ്പിൽ" → "നെടിയോടത്ത് വളപ്പിൽ").

create or replace function private.house_name_only(t text)
returns text language sql immutable set search_path = '' as $$
  select nullif(trim(regexp_replace(regexp_replace(
           regexp_replace(coalesce(t, ''), '[0-9]+\s*-?\s*(എ|ബി|സി|ഡി)?(?=[\s/,.-]|$)', ' ', 'g'),
           '[0-9/,.\-]+', ' ', 'g'), '\s+', ' ', 'g')), '')
$$;

do $$
declare
  d text := pg_get_functiondef('public.voter_tharavad_link(uuid[], text, uuid)'::regprocedure);
  a text := 'select trim(regexp_replace(x.label_ml, ''[0-9/,.\-]+'', '' '', ''g'')) into v_name';
begin
  if position(a in d) = 0 then raise exception 'voter_tharavad_link has changed; update this migration.'; end if;
  execute replace(d, a, 'select private.house_name_only(x.label_ml) into v_name');
end $$;
