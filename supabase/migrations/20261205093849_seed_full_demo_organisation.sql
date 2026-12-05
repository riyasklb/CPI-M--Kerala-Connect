-- WARNING: deletes ALL organisation data first. Demo only: never run on real data.
-- Demo organisation (fictional people), expanded from the same rules as the
-- app's sample data: lib/organisation/data/org_sample_data.dart.
delete from public.circular_targets; delete from public.circulars;
delete from public.action_items; delete from public.meetings;
delete from public.membership_applications; delete from public.volunteer_signups;
delete from public.public_issues; delete from public.seats;
delete from public.members; delete from public.units;
create temp table seed_u (ord int primary key, id text, parent text, level public.org_level, name text, place text, reported int) on commit drop;
insert into seed_u values
(0, 'state', null, 'state', 'Kerala State Committee', 'Kerala', 0),
(1, 'd-thiruvananthapuram', 'state', 'district', 'Thiruvananthapuram District Committee', 'Thiruvananthapuram', 0),
(2, 'd-thiruvananthapuram-thiruvananthapuram-city', 'd-thiruvananthapuram', 'area', 'Thiruvananthapuram City Area Committee', 'Thiruvananthapuram City', 7051),
(3, 'd-thiruvananthapuram-thiruvananthapuram-city-pettah', 'd-thiruvananthapuram-thiruvananthapuram-city', 'local', 'Pettah Local Committee', 'Pettah', 650),
(4, 'd-thiruvananthapuram-thiruvananthapuram-city-vanchiyoor', 'd-thiruvananthapuram-thiruvananthapuram-city', 'local', 'Vanchiyoor Local Committee', 'Vanchiyoor', 769),
(5, 'd-thiruvananthapuram-thiruvananthapuram-city-vanchiyoor-vanchiyoor-north', 'd-thiruvananthapuram-thiruvananthapuram-city-vanchiyoor', 'branch', 'Vanchiyoor North Branch', 'Vanchiyoor North', 11),
(6, 'd-thiruvananthapuram-thiruvananthapuram-city-vanchiyoor-vanchiyoor-south', 'd-thiruvananthapuram-thiruvananthapuram-city-vanchiyoor', 'branch', 'Vanchiyoor South Branch', 'Vanchiyoor South', 11),
(7, 'd-thiruvananthapuram-thiruvananthapuram-city-kowdiar', 'd-thiruvananthapuram-thiruvananthapuram-city', 'local', 'Kowdiar Local Committee', 'Kowdiar', 526),
(8, 'd-thiruvananthapuram-neyyattinkara', 'd-thiruvananthapuram', 'area', 'Neyyattinkara Area Committee', 'Neyyattinkara', 4165),
(9, 'd-thiruvananthapuram-attingal', 'd-thiruvananthapuram', 'area', 'Attingal Area Committee', 'Attingal', 6484),
(10, 'd-thiruvananthapuram-nedumangad', 'd-thiruvananthapuram', 'area', 'Nedumangad Area Committee', 'Nedumangad', 3203),
(11, 'd-kollam', 'state', 'district', 'Kollam District Committee', 'Kollam', 0),
(12, 'd-kollam-kollam', 'd-kollam', 'area', 'Kollam Area Committee', 'Kollam', 7841),
(13, 'd-kollam-karunagappally', 'd-kollam', 'area', 'Karunagappally Area Committee', 'Karunagappally', 4560),
(14, 'd-kollam-punalur', 'd-kollam', 'area', 'Punalur Area Committee', 'Punalur', 6879),
(15, 'd-pathanamthitta', 'state', 'district', 'Pathanamthitta District Committee', 'Pathanamthitta', 0),
(16, 'd-pathanamthitta-pathanamthitta', 'd-pathanamthitta', 'area', 'Pathanamthitta Area Committee', 'Pathanamthitta', 5917),
(17, 'd-pathanamthitta-thiruvalla', 'd-pathanamthitta', 'area', 'Thiruvalla Area Committee', 'Thiruvalla', 2636),
(18, 'd-pathanamthitta-adoor', 'd-pathanamthitta', 'area', 'Adoor Area Committee', 'Adoor', 4955),
(19, 'd-alappuzha', 'state', 'district', 'Alappuzha District Committee', 'Alappuzha', 0),
(20, 'd-alappuzha-alappuzha', 'd-alappuzha', 'area', 'Alappuzha Area Committee', 'Alappuzha', 3993),
(21, 'd-alappuzha-cherthala', 'd-alappuzha', 'area', 'Cherthala Area Committee', 'Cherthala', 6312),
(22, 'd-alappuzha-kayamkulam', 'd-alappuzha', 'area', 'Kayamkulam Area Committee', 'Kayamkulam', 3031),
(23, 'd-kottayam', 'state', 'district', 'Kottayam District Committee', 'Kottayam', 0),
(24, 'd-kottayam-kottayam', 'd-kottayam', 'area', 'Kottayam Area Committee', 'Kottayam', 7669),
(25, 'd-kottayam-changanassery', 'd-kottayam', 'area', 'Changanassery Area Committee', 'Changanassery', 4388),
(26, 'd-kottayam-pala', 'd-kottayam', 'area', 'Pala Area Committee', 'Pala', 6707),
(27, 'd-idukki', 'state', 'district', 'Idukki District Committee', 'Idukki', 0),
(28, 'd-idukki-thodupuzha', 'd-idukki', 'area', 'Thodupuzha Area Committee', 'Thodupuzha', 5745),
(29, 'd-idukki-kattappana', 'd-idukki', 'area', 'Kattappana Area Committee', 'Kattappana', 2464),
(30, 'd-idukki-munnar', 'd-idukki', 'area', 'Munnar Area Committee', 'Munnar', 4783),
(31, 'd-ernakulam', 'state', 'district', 'Ernakulam District Committee', 'Ernakulam', 0),
(32, 'd-ernakulam-kochi', 'd-ernakulam', 'area', 'Kochi Area Committee', 'Kochi', 3821),
(33, 'd-ernakulam-kochi-fort-kochi', 'd-ernakulam-kochi', 'local', 'Fort Kochi Local Committee', 'Fort Kochi', 620),
(34, 'd-ernakulam-kochi-fort-kochi-amaravathi', 'd-ernakulam-kochi-fort-kochi', 'branch', 'Amaravathi Branch', 'Amaravathi', 11),
(35, 'd-ernakulam-kochi-fort-kochi-veli', 'd-ernakulam-kochi-fort-kochi', 'branch', 'Veli Branch', 'Veli', 11),
(36, 'd-ernakulam-kochi-fort-kochi-beach-road', 'd-ernakulam-kochi-fort-kochi', 'branch', 'Beach Road Branch', 'Beach Road', 11),
(37, 'd-ernakulam-kochi-mattancherry', 'd-ernakulam-kochi', 'local', 'Mattancherry Local Committee', 'Mattancherry', 496),
(38, 'd-ernakulam-kochi-mattancherry-bazaar-road', 'd-ernakulam-kochi-mattancherry', 'branch', 'Bazaar Road Branch', 'Bazaar Road', 11),
(39, 'd-ernakulam-kochi-mattancherry-chakkamadam', 'd-ernakulam-kochi-mattancherry', 'branch', 'Chakkamadam Branch', 'Chakkamadam', 11),
(40, 'd-ernakulam-kochi-palluruthy', 'd-ernakulam-kochi', 'local', 'Palluruthy Local Committee', 'Palluruthy', 853),
(41, 'd-ernakulam-kochi-thoppumpady', 'd-ernakulam-kochi', 'local', 'Thoppumpady Local Committee', 'Thoppumpady', 372),
(42, 'd-ernakulam-kalamassery', 'd-ernakulam', 'area', 'Kalamassery Area Committee', 'Kalamassery', 4611),
(43, 'd-ernakulam-aluva', 'd-ernakulam', 'area', 'Aluva Area Committee', 'Aluva', 6930),
(44, 'd-ernakulam-tripunithura', 'd-ernakulam', 'area', 'Tripunithura Area Committee', 'Tripunithura', 3649),
(45, 'd-thrissur', 'state', 'district', 'Thrissur District Committee', 'Thrissur', 0),
(46, 'd-thrissur-thrissur', 'd-thrissur', 'area', 'Thrissur Area Committee', 'Thrissur', 2687),
(47, 'd-thrissur-chalakudy', 'd-thrissur', 'area', 'Chalakudy Area Committee', 'Chalakudy', 5006),
(48, 'd-thrissur-kodungallur', 'd-thrissur', 'area', 'Kodungallur Area Committee', 'Kodungallur', 7325),
(49, 'd-palakkad', 'state', 'district', 'Palakkad District Committee', 'Palakkad', 0),
(50, 'd-palakkad-palakkad', 'd-palakkad', 'area', 'Palakkad Area Committee', 'Palakkad', 6363),
(51, 'd-palakkad-ottapalam', 'd-palakkad', 'area', 'Ottapalam Area Committee', 'Ottapalam', 3082),
(52, 'd-palakkad-chittur', 'd-palakkad', 'area', 'Chittur Area Committee', 'Chittur', 5401),
(53, 'd-malappuram', 'state', 'district', 'Malappuram District Committee', 'Malappuram', 0),
(54, 'd-malappuram-malappuram', 'd-malappuram', 'area', 'Malappuram Area Committee', 'Malappuram', 4439),
(55, 'd-malappuram-manjeri', 'd-malappuram', 'area', 'Manjeri Area Committee', 'Manjeri', 6758),
(56, 'd-malappuram-tirur', 'd-malappuram', 'area', 'Tirur Area Committee', 'Tirur', 3477),
(57, 'd-kozhikode', 'state', 'district', 'Kozhikode District Committee', 'Kozhikode', 0),
(58, 'd-kozhikode-kozhikode', 'd-kozhikode', 'area', 'Kozhikode Area Committee', 'Kozhikode', 2515),
(59, 'd-kozhikode-vadakara', 'd-kozhikode', 'area', 'Vadakara Area Committee', 'Vadakara', 4834),
(60, 'd-kozhikode-koyilandy', 'd-kozhikode', 'area', 'Koyilandy Area Committee', 'Koyilandy', 7153),
(61, 'd-wayanad', 'state', 'district', 'Wayanad District Committee', 'Wayanad', 0),
(62, 'd-wayanad-kalpetta', 'd-wayanad', 'area', 'Kalpetta Area Committee', 'Kalpetta', 6191),
(63, 'd-wayanad-mananthavady', 'd-wayanad', 'area', 'Mananthavady Area Committee', 'Mananthavady', 2910),
(64, 'd-wayanad-sulthan-bathery', 'd-wayanad', 'area', 'Sulthan Bathery Area Committee', 'Sulthan Bathery', 5229),
(65, 'd-kannur', 'state', 'district', 'Kannur District Committee', 'Kannur', 0),
(66, 'd-kannur-kannur', 'd-kannur', 'area', 'Kannur Area Committee', 'Kannur', 4267),
(67, 'd-kannur-thalassery', 'd-kannur', 'area', 'Thalassery Area Committee', 'Thalassery', 6586),
(68, 'd-kannur-payyanur', 'd-kannur', 'area', 'Payyanur Area Committee', 'Payyanur', 3305),
(69, 'd-kasaragod', 'state', 'district', 'Kasaragod District Committee', 'Kasaragod', 0),
(70, 'd-kasaragod-kasaragod', 'd-kasaragod', 'area', 'Kasaragod Area Committee', 'Kasaragod', 7943),
(71, 'd-kasaragod-kanhangad', 'd-kasaragod', 'area', 'Kanhangad Area Committee', 'Kanhangad', 4662),
(72, 'd-kasaragod-nileshwar', 'd-kasaragod', 'area', 'Nileshwar Area Committee', 'Nileshwar', 6981);

