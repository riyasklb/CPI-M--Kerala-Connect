-- Possible duplicate voters in the rolls the caller may see: the same
-- voter ID twice, or the same name + relative's name + gender with ages at
-- most one year apart (rolls are revised yearly). Matches are only
-- suggestions to check on the ground; two people can share a name.

create function public.voter_duplicates(p_local_body_id uuid default null)
returns table (
  group_no int,
  reason text,
  same_house boolean,
  id uuid,
  ac_part_id uuid,
  part_number int,
  serial_no int,
  epic text,
  name_ml text,
  name_en text,
  relation_type text,
  relation_name_ml text,
  house_raw text,
  age int,
  gender text
)
language plpgsql security definer set search_path = '' as $$
declare
  parts uuid[] := private.voter_part_ids();
  n int;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  with v as (
    select v.id, v.ac_part_id, p.part_number, v.serial_no, v.epic, v.name_ml, v.name_en,
           v.relation_type, v.relation_name_ml, v.house_raw, v.house_no, v.age, v.gender,
           private.ml_norm(v.name_ml) as nk, private.ml_norm(v.relation_name_ml) as rk,
           nullif(upper(trim(v.epic)), '') as ek
    from public.voters v
    join public.ac_polling_parts p on p.id = v.ac_part_id
    where v.ac_part_id = any (parts)
      and (p_local_body_id is null or p.local_body_id = p_local_body_id)
  ),
  pairs as (
    -- Same voter ID.
    select a.id as a_id, b.id as b_id, 'epic'::text as why, 'e:' || a.ek as k
    from v a join v b on a.ek = b.ek and a.id < b.id
    union
    -- Same name, relative and gender; age within a year.
    select a.id, b.id, 'name', 'n:' || a.nk || '|' || a.rk || '|' || coalesce(a.gender, '')
    from v a join v b
      on a.nk = b.nk and a.rk = b.rk and a.gender is not distinct from b.gender
     and a.id < b.id and abs(coalesce(a.age, 0) - coalesce(b.age, 0)) <= 1
    where a.nk <> '' and a.rk <> ''
      and (a.ek is null or b.ek is null or a.ek <> b.ek)
  ),
  members as (
    select k, why, a_id as vid from pairs
    union
    select k, why, b_id from pairs
  ),
  groups as (
    select m.k, m.why,
           count(distinct nullif(coalesce(v.house_no, ''), '')) = 1
             and count(*) = count(nullif(coalesce(v.house_no, ''), '')) as one_house,
           min(v.part_number * 100000 + v.serial_no) as first_pos
    from members m join v on v.id = m.vid
    group by m.k, m.why
  )
  select dense_rank() over (order by case g.why when 'epic' then 0 else 1 end,
                                     g.one_house desc, g.first_pos, g.k)::int,
         g.why, g.one_house,
         v.id, v.ac_part_id, v.part_number, v.serial_no, v.epic, v.name_ml, v.name_en,
         v.relation_type, v.relation_name_ml, v.house_raw, v.age, v.gender
  from groups g
  join members m on m.k = g.k and m.why = g.why
  join v on v.id = m.vid
  order by 1, v.part_number, v.serial_no;
  get diagnostics n = row_count;
  insert into public.voter_access_log (action, local_body_id, filters, row_count)
  values ('duplicates', p_local_body_id, '{}'::jsonb, n);
end $$;

revoke all on function public.voter_duplicates(uuid) from public, anon;
grant execute on function public.voter_duplicates(uuid) to authenticated;
