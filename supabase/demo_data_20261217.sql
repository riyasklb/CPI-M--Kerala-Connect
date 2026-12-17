-- Demo data, 17 December 2026. Removes test entries and fills the app with
-- sensible made-up data for a demonstration. NOT for real use: take it out
-- (see "To undo") before the party starts using the app.
--
-- * Every row changed or removed is first copied to private.demo_backup_20261217.
-- * Notification triggers are off while it runs, so no phone gets an alert.
-- * District and State secretaries are real people: reports for districts are
--   left unsigned, and nothing is written in their name.
-- * The Edappal committees and the real voter roll are not touched.
--
-- To undo one table (example):
--   delete from public.polls where id in (select (row->>'id')::uuid from private.demo_backup_20261217 where tbl = 'polls');
--   insert into public.polls select (jsonb_populate_record(null::public.polls, row)).* from private.demo_backup_20261217 where tbl = 'polls';

create table if not exists private.demo_backup_20261217 (tbl text not null, row jsonb not null, saved_at timestamptz not null default now());
alter table private.demo_backup_20261217 enable row level security;

do $b$
declare t text;
begin
  if exists (select 1 from private.demo_backup_20261217) then raise exception 'already run'; end if;
  foreach t in array array['circulars','circular_versions','circular_targets','circular_events','circular_drafts','media_posts','media_post_events',
    'chat_messages','chat_threads','complaints','polls','poll_votes','responsibilities','action_items','meetings','meeting_attendance',
    'meeting_overviews','meeting_responses','public_issues','public_events'] loop
    execute format('insert into private.demo_backup_20261217 (tbl, row) select %L, to_jsonb(x) from public.%I x', t, t);
  end loop;
  insert into private.demo_backup_20261217 (tbl, row) select 'members', to_jsonb(x) from public.members x where full_name = 'Test Member (dummy)';
end $b$;

alter table public.chat_messages disable trigger user;
alter table public.action_items disable trigger user;
alter table public.meetings disable trigger user;
alter table public.polls disable trigger user;
alter table public.members disable trigger user;
alter table public.circular_drafts disable trigger user;

-- A steady "random" number 0-99 for a text.
create function pg_temp.h(t text) returns int language sql immutable as $$ select (('x' || substr(md5(t), 1, 7))::bit(28)::int) % 100 $$;

-- ------------------------------------------------------------ circulars
delete from public.circulars where ref_no in ('SC/2026/018', 'SC/2026/019') and subject in ('Test circulars', 'Testing circular 123');
update public.circulars set subject = 'Blood donation camps on 23 December',
  body = E'Every local committee should hold a blood donation camp on Wednesday, 23 December, together with the nearest hospital or blood bank.\n\n1. Fix the venue and inform the hospital by 20 December.\n2. Each branch brings at least five donors. Donors must be 18 or older and in good health.\n3. Share the poster from the Media tab with friends and neighbours.\n4. Write the number of donors in the next meeting report.'
  where ref_no = 'SC/2026/017' and subject = 'Blood donation champ';
delete from public.circular_drafts where subject in ('Tnfjfjfjfjd', 'Ghgbbhh');
insert into public.circular_drafts (subject, body, category, urgent, due_by, levels, send_to, created_by, updated_by, created_at, updated_at)
select 'Branch conferences in January: dates and venues',
  E'All local committees should fix the dates and venues of their branch conferences and send the list to the area committee.',
  'directive', false, date '2027-01-05', array['district','area','local','branch']::public.org_level[],
  '{"mode":"secretaries","below":false,"units":[],"members":false}'::jsonb, s.member_id, s.member_id, now(), now()
from public.seats s where s.unit_id = 'state' and s.role = 'secretary' limit 1;

-- ------------------------------------------------------------ chats, polls, complaints, others
-- "Hi", "Hello" and the like; the Edappal groups are left alone.
delete from public.chat_messages c using public.chat_threads t
where t.id = c.thread_id and coalesce(t.unit_id, '') not like 'd-malappuram-edappal%' and c.image_path is null
  and c.body in ('Hello', 'Hiii', 'Hi', 'Hii', 'What happed');