create temp table seed_us on commit drop as
select u.*,
  (case u.level when 'state' then 16 when 'district' then 11 when 'area' then 9 when 'local' then 7 else 11 end) as size,
  (case u.level when 'state' then 5 when 'district' then 4 else 0 end) as sec
from seed_u u;
alter table seed_us add column start int;
update seed_us s set start = x.start
from (select ord, coalesce(sum(size) over (order by ord rows between unbounded preceding and 1 preceding), 0)::int as start from seed_us) x
where x.ord = s.ord;

insert into public.units (id, parent_id, level, name, place, reported_membership, is_demo)
select id, parent, level, name, place, reported, true from seed_us order by ord;

-- People: names, jobs and years follow the app's rules for person number i.
insert into public.members (id, full_name, phone, occupation, member_since, home_branch_id, membership_number, is_demo)
select md5('member-p' || i)::uuid,
  (array['K.','P.','M.','C.','T.','V.','A.','N.','S.','E.','K. P.','P. K.','M. K.','V. K.','T. K.','C. P.'])[((i * 7 + i / 60) % 16) + 1]
    || ' ' ||
  (array['Anil','Bindu','Sureshan','Lekha','Vinod','Sreeja','Manoj','Deepa','Pradeep','Ambika','Sajeev','Reshmi','Gopakumar','Nisha','Bijoy','Sindhu','Harikumar','Anjana','Shibu','Prasanna','Jayan','Latha','Faisal','Jaseena','Shaji','Mini','Sudheesh','Beena','Ajith','Remya','Santhosh','Divya','Unnikrishnan','Sabitha','Anoop','Smitha','Sujith','Preetha','Vineeth','Jisha','Salim','Rasheeda','Shinoj','Maya','Dileep','Saritha','Rejith','Bincy','Midhun','Athira','Sanal','Jyothi','Nizar','Sumayya','Jomon','Neethu','Shalini','Arun','Haridas','Sobhana'])[(i % 60) + 1],
  -- 915... is not an Indian mobile range: these can never reach a real phone.
  '915' || lpad(i::text, 9, '0'),
  (array['Teacher','Farmer','Advocate','Nurse','Trade union worker','Fish worker','Coir worker','Engineer','Shop owner','Retired government employee','Cashew worker','Auto-rickshaw driver','Doctor','Journalist','Cooperative bank employee','Student'])[((i * 5) % 16) + 1],
  1984 + (i * 13) % 38,
  (select b.id from seed_us b where b.level = 'branch' and i >= b.start and i < b.start + b.size),
  'KL-' || lpad(i::text, 5, '0'),
  true
