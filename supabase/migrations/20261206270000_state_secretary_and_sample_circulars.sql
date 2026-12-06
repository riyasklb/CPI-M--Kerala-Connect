-- The State Secretary in the app becomes the real one, M. V. Govindan (the
-- test login keeps its phone number). Kerala's membership is the party's
-- reported figure: 5,64,895 in 2024, reported for the 24th State
-- Conference (Kollam, March 2025).
--
-- Every circular written so far was made up to show how the app works, so
-- each is marked as a sample: the app labels it clearly and nothing reads
-- as a real directive. New circulars are not samples.

update public.members m
   set full_name = 'M. V. Govindan', updated_at = now()
  from public.seats s
 where s.member_id = m.id and s.unit_id = 'state' and s.role = 'secretary';

update public.units set reported_membership = 564895 where id = 'state';

alter table public.circulars add column if not exists is_sample boolean not null default false;
update public.circulars set is_sample = true;