update public.chat_threads t set last_message_at = (select max(created_at) from public.chat_messages c where c.thread_id = t.id);
create temp table msg (unit_id text, n int, at timestamptz, body text) on commit drop;
insert into msg values
 ('d-ernakulam-kochi-fort-kochi', 1, '2026-12-16 18:05+05:30', 'Comrades, the blood donation camp is on 23 December at the community hall. Please give the donor names by Sunday.'),
 ('d-ernakulam-kochi-fort-kochi', 2, '2026-12-16 18:21+05:30', 'Beach Road has seven donors ready.'),
 ('d-ernakulam-kochi-fort-kochi', 3, '2026-12-16 19:02+05:30', 'Amaravathi will bring five. Two more to confirm.'),
 ('d-ernakulam-kochi-fort-kochi', 4, '2026-12-17 08:40+05:30', 'The hospital team will reach by 9 am. We need four volunteers for registration.'),
 ('d-ernakulam-kochi', 1, '2026-12-16 10:15+05:30', 'Local committees, please send the membership renewal figures by Friday.'),
 ('d-ernakulam-kochi', 2, '2026-12-16 11:30+05:30', 'Mattancherry figures are ready. Sending today.'),
 ('d-ernakulam-kochi', 3, '2026-12-17 09:10+05:30', 'Thank you. Palluruthy and Thoppumpady, please check yours too.'),
 ('d-ernakulam-kochi-fort-kochi-amaravathi', 1, '2026-12-16 20:00+05:30', 'Branch meeting on Friday at 7 pm, community hall. Please come on time.'),
 ('d-ernakulam-kochi-fort-kochi-amaravathi', 2, '2026-12-16 20:12+05:30', 'I will bring the fund collection list.'),
 ('d-ernakulam-kochi-fort-kochi-amaravathi', 3, '2026-12-17 08:05+05:30', 'House visits in lane 4 are over. Two families have newly moved in.');
insert into public.chat_messages (thread_id, sender_id, body, created_at)
select t.id, p.member_id, m.body, m.at
from msg m join public.chat_threads t on t.unit_id = m.unit_id
join lateral (select s.member_id from public.seats s join public.members x on x.id = s.member_id
              where s.unit_id = m.unit_id and x.user_id is null order by (s.role = 'member'), md5(s.member_id::text) offset m.n limit 1) p on true;
update public.chat_threads t set last_message_at = x.at from (select thread_id, max(created_at) at from public.chat_messages group by 1) x where x.thread_id = t.id;

delete from public.polls;
insert into public.polls (id, unit_id, question, options, closes_at, closed, created_by, created_at, audience, open_vote)
select 'de300000-0000-4000-8000-000000000001'::uuid, 'state', 'Which time suits you best for house visits?', array['Sunday morning','Sunday evening','Weekday evening'],
       '2026-12-22 20:00+05:30'::timestamptz, false, (select member_id from public.seats where unit_id='state' and role='secretary' limit 1), '2026-12-16 10:00+05:30'::timestamptz, 'everyone', false
union all
select 'de300000-0000-4000-8000-000000000002'::uuid, 'd-ernakulam-kochi-fort-kochi', 'When should we hold the branch conferences?', array['First week of January','Second week of January','Third week of January'],
       '2026-12-20 20:00+05:30'::timestamptz, false, (select member_id from public.seats where unit_id='d-ernakulam-kochi-fort-kochi' and role='secretary' limit 1), '2026-12-16 19:00+05:30'::timestamptz, 'committee', true;
insert into public.poll_votes (poll_id, member_id, choice, voted_at)
select 'de300000-0000-4000-8000-000000000001', m.id, case when pg_temp.h(m.id||'c') < 52 then 0 when pg_temp.h(m.id||'c') < 81 then 1 else 2 end,
       '2026-12-16 10:30+05:30'::timestamptz + pg_temp.h(m.id||'t') * interval '17 minutes'