from generate_series(0, (select max(start + size) - 1 from seed_us)) as i;

-- Seats: each committee's own people, then the secretaries of the units
-- directly below it (they also sit on the committee above).
create temp table seed_seats on commit drop as
select s.id as unit_id, s.start + j as person, j as idx,
  (case when j = 0 then 'secretary' when j <= s.sec then 'secretariat' else 'member' end)::public.committee_role as role
from seed_us s, generate_series(0, 15) j where j < s.size
union all
select p.id, c.start, p.size + (row_number() over (partition by p.id order by c.ord))::int - 1, 'member'
from seed_us c join seed_us p on p.id = c.parent;

insert into public.seats (unit_id, member_id, role)
select unit_id, md5('member-p' || person)::uuid, role from seed_seats;

-- Meetings.
create temp table seed_pool (level public.org_level, kind text, items text[]) on commit drop;
insert into seed_pool values
 ('state','agenda', array['Report on the political situation','Review of district committee reports','Membership renewal progress','Preparations for local body elections','Campaign and outreach plan for the quarter']),
 ('district','agenda', array['Report from the State Committee meeting','Area-wise membership renewal review','Organising the district cadre convention','Review of elected representatives’ work','Fund collection status']),
 ('area','agenda', array['Report from the District Committee','Local committee reports','House-visit campaign schedule','Issues raised by the public','Mass organisation activities']),
 ('local','agenda', array['Report from the Area Committee','Branch meeting reports','Ward-level public issues','Membership fee collection','Upcoming programmes']),
 ('branch','agenda', array['Report from the Local Committee','Membership fee collection','House visits in the ward','Local issues to take up','Study class']),
 ('state','task', array['Consolidate district-wise membership renewal report','Circulate campaign guidelines to district committees','Finalise the state convention schedule']),
 ('district','task', array['Collect area-wise membership renewal figures','Organise the district cadre convention','Send the monthly report to the State Committee']),
 ('area','task', array['Verify local committee membership registers','Prepare the house-visit campaign schedule','Send the monthly report to the District Committee']),
 ('local','task', array['Collect branch reports for the Area Committee','Book a venue for the general body meeting','Follow up on ward-level public complaints']),
 ('branch','task', array['Collect membership fees','Complete house visits in the ward','Distribute party publications']);

