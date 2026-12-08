-- House numbers with a letter ("316- ബി /13 തോണിക്കടവിൽ", "334-എ/ 12"): the
-- letter belongs to the number, not the house name, so it is left out of
-- the house-name match. Guessed families are rebuilt with the fix.

create or replace function private.house_stem(t text)
returns text language sql immutable parallel safe set search_path = '' as $$
  select left(regexp_replace(private.ml_skel(
           replace(replace(replace(replace(replace(
             regexp_replace(private.ml_norm(t), '([0-9])\s*-?\s*(എ|ബി|സി|ഡി)(?=[\s/,.-]|$)', '\1', 'g'),
             'ഹൗസ്', ''), 'ഹൌസ്', ''), 'വീട്ടിൽ', ''), 'വീട്', ''), 'house', '')),
           '[[:space:][:punct:][:digit:]A-Za-z]+', '', 'g'), 5)
$$;

select private.regroup_guess_households(array(select id from public.ac_polling_parts));