from public.members m where m.user_id is null and m.is_demo and pg_temp.h(m.id||'v') < 46;
insert into public.poll_votes (poll_id, member_id, choice, voted_at)
select 'de300000-0000-4000-8000-000000000002', s.member_id, case when pg_temp.h(s.member_id||'c') < 25 then 0 when pg_temp.h(s.member_id||'c') < 80 then 1 else 2 end, '2026-12-17 08:00+05:30'
from public.seats s join public.members m on m.id = s.member_id where s.unit_id = 'd-ernakulam-kochi-fort-kochi' and m.user_id is null and pg_temp.h(s.member_id||'v') < 80;

update public.complaints set body = 'Our branch meeting dates are told to members only on the same day. Please ask the branch to inform us at least two days before.' where body like 'FSF%';
insert into public.complaints (member_id, district_id, branch_id, subject, body, status, reply, replied_at, created_at, updated_at)
select x.member_id, 'd-ernakulam', x.unit_id, v.subject, v.body, v.status, v.reply, v.replied_at, v.at, coalesce(v.replied_at, v.at)
from (values ('d-ernakulam-kochi-fort-kochi-veli', 'work', 'The reading room has been closed for three weeks. Children who study there in the evening have no other place.', 'in_review', 'We have asked the local committee to open it this week.', '2026-12-15 11:00+05:30'::timestamptz, '2026-12-14 19:20+05:30'::timestamptz),
             ('d-ernakulam-kochi-fort-kochi-beach-road', 'organisation', 'I renewed my membership in November but have not received the card.', 'closed', 'Your card is ready. Please collect it from the area committee office.', '2026-12-10 16:00+05:30', '2026-12-08 09:45+05:30')) v(unit, subject, body, status, reply, replied_at, at)
join lateral (select s.member_id, s.unit_id from public.seats s join public.members m on m.id = s.member_id where s.unit_id = v.unit and s.role = 'member' and m.user_id is null order by md5(s.member_id::text) limit 1) x on true;
delete from public.public_issues where description like '%Fffmfkfkfkfjjf%';
update public.responsibilities set title = 'Media in-charge' where title in ('Branch media', 'Branch media ');
update public.members set full_name = 'K. Suresh Babu' where full_name = 'Test Member (dummy)';

-- ------------------------------------------------------------ public programmes
update public.public_events set starts_at = '2026-12-20 16:00+05:30' where title = 'Study class: The Constitution of India' and is_demo;
insert into public.public_events (unit_id, title, title_ml, about, about_ml, venue, venue_ml, starts_at, is_published, is_demo) values
 ('d-ernakulam-kochi-fort-kochi', 'Blood donation camp', 'രക്തദാന ക്യാമ്പ്', 'Voluntary blood donation camp with the district blood bank. Donors should be 18 or older and in good health.', 'ജില്ലാ ബ്ലഡ് ബാങ്കുമായി ചേർന്ന് സന്നദ്ധ രക്തദാന ക്യാമ്പ്. ദാതാക്കൾക്ക് 18 വയസ്സ് പൂർത്തിയായിരിക്കണം, നല്ല ആരോഗ്യവും വേണം.', 'Community hall, Fort Kochi', 'കമ്മ്യൂണിറ്റി ഹാൾ, ഫോർട്ട് കൊച്ചി', '2026-12-23 09:30+05:30', true, true),
 ('d-ernakulam-kochi', 'Children’s drawing competition', 'കുട്ടികളുടെ ചിത്രരചനാ മത്സരം', 'For children up to 14. Paper is given at the venue; please bring your own colours.', '14 വയസ്സ് വരെയുള്ള കുട്ടികൾക്ക്. കടലാസ് വേദിയിൽ നൽകും; നിറങ്ങൾ കൊണ്ടുവരണം.', 'Kochi Area Committee office', 'കൊച്ചി ഏരിയ കമ്മിറ്റി ഓഫീസ്', '2026-12-27 10:00+05:30', true, true);