create temp table seed_m on commit drop as
with base as (
  select s.*, 4 + (s.ord * 5) % 24 as last_held,
    (case s.level when 'state' then time '10:00' when 'district' then time '10:30'
       when 'area' then time '15:00' when 'local' then time '17:30' else time '19:00' end) as at_time,
    (case s.level when 'state' then 'State Committee' when 'district' then 'District Committee'
       when 'area' then 'Area Committee' when 'local' then 'Local Committee' else 'Branch' end) || ' meeting' as title,
    (case s.level when 'state' then 'AKG Centre, Thiruvananthapuram'
       when 'district' then s.place || ' District Committee office'
       when 'area' then s.place || ' Area Committee office'
       when 'local' then s.place || ' Local Committee office'
       else 'Community hall, ' || s.place end) as venue
  from seed_us s
)
select b.id as unit_id, b.level, b.title, b.venue, b.at_time, x.key, x.day_offset, x.k_agenda, x.held
from base b
cross join lateral (values
  ('0', -(b.last_held + 30), b.ord + 2, true, b.level in ('state','district','area')),
  ('1', -b.last_held, b.ord, true, true),
  ('y', -1, b.ord + 3, false, b.id in ('state','d-ernakulam','d-ernakulam-kochi','d-ernakulam-kochi-fort-kochi','d-ernakulam-kochi-fort-kochi-amaravathi')),
  ('2', 1 + (b.ord * 3) % 18, b.ord + 1, false, true)
) as x(key, day_offset, k_agenda, held, wanted)
where x.wanted;

