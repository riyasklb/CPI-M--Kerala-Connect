-- Study search: a query of several words finds items and pages that contain
-- every word (in any order), each matched by its normal spelling or by its
-- Manglish/consonant key. A single word works as before.
create or replace function public.study_search(p_query text, p_section text default null, p_limit integer default 60)
returns table(item_id uuid, in_title boolean, page_hits integer, snippets jsonb)
language plpgsql
stable security definer
set search_path to ''
as $function$
declare
  q_norm text := private.ml_norm(trim(coalesce(p_query, '')));
  words text[];
  keys text[];
  first_word text;
begin
  if length(q_norm) < 2 then return; end if;
  select array_agg(w), array_agg(private.study_key(w))
    into words, keys
    from (select distinct w from regexp_split_to_table(q_norm, '\s+') w where length(w) >= 2) x;
  if words is null then return; end if;
  first_word := (select w from regexp_split_to_table(q_norm, '\s+') w where length(w) >= 2 order by length(w) desc limit 1);

  return query
  with hits as (
    select i.id,
           (i.search_text like '%' || q_norm || '%'
            or not exists (
              select 1 from unnest(words, keys) as k(w, kk)
              where not (i.search_text like '%' || k.w || '%'
                         or (length(k.kk) >= 3 and i.search_key like '%' || k.kk || '%')))) as t
    from public.study_items i
    where i.status = 'approved' and i.is_published
      and (p_section is null or i.section = p_section)
  ), pages as (
    select p.item_id, p.page, p.body,
           greatest(position(q_norm in p.search_text), position(first_word in p.search_text)) as pos
    from public.study_pages p
    join public.study_items i on i.id = p.item_id
    where i.status = 'approved' and i.is_published
      and (p_section is null or i.section = p_section)
      and not exists (
        select 1 from unnest(words, keys) as k(w, kk)
        where not (p.search_text like '%' || k.w || '%'
                   or (length(k.kk) >= 3 and p.search_key like '%' || k.kk || '%')))
  ), page_sum as (
    select pg.item_id, count(*)::int n,
           jsonb_agg(jsonb_build_object('page', pg.page,
             'text', case when pg.pos > 0 then substr(pg.body, greatest(1, pg.pos - 60), 180)
                          else left(pg.body, 160) end) order by pg.page) as s
    from pages pg group by pg.item_id
  )
  select h.id, h.t, coalesce(ps.n, 0),
         coalesce((select jsonb_agg(e) from (select e from jsonb_array_elements(ps.s) e limit 4) x), '[]'::jsonb)
  from hits h
  left join page_sum ps on ps.item_id = h.id
  where h.t or ps.n > 0
  order by h.t desc, coalesce(ps.n, 0) desc
  limit p_limit;
end $function$;

-- The Hindi 2024 manifesto PDF uses a legacy font, so its extracted text is
-- unreadable and gives false matches. Drop its pages (the PDF still opens).
delete from public.study_pages where item_id = 'd4cca43f-1442-5b5a-9e98-1ef8c6d41062';