-- ------------------------------------------------------------ tasks
delete from public.action_items where title in ('Don’t tell us', 'Fgfgfg', 'Follow up: Test', 'FSF');
with late as (
  select id, row_number() over (order by md5(id::text)) r from public.action_items where status <> 'done' and due < date '2026-12-17'
)
update public.action_items a set
  status = case when r <= 11 then a.status when r % 5 < 3 then 'done'::public.action_status else a.status end,
  due = case when r <= 11 then date '2026-12-16' - (r::int % 6) when r % 5 < 3 then a.due else date '2026-12-19' + (pg_temp.h(a.id::text) % 14) end,
  progress_note = case when r > 11 and r % 5 < 3 and coalesce(a.progress_note, '') = '' then (array['Finished and reported to the committee.','Done. The list is with the secretary.','Completed this week.'])[1 + r::int % 3] else a.progress_note end,
  updated_at = now()
from late where late.id = a.id;

-- ------------------------------------------------------------ meetings
create temp table old_m on commit drop as select unnest(array['37c6b4f6-e12e-4313-be48-ab6660f3ea0c','4f06d337-d2a5-4789-ba11-6c5755c6cae5','20f68656-49f1-1e76-8242-fb2c8a335c4a','b0ab6983-6580-5edb-1536-c1a087701c28','6a1e0000-0000-4000-8000-000000000001']::uuid[]) id;
delete from public.meetings where id in (select id from old_m);
update public.meeting_responses set note = '' where note = 'Test';
update public.meetings set agenda = array['Preparations for branch conferences','Blood donation camp on 23 December','Fund collection'] where id = '62f9787c-e3c8-49ff-82cc-2f3d36bd8050';
update public.meetings set agenda = array['Membership renewal','Preparations for branch conferences'], venue = 'School hall, Fort Kochi' where id = '69bcf17e-97eb-467a-aef8-9bb2f1eb8cfe';
update public.meetings set title = 'Area Committee meeting', agenda = array['Local committee reports','House-visit campaign schedule','Fund collection status'], agenda_notes = '{}', summary = '' where id = 'd3c70f7a-b8a9-48bf-ac55-9aece86729f6';
update public.meetings set agenda = array['Branch meeting reports','Ward-level public issues','Membership fee collection'], agenda_notes = '{}', agenda_decisions = '{}' where id = '650898fe-0da0-450e-8a3d-33429e4c5586';
update public.meetings set agenda = array['Review of district committee reports','House-visit campaign schedule','Preparations for branch conferences'], agenda_notes = '{}', agenda_decisions = '{}' where id = '2d875340-7784-43d7-b439-b44d8e0b0dc9';
update public.meetings set agenda_notes = '{}', agenda = array['Review of last meeting''s decisions','Fund collection'], agenda_decisions = '{}' where id = '6a1e0000-0000-4000-8000-000000000003';
update public.meetings set title = 'Local Committee meeting' where title = 'Local committee meeting';
update public.meetings set agenda = array_replace(agenda, 'Preparations for local body elections', 'Preparations for branch conferences');
update public.meetings set summary = '' where summary = 'Fg';
-- The State Committee's next meeting.
update public.meetings set starts_at = '2027-01-02 10:00+05:30', agenda = array['Membership renewal progress','Preparations for branch conferences','Campaign and outreach plan for the quarter'] where id = '81ec27be-d6a9-b06d-f93e-303ddbe9ca07';
-- Meetings whose day has passed were held, except a few that still need minutes.
update public.meetings set status = 'held', minutes_recorded_at = starts_at + interval '3 hours'
where status <> 'held' and starts_at < '2026-12-17 00:00+05:30' and unit_id not like 'd-malappuram-edappal%'
  and not (starts_at >= '2026-12-11 00:00+05:30' and kind = 'committee' and pg_temp.h(id::text) < 45);