insert into public.meetings (id, unit_id, title, starts_at, venue, agenda, agenda_notes, summary, status, minutes_recorded_at)
select md5('mt-' || m.unit_id || '-' || m.key)::uuid, m.unit_id, m.title,
  ((current_date + m.day_offset) + m.at_time) at time zone 'Asia/Kolkata',
  m.venue,
  array[p.items[(m.k_agenda % 5) + 1], p.items[((m.k_agenda + 1) % 5) + 1], p.items[((m.k_agenda + 2) % 5) + 1]],
  '{}',
  case when m.held then 'The secretary presented the report. Members discussed each agenda item and the committee agreed on the follow-up tasks listed below.' else '' end,
  (case when m.held then 'held' else 'scheduled' end)::public.meeting_status,
  case when m.held then ((current_date + m.day_offset) + m.at_time) at time zone 'Asia/Kolkata' end
from seed_m m join seed_pool p on p.level = m.level and p.kind = 'agenda';

-- Two tasks per committee; the second is always on its secretary.
insert into public.action_items (id, unit_id, meeting_id, title, assignee_id, due, status)
select md5('ac-' || s.id || '-' || i)::uuid, s.id,
  case when i = 0 then md5('mt-' || s.id || '-1')::uuid end,
  p.items[((s.ord + i) % 3) + 1],
  md5('member-p' || (select ss.person from seed_seats ss where ss.unit_id = s.id
     and ss.idx = case when i = 1 then 0 else ((s.ord + i + 1) % (select count(*) from seed_seats c where c.unit_id = s.id)) end))::uuid,
  current_date + (((s.ord * 5 + i * 9) % 22) - 7),
  (case (s.ord + i) % 4 when 0 then 'done' when 1 then 'in_progress' else 'open' end)::public.action_status
from seed_us s join seed_pool p on p.level = s.level and p.kind = 'task', generate_series(0, 1) i;

