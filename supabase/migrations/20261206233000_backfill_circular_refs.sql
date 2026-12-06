-- Give the State circulars issued before numbering existed a reference
-- number (SC/2026/001…) and record the State secretary as their sender.
with sec as (
  select s.member_id from public.seats s
  where s.unit_id = 'state' and s.role = 'secretary' limit 1
), n as (
  select id, row_number() over (order by issued_at) rn
  from public.circulars where from_unit_id = 'state' and ref_no is null
)
update public.circulars c
set ref_no = 'SC/' || extract(year from c.issued_at)::int || '/' || lpad(n.rn::text, 3, '0'),
    created_by = coalesce(c.created_by, (select member_id from sec)),
    category = case when c.subject like 'Monsoon%' then 'programme' else c.category end
from n where n.id = c.id;