update public.meetings m set agenda_decisions = (
  select array_agg(case g
    when 'House-visit campaign schedule' then 'Every ward finishes its house visits by 31 December.'
    when 'Local committee reports' then 'Local committees send their report within three days of each meeting.'
    when 'Issues raised by the public' then 'Ward members follow up each complaint and report back in the next meeting.'
    when 'Mass organisation activities' then 'A joint programme will be held in January.'
    when 'Report from the District Committee' then 'The report was accepted.'
    when 'Report from the State Committee meeting' then 'The report was accepted.'
    when 'Report from the Area Committee' then 'The report was accepted.'
    when 'Report from the Local Committee' then 'The report was accepted.'
    when 'Organising the district cadre convention' then 'Delegates’ names to be confirmed this week.'
    when 'Review of elected representatives’ work' then 'A monthly review will be held with the elected members.'
    when 'Area-wise membership renewal review' then 'Areas that are behind finish renewal by 20 December.'
    when 'Membership renewal progress' then 'Renewal to be completed by 31 December.'
    when 'Membership renewal' then 'Each branch renews every member by 31 December.'
    when 'Fund collection status' then 'Collection to be closed by month end.'
    when 'Fund collection' then 'Each branch collects from every member household by 31 December.'
    when 'Membership fee collection' then 'Pending fees to be collected before the next meeting.'
    when 'House visits in the ward' then 'Two members visit ten houses each week.'
    when 'House visits before 20 December' then 'Each branch covers all its houses by 20 December.'
    when 'Local issues to take up' then 'The drinking water problem to be raised with the ward member.'
    when 'Ward-level public issues' then 'Street lights and drinking water to be taken up with the municipality.'
    when 'Study class' then 'A study class will be held on the second Sunday.'
    when 'Upcoming programmes' then 'All members take part in the blood donation camp.'
    when 'Branch meeting reports' then 'Branches that did not meet to hold a meeting this week.'
    when 'Preparations for branch conferences' then 'Conferences to be held in the second week of January.'
    when 'Review of district committee reports' then 'Districts send their next report by 5 January.'
    when 'Campaign and outreach plan for the quarter' then 'House visits first, then public meetings in February.'
    when 'Report on the political situation' then 'The report was discussed and accepted.'
    when 'Review of last meeting''s decisions' then 'All decisions of the last meeting were completed.'
    else '' end order by o)
  from unnest(m.agenda) with ordinality x(g, o))
where m.status = 'held' and coalesce(array_to_string(m.agenda_decisions, ''), '') = '' and cardinality(m.agenda) > 0;
update public.meetings set summary = 'The secretary presented the report. Members discussed each point and agreed on the decisions below.'
where status = 'held' and (coalesce(summary, '') = '' or summary like 'The secretary presented the report. Members discussed each agenda item%');

-- Who came. Committees differ, so the comparison in Analysis means something.
insert into public.meeting_attendance (meeting_id, member_id, status, marked_at)
select m.id, s.member_id,
  case when pg_temp.h(m.id || s.member_id::text) < 66 + pg_temp.h(m.unit_id || 'rate') * 30 / 100 then 'present'
       when pg_temp.h(s.member_id || m.id::text) < 45 then 'leave' else 'absent' end,
  m.starts_at + interval '20 minutes'
from public.meetings m join public.seats s on s.unit_id = m.unit_id join public.members x on x.id = s.member_id and x.status = 'active'
where m.status = 'held' and m.kind = 'committee' and m.unit_id not like 'd-malappuram-edappal%'
  and not exists (select 1 from public.meeting_attendance a where a.meeting_id = m.id)