insert into public.action_items (id, unit_id, meeting_id, title, assignee_id, due, status) values
(md5('ac-d-ernakulam-kochi-fort-kochi-amaravathi-member')::uuid, 'd-ernakulam-kochi-fort-kochi-amaravathi', md5('mt-d-ernakulam-kochi-fort-kochi-amaravathi-1')::uuid, 'Collect membership fees from houses in Ward 2', md5('member-p324')::uuid, current_date + 5, 'open'),
(md5('ac-d-ernakulam-kochi-committee-member-1')::uuid, 'd-ernakulam-kochi', md5('mt-d-ernakulam-kochi-1')::uuid, 'Visit Fort Kochi branches about the house-visit campaign', md5('member-p308')::uuid, current_date + 4, 'open'),
(md5('ac-d-ernakulam-kochi-committee-member-2')::uuid, 'd-ernakulam-kochi', md5('mt-d-ernakulam-kochi-1')::uuid, 'Collect membership renewal figures from Palluruthy', md5('member-p308')::uuid, current_date + 9, 'open');
insert into public.circulars (id, from_unit_id, parent_id, subject, body, urgent, issued_at, due_by) values
(md5('cr-renewal')::uuid, 'state', null, 'Membership renewal: send district reports', 'All district committees should complete membership renewal in their areas and send a consolidated report with area-wise figures, new members enrolled, and members not renewed with reasons.', false, ((current_date + -6) + time '11:00') at time zone 'Asia/Kolkata', current_date + 8),
(md5('cr-renewal-ekm')::uuid, 'd-ernakulam', md5('cr-renewal')::uuid, 'Membership renewal: send district reports', 'All district committees should complete membership renewal in their areas and send a consolidated report with area-wise figures, new members enrolled, and members not renewed with reasons.', false, ((current_date + -5) + time '11:00') at time zone 'Asia/Kolkata', current_date + 5),
(md5('cr-renewal-kochi')::uuid, 'd-ernakulam-kochi', md5('cr-renewal-ekm')::uuid, 'Membership renewal: send district reports', 'All district committees should complete membership renewal in their areas and send a consolidated report with area-wise figures, new members enrolled, and members not renewed with reasons.', false, ((current_date + -4) + time '11:00') at time zone 'Asia/Kolkata', current_date + 3),
(md5('cr-renewal-tvm')::uuid, 'd-thiruvananthapuram', md5('cr-renewal')::uuid, 'Membership renewal: send district reports', 'All district committees should complete membership renewal in their areas and send a consolidated report with area-wise figures, new members enrolled, and members not renewed with reasons.', false, ((current_date + -5) + time '11:00') at time zone 'Asia/Kolkata', current_date + 6),
(md5('cr-booths')::uuid, 'state', null, 'Local body elections: form ward-level booth committees', 'Booth committees must be formed in every ward before the end of the month. District committees should confirm the schedule for each area and report any ward where a committee cannot be formed.', true, ((current_date + -2) + time '11:00') at time zone 'Asia/Kolkata', current_date + 5),
(md5('cr-relief')::uuid, 'state', null, 'Monsoon relief: coordinate volunteer teams', 'Districts should set up volunteer teams for relief camps, work with local bodies, and report the number of volunteers deployed.', false, ((current_date + -40) + time '11:00') at time zone 'Asia/Kolkata', current_date + -30),
(md5('cr-convention')::uuid, 'd-ernakulam', null, 'District cadre convention: confirm delegates', 'Each area committee should confirm the names of its delegates for the district cadre convention.', false, ((current_date + -3) + time '11:00') at time zone 'Asia/Kolkata', current_date + 4);
insert into public.circular_targets (circular_id, unit_id, status, note, responded_at) values
(md5('cr-renewal')::uuid, 'd-thiruvananthapuram', 'acknowledged', 'Passed on to area committees.', ((current_date - 5) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-renewal')::uuid, 'd-kollam', 'acknowledged', '', ((current_date - 4) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-renewal')::uuid, 'd-pathanamthitta', 'acted_on', 'Area-wise figures compiled and sent.', ((current_date - 2) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-renewal')::uuid, 'd-alappuzha', 'acknowledged', '', ((current_date - 4) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-renewal')::uuid, 'd-kottayam', 'pending', '', null),
(md5('cr-renewal')::uuid, 'd-idukki', 'acknowledged', '', ((current_date - 3) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-renewal')::uuid, 'd-ernakulam', 'acknowledged', 'Passed on to area committees.', ((current_date - 5) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-renewal')::uuid, 'd-thrissur', 'acted_on', 'Area-wise figures compiled and sent.', ((current_date - 2) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-renewal')::uuid, 'd-palakkad', 'acknowledged', '', ((current_date - 4) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-renewal')::uuid, 'd-malappuram', 'pending', '', null),
(md5('cr-renewal')::uuid, 'd-kozhikode', 'acknowledged', '', ((current_date - 4) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-renewal')::uuid, 'd-wayanad', 'acknowledged', '', ((current_date - 3) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-renewal')::uuid, 'd-kannur', 'acted_on', 'Area-wise figures compiled and sent.', ((current_date - 2) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-renewal')::uuid, 'd-kasaragod', 'acknowledged', '', ((current_date - 4) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-renewal-ekm')::uuid, 'd-ernakulam-kochi', 'acknowledged', 'Passed on to local committees.', ((current_date - 4) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-renewal-ekm')::uuid, 'd-ernakulam-kalamassery', 'acknowledged', '', ((current_date - 3) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-renewal-ekm')::uuid, 'd-ernakulam-aluva', 'acknowledged', '', ((current_date - 2) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-renewal-ekm')::uuid, 'd-ernakulam-tripunithura', 'pending', '', null),
(md5('cr-renewal-kochi')::uuid, 'd-ernakulam-kochi-fort-kochi', 'acknowledged', '', ((current_date - 3) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-renewal-kochi')::uuid, 'd-ernakulam-kochi-mattancherry', 'pending', '', null),
(md5('cr-renewal-kochi')::uuid, 'd-ernakulam-kochi-palluruthy', 'acknowledged', '', ((current_date - 3) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-renewal-kochi')::uuid, 'd-ernakulam-kochi-thoppumpady', 'pending', '', null),
(md5('cr-renewal-tvm')::uuid, 'd-thiruvananthapuram-thiruvananthapuram-city', 'acted_on', 'Membership registers verified.', ((current_date - 2) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-renewal-tvm')::uuid, 'd-thiruvananthapuram-neyyattinkara', 'acted_on', 'Membership registers verified.', ((current_date - 2) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-renewal-tvm')::uuid, 'd-thiruvananthapuram-attingal', 'pending', '', null),
(md5('cr-renewal-tvm')::uuid, 'd-thiruvananthapuram-nedumangad', 'pending', '', null),
(md5('cr-booths')::uuid, 'd-thiruvananthapuram', 'acknowledged', '', ((current_date - 1) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-booths')::uuid, 'd-kollam', 'pending', '', null),
(md5('cr-booths')::uuid, 'd-pathanamthitta', 'pending', '', null),
(md5('cr-booths')::uuid, 'd-alappuzha', 'pending', '', null),
(md5('cr-booths')::uuid, 'd-kottayam', 'acknowledged', '', ((current_date - 1) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-booths')::uuid, 'd-idukki', 'pending', '', null),
(md5('cr-booths')::uuid, 'd-ernakulam', 'pending', '', null),
(md5('cr-booths')::uuid, 'd-thrissur', 'pending', '', null),
(md5('cr-booths')::uuid, 'd-palakkad', 'acknowledged', '', ((current_date - 1) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-booths')::uuid, 'd-malappuram', 'pending', '', null),
(md5('cr-booths')::uuid, 'd-kozhikode', 'pending', '', null),
(md5('cr-booths')::uuid, 'd-wayanad', 'pending', '', null),
(md5('cr-booths')::uuid, 'd-kannur', 'acknowledged', '', ((current_date - 1) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-booths')::uuid, 'd-kasaragod', 'pending', '', null),
(md5('cr-relief')::uuid, 'd-thiruvananthapuram', 'acted_on', 'Volunteer teams deployed.', ((current_date - 33) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-relief')::uuid, 'd-kollam', 'acted_on', 'Volunteer teams deployed.', ((current_date - 33) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-relief')::uuid, 'd-pathanamthitta', 'acted_on', 'Volunteer teams deployed.', ((current_date - 33) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-relief')::uuid, 'd-alappuzha', 'acted_on', 'Volunteer teams deployed.', ((current_date - 33) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-relief')::uuid, 'd-kottayam', 'acted_on', 'Volunteer teams deployed.', ((current_date - 33) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-relief')::uuid, 'd-idukki', 'acted_on', 'Volunteer teams deployed.', ((current_date - 33) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-relief')::uuid, 'd-ernakulam', 'acted_on', 'Volunteer teams deployed.', ((current_date - 33) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-relief')::uuid, 'd-thrissur', 'acted_on', 'Volunteer teams deployed.', ((current_date - 33) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-relief')::uuid, 'd-palakkad', 'acted_on', 'Volunteer teams deployed.', ((current_date - 33) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-relief')::uuid, 'd-malappuram', 'acted_on', 'Volunteer teams deployed.', ((current_date - 33) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-relief')::uuid, 'd-kozhikode', 'acted_on', 'Volunteer teams deployed.', ((current_date - 33) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-relief')::uuid, 'd-wayanad', 'acted_on', 'Volunteer teams deployed.', ((current_date - 33) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-relief')::uuid, 'd-kannur', 'acted_on', 'Volunteer teams deployed.', ((current_date - 33) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-relief')::uuid, 'd-kasaragod', 'acted_on', 'Volunteer teams deployed.', ((current_date - 33) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-convention')::uuid, 'd-ernakulam-kochi', 'acted_on', 'Delegate list sent.', ((current_date - 1) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-convention')::uuid, 'd-ernakulam-kalamassery', 'acknowledged', '', ((current_date - 2) + time '11:00') at time zone 'Asia/Kolkata'),
(md5('cr-convention')::uuid, 'd-ernakulam-aluva', 'pending', '', null),
(md5('cr-convention')::uuid, 'd-ernakulam-tripunithura', 'pending', '', null);
insert into public.membership_applications (kind, full_name, age, phone, occupation, locality, branch_id, submitted_at, recommended_by, membership_number) values
('join', 'Aswathy K. R.', 24, '+91 50000 00318', 'Nurse', 'Amaravathi, Ward 2', 'd-ernakulam-kochi-fort-kochi-amaravathi', ((current_date - 1) + time '10:30') at time zone 'Asia/Kolkata', 'Branch members of Amaravathi', ''),
('join', 'Rahul P. S.', 29, '+91 50000 00507', 'Fish worker', 'Veli', 'd-ernakulam-kochi-fort-kochi-veli', ((current_date - 3) + time '10:30') at time zone 'Asia/Kolkata', 'Two members of Veli branch', ''),
('renew', 'Sherin Thomas', 41, '+91 50000 00226', 'Teacher', 'Amaravathi, Ward 3', 'd-ernakulam-kochi-fort-kochi-amaravathi', ((current_date - 4) + time '10:30') at time zone 'Asia/Kolkata', '', 'EKM-FK-0412'),
('join', 'Nikhil Raj', 22, '+91 50000 00894', 'Student', 'Vanchiyoor', 'd-thiruvananthapuram-thiruvananthapuram-city-vanchiyoor-vanchiyoor-north', ((current_date - 2) + time '10:30') at time zone 'Asia/Kolkata', 'Local committee member', '');
update public.members set phone = '919000000001' where id = md5('member-p0')::uuid;
update public.members set phone = '919000000002' where id = md5('member-p296')::uuid;
update public.members set phone = '919000000003' where id = md5('member-p307')::uuid;
update public.members set phone = '919000000004' where id = md5('member-p316')::uuid;
update public.members set phone = '919000000005' where id = md5('member-p323')::uuid;
update public.members set phone = '919000000006' where id = md5('member-p324')::uuid;
update public.members set phone = '919000000007' where id = md5('member-p308')::uuid;