on conflict do nothing;
update public.meeting_attendance a set status = 'present' where meeting_id = '6a1e0000-0000-4000-8000-000000000002' and status <> 'present' and pg_temp.h(member_id::text) < 60;
insert into public.meeting_attendance (meeting_id, member_id, branch_id, status, marked_at)
select '6a1e0000-0000-4000-8000-000000000002', m.id, m.home_branch_id, case when pg_temp.h(m.id::text || 'gb') < 80 then 'present' else 'absent' end, '2026-12-12 16:20+05:30'
from public.members m where m.home_branch_id like 'd-ernakulam-kochi-fort-kochi-%' and m.status = 'active' on conflict do nothing;
update public.meetings m set invited_count = a.n, present_count = a.p, attendance_marked_at = coalesce(m.attendance_marked_at, m.starts_at + interval '20 minutes')
from (select meeting_id, count(*) n, count(*) filter (where status = 'present') p from public.meeting_attendance group by 1) a where a.meeting_id = m.id;

-- ------------------------------------------------------------ secretaries' reports
delete from public.meeting_overviews where meeting_id in ('6a1e0000-0000-4000-8000-000000000003', '2d875340-7784-43d7-b439-b44d8e0b0dc9');
insert into public.meeting_overviews (meeting_id, unit_id, health, areas, work_done, issues, help_needed, political, written_by, created_at, updated_at)
select m.id, m.unit_id, c.health,
  array['organisation'],
  '', '', '', '', case when u.level in ('district', 'state') then null else s.member_id end, m.starts_at + interval '4 hours', m.starts_at + interval '4 hours'
from (select distinct on (unit_id) * from public.meetings where status = 'held' and starts_at >= '2026-11-19 00:00+05:30' and unit_id <> 'state' order by unit_id, starts_at desc) m
join public.units u on u.id = m.unit_id
left join lateral (select member_id from public.seats where unit_id = u.id and role = 'secretary' limit 1) s on true
cross join lateral (select case when u.id in ('d-idukki-munnar', 'd-palakkad-chittur') then 'serious' when u.level <> 'district' and pg_temp.h(u.id || 'health') < 24 then 'watch' else 'good' end health) c
where u.id not like 'd-malappuram-edappal%' and not exists (select 1 from public.meeting_overviews o where o.unit_id = u.id)
  and (pg_temp.h(u.id || 'rep') < 84 or c.health = 'serious');
update public.meeting_overviews o set
  areas = case o.health when 'good' then (case pg_temp.h(o.unit_id||'k') % 4 when 0 then array['organisation','members'] when 1 then array['members','elections'] when 2 then array['funds','mass_orgs'] else array['organisation','public'] end)
          when 'watch' then (case pg_temp.h(o.unit_id||'k') % 4 when 0 then array['members'] when 1 then array['public'] when 2 then array['funds'] else array['organisation'] end)
          else array['organisation'] end,
  work_done = (array['Membership renewal is almost complete. House visits have started in every ward.','Voter list checking finished in most booths. Two study classes held.','Fund collection is on schedule. The youth meeting had good participation.','All committees below met this month. The blood donation camp is being prepared.'])[1 + pg_temp.h(o.unit_id||'k') % 4],
  issues = case o.health when 'watch' then (array['Membership renewal is slow in three branches.','Drinking water is short in two wards.','Fund collection is behind by about two weeks.','Two branches have not met since October.'])[1 + pg_temp.h(o.unit_id||'k') % 4] else '' end,
  help_needed = case when o.health = 'watch' and pg_temp.h(o.unit_id||'help') < 60 then (array['A member from the committee above to attend the next meeting of these branches.','Support to raise the water problem with the water authority.','Extra receipt books for the fund collection.','A member from the committee above to attend their next meeting.'])[1 + pg_temp.h(o.unit_id||'k') % 4] else '' end
where o.work_done = '' and o.issues = '';
update public.meeting_overviews set work_done = 'Regular work continued in the wards that could be reached.', issues = 'Heavy rain damaged the area office. Meetings cannot be held there now.', help_needed = 'District committee to help find a temporary office.', areas = array['organisation','public'] where unit_id = 'd-idukki-munnar';
update public.meeting_overviews set work_done = 'The area committee met and reviewed the work of each branch.', issues = 'Four branches have not met for two months.', help_needed = 'A district committee member to attend our next meeting.', areas = array['organisation','members'] where unit_id = 'd-palakkad-chittur';
update public.meeting_overviews set help_needed = 'A State Committee member to attend our cadre convention on 28 December.' where unit_id in ('d-kottayam', 'd-wayanad');

-- ------------------------------------------------------------ media posts
delete from public.media_posts where caption = 'nothing' or (unit_id = 'd-ernakulam-kochi-fort-kochi-amaravathi' and caption = 'CPIM');
update public.media_posts set caption = 'Equality and dignity for everyone. Share this poster with your friends and family.', publish_at = '2026-12-15 09:00+05:30' where unit_id = 'state' and caption like 'CPIM%Our evolution';
insert into public.media_posts (id, unit_id, kind, caption, created_by, created_at, publish_at, notified_at)
select 'de500000-0000-4000-8000-000000000003', 'd-ernakulam-kochi-fort-kochi', 'notice', 'General body meeting on Wednesday, 30 December at 5 pm, School hall, Fort Kochi. All members should attend.', (select member_id from public.seats where unit_id = 'd-ernakulam-kochi-fort-kochi' and role = 'secretary' limit 1), '2026-12-17 08:00+05:30', '2026-12-17 08:05+05:30', '2026-12-17 08:05+05:30';

alter table public.chat_messages enable trigger user;
alter table public.action_items enable trigger user;
alter table public.meetings enable trigger user;
alter table public.polls enable trigger user;
alter table public.members enable trigger user;
alter table public.circular_drafts enable trigger user;

-- ------------------------------------------------------------ leftovers found afterwards
insert into private.demo_backup_20261217 (tbl, row) select 'member_issues', to_jsonb(x) from public.member_issues x;
update public.member_issues set description = 'Drinking water comes only every third day in lanes 3 and 4. About 20 houses are affected.' where description = 'Water problem';
alter table public.meetings disable trigger user;
update public.meetings set agenda_notes = array['The District Committee report was read and discussed.','Fort Kochi and Palluruthy presented their reports.','Two wards are still to begin house visits.'] where id = '6894a7e1-cc4f-95bf-aab4-90531f20bc19';
alter table public.meetings enable trigger user;

-- ------------------------------------------------------------ after looking at the screens
insert into private.demo_backup_20261217 (tbl, row) select 'chat_participants', to_jsonb(x) from public.chat_participants x;
delete from public.chat_threads t where unit_id is null and not exists (select 1 from public.chat_messages where thread_id = t.id);
update public.meetings set summary = 'The secretary presented the report. Members discussed each point and agreed on the next steps.' where summary = 'The secretary presented the report. Members discussed each point and agreed on the decisions below.';
update public.public_events set title = 'Beach cleaning drive', title_ml = 'ബീച്ച് ശുചീകരണം', about = 'Volunteers cleaned the beach together with the residents.', about_ml = 'പ്രദേശവാസികൾക്കൊപ്പം സന്നദ്ധ പ്രവർത്തകർ ബീച്ച് വൃത്തിയാക്കി.', venue = 'Fort Kochi beach', venue_ml = 'ഫോർട്ട് കൊച്ചി ബീച്ച്'
  where id = '7014cfa4-0213-4350-9b98-eb90158487b2';

alter table public.action_items disable trigger user;
insert into public.action_items (unit_id, meeting_id, agenda_index, title, assignee_id, due, status, progress_note, created_at)
select v.unit, v.mt::uuid, v.ag, v.title, v.who::uuid, v.due::date, v.st::public.action_status, v.note, coalesce(m.starts_at + interval '3 hours', '2026-12-16 18:00+05:30')
from (values
 ('state', '2d875340-7784-43d7-b439-b44d8e0b0dc9', 0, 'Collect the districts’ monthly reports', '5cc837f1-d010-3505-fbec-2acefb87fe23', '2027-01-05', 'open', ''),
 ('state', '2d875340-7784-43d7-b439-b44d8e0b0dc9', 2, 'Send the branch conference schedule to all districts', 'fb50c497-1047-26f9-afb6-9fd1cc56d25f', '2026-12-22', 'in_progress', 'Dates collected from nine districts.'),
 ('state', '2d875340-7784-43d7-b439-b44d8e0b0dc9', 1, 'Prepare the house-visit leaflet', '97728cb3-1163-f4f0-22c2-89a64bb2bb05', '2026-12-20', 'in_progress', 'First draft is ready.'),
 ('d-ernakulam-kochi', '6894a7e1-cc4f-95bf-aab4-90531f20bc19', 1, 'Collect the pending local committee reports', 'a16eb48e-45a5-08c8-1aa1-b8fb80d32047', '2026-12-10', 'done', 'All four reports received.'),
 ('d-ernakulam-kochi', '6894a7e1-cc4f-95bf-aab4-90531f20bc19', 2, 'Start house visits in the two pending wards', '61617909-0f1a-b957-3428-e978f7efac93', '2026-12-22', 'in_progress', 'One ward has started.'),
 ('d-ernakulam-kochi-fort-kochi', '650898fe-0da0-450e-8a3d-33429e4c5586', 1, 'Report the broken street lights to the Corporation', 'c02bca8e-499b-b82c-ab63-505172b96661', '2026-12-19', 'in_progress', 'Letter given. Waiting for a reply.'),
 ('d-ernakulam-kochi-fort-kochi', '650898fe-0da0-450e-8a3d-33429e4c5586', 2, 'Collect pending membership fees from three branches', '5b921f46-b62a-3144-dbca-7aa057c2ca88', '2026-12-21', 'open', ''),
 ('d-ernakulam-kochi-fort-kochi', null, null, 'Arrange volunteers for the blood donation camp', '9dfef27e-bf46-e521-f5e5-2bc2cacaf829', '2026-12-22', 'open', ''),
 ('d-ernakulam-kochi-fort-kochi', '6a1e0000-0000-4000-8000-000000000003', 1, 'Give receipt books to the branches', '1a621c2c-50c6-7fbf-fb4e-2b3f75999b1e', '2026-12-15', 'open', ''),
 ('d-ernakulam-kochi-fort-kochi-amaravathi', '374dd4c7-7aef-d535-c92e-c643c02936c0', 0, 'Visit the houses in lanes 5 and 6', 'b4cd8e22-c1a2-945f-40ee-a85420ddf4f7', '2026-12-20', 'in_progress', 'Lane 5 is over.'),
 ('d-ernakulam-kochi-fort-kochi-amaravathi', null, null, 'Confirm five donors for the blood donation camp', 'e0d53150-0422-1b2c-46d7-6dca6dfd1312', '2026-12-20', 'open', '')
) v(unit, mt, ag, title, who, due, st, note) left join public.meetings m on m.id = v.mt::uuid;
alter table public.action_items enable trigger user;

-- State Committee group: only made-up members speak.
alter table public.chat_messages disable trigger user;
insert into public.chat_messages (thread_id, sender_id, body, created_at)
select t.id, v.who::uuid, v.body, v.at::timestamptz from (values
 ('5cc837f1-d010-3505-fbec-2acefb87fe23', 'Nine districts have sent their conference dates. Five are pending.', '2026-12-16 11:10+05:30'),
 ('97728cb3-1163-f4f0-22c2-89a64bb2bb05', 'The house-visit leaflet draft is ready. I will bring copies to the meeting.', '2026-12-16 16:40+05:30'),
 ('79a94a36-6f9d-47cb-c75b-314903b2a2f7', 'Idukki needs help for the Munnar office after the rain. Please see their report.', '2026-12-17 09:25+05:30')) v(who, body, at)
join public.chat_threads t on t.unit_id = 'state';
update public.chat_threads set last_message_at = '2026-12-17 09:25+05:30' where unit_id = 'state';
alter table public.chat_messages enable trigger user;
