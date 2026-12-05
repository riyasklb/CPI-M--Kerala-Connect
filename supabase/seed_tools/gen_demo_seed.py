"""Builds the SQL seed from the app's sample organisation.

A line-by-line port of lib/organisation/data/org_sample_data.dart, so the
database holds the same committees, people, meetings, tasks and circulars
the app showed in demo mode. Dates are written relative to the day the seed
runs (current_date), in Indian time.
"""
import re
import uuid

NS = uuid.UUID('6f1c2d0e-3b5a-4c8e-9d7f-1a2b3c4d5e6f')


def uid(key):
    return str(uuid.uuid5(NS, key))


def slug(s):
    return re.sub(r'[^a-z0-9]+', '-', s.lower())


LEVELS = ['state', 'district', 'area', 'local', 'branch']
LEVEL_TITLE = {'state': 'State Committee', 'district': 'District Committee',
               'area': 'Area Committee', 'local': 'Local Committee', 'branch': 'Branch'}

DISTRICTS = [
    ('Thiruvananthapuram', ['Thiruvananthapuram City', 'Neyyattinkara', 'Attingal', 'Nedumangad']),
    ('Kollam', ['Kollam', 'Karunagappally', 'Punalur']),
    ('Pathanamthitta', ['Pathanamthitta', 'Thiruvalla', 'Adoor']),
    ('Alappuzha', ['Alappuzha', 'Cherthala', 'Kayamkulam']),
    ('Kottayam', ['Kottayam', 'Changanassery', 'Pala']),
    ('Idukki', ['Thodupuzha', 'Kattappana', 'Munnar']),
    ('Ernakulam', ['Kochi', 'Kalamassery', 'Aluva', 'Tripunithura']),
    ('Thrissur', ['Thrissur', 'Chalakudy', 'Kodungallur']),
    ('Palakkad', ['Palakkad', 'Ottapalam', 'Chittur']),
    ('Malappuram', ['Malappuram', 'Manjeri', 'Tirur']),
    ('Kozhikode', ['Kozhikode', 'Vadakara', 'Koyilandy']),
    ('Wayanad', ['Kalpetta', 'Mananthavady', 'Sulthan Bathery']),
    ('Kannur', ['Kannur', 'Thalassery', 'Payyanur']),
    ('Kasaragod', ['Kasaragod', 'Kanhangad', 'Nileshwar']),
]
LOCALS = {
    'Kochi': ['Fort Kochi', 'Mattancherry', 'Palluruthy', 'Thoppumpady'],
    'Thiruvananthapuram City': ['Pettah', 'Vanchiyoor', 'Kowdiar'],
}
BRANCHES = {
    'Fort Kochi': ['Amaravathi', 'Veli', 'Beach Road'],
    'Mattancherry': ['Bazaar Road', 'Chakkamadam'],
    'Vanchiyoor': ['Vanchiyoor North', 'Vanchiyoor South'],
}
GIVEN = [
    'Anil', 'Bindu', 'Sureshan', 'Lekha', 'Vinod', 'Sreeja', 'Manoj', 'Deepa',
    'Pradeep', 'Ambika', 'Sajeev', 'Reshmi', 'Gopakumar', 'Nisha', 'Bijoy',
    'Sindhu', 'Harikumar', 'Anjana', 'Shibu', 'Prasanna', 'Jayan', 'Latha',
    'Faisal', 'Jaseena', 'Shaji', 'Mini', 'Sudheesh', 'Beena', 'Ajith', 'Remya',
    'Santhosh', 'Divya', 'Unnikrishnan', 'Sabitha', 'Anoop', 'Smitha', 'Sujith',
    'Preetha', 'Vineeth', 'Jisha', 'Salim', 'Rasheeda', 'Shinoj', 'Maya',
    'Dileep', 'Saritha', 'Rejith', 'Bincy', 'Midhun', 'Athira', 'Sanal',
    'Jyothi', 'Nizar', 'Sumayya', 'Jomon', 'Neethu', 'Shalini', 'Arun',
    'Haridas', 'Sobhana',
]
INITIALS = ['K.', 'P.', 'M.', 'C.', 'T.', 'V.', 'A.', 'N.',
            'S.', 'E.', 'K. P.', 'P. K.', 'M. K.', 'V. K.', 'T. K.', 'C. P.']
OCCUPATIONS = [
    'Teacher', 'Farmer', 'Advocate', 'Nurse', 'Trade union worker',
    'Fish worker', 'Coir worker', 'Engineer', 'Shop owner',
    'Retired government employee', 'Cashew worker', 'Auto-rickshaw driver',
    'Doctor', 'Journalist', 'Cooperative bank employee', 'Student',
]
AGENDA = {
    'state': ['Report on the political situation', 'Review of district committee reports',
              'Membership renewal progress', 'Preparations for local body elections',
              'Campaign and outreach plan for the quarter'],
    'district': ['Report from the State Committee meeting', 'Area-wise membership renewal review',
                 'Organising the district cadre convention',
                 'Review of elected representatives’ work', 'Fund collection status'],
    'area': ['Report from the District Committee', 'Local committee reports',
             'House-visit campaign schedule', 'Issues raised by the public',
             'Mass organisation activities'],
    'local': ['Report from the Area Committee', 'Branch meeting reports',
              'Ward-level public issues', 'Membership fee collection', 'Upcoming programmes'],
    'branch': ['Report from the Local Committee', 'Membership fee collection',
               'House visits in the ward', 'Local issues to take up', 'Study class'],
}
TASKS = {
    'state': ['Consolidate district-wise membership renewal report',
              'Circulate campaign guidelines to district committees',
              'Finalise the state convention schedule'],
    'district': ['Collect area-wise membership renewal figures',
                 'Organise the district cadre convention',
                 'Send the monthly report to the State Committee'],
    'area': ['Verify local committee membership registers',
             'Prepare the house-visit campaign schedule',
             'Send the monthly report to the District Committee'],
    'local': ['Collect branch reports for the Area Committee',
              'Book a venue for the general body meeting',
              'Follow up on ward-level public complaints'],
    'branch': ['Collect membership fees', 'Complete house visits in the ward',
               'Distribute party publications'],
}
MINUTES = ('The secretary presented the report. Members discussed each agenda item '
           'and the committee agreed on the follow-up tasks listed below.')
DEMO_UNITS = ['state', 'd-ernakulam', 'd-ernakulam-kochi', 'd-ernakulam-kochi-fort-kochi',
              'd-ernakulam-kochi-fort-kochi-amaravathi']
MEETING_TIME = {'state': '10:00', 'district': '10:30', 'area': '15:00', 'local': '17:30', 'branch': '19:00'}

units = {}      # id -> dict (insertion ordered)
order = {}
members = {}    # pid -> dict
people = 0


def person():
    global people
    i = people
    people += 1
    m = {
        'pid': f'p{i}',
        'id': uid(f'member-p{i}'),
        'name': f'{INITIALS[(i * 7 + i // len(GIVEN)) % len(INITIALS)]} {GIVEN[i % len(GIVEN)]}',
        'occupation': OCCUPATIONS[(i * 5) % len(OCCUPATIONS)],
        'since': 1984 + (i * 13) % 38,
        # 915... is not an Indian mobile range, so these can never reach a real phone.
        'phone': f'915{i:09d}',
        'home': None,
    }
    members[m['pid']] = m
    return m


def spread(r):
    return (len(order) * 7919 + 13) % r


def make_unit(uid_, name, level, place, parent=None, membership=0):
    size, secretariat = {'state': (16, 5), 'district': (11, 4), 'area': (9, 0),
                         'local': (7, 0), 'branch': (11, 0)}[level]
    seats = [(person()['pid'], 'secretary')]
    for _ in range(secretariat):
        seats.append((person()['pid'], 'secretariat'))
    while len(seats) < size:
        seats.append((person()['pid'], 'member'))
    u = {'id': uid_, 'name': name, 'level': level, 'place': place, 'parent': parent,
         'seats': seats, 'reported': len(seats) if level == 'branch' else membership}
    order[uid_] = len(order)
    units[uid_] = u
    if parent is not None:
        units[parent]['seats'].append((seats[0][0], 'member'))
    if level == 'branch':
        for pid, _ in seats:
            members[pid]['home'] = uid_
    return u


make_unit('state', 'Kerala State Committee', 'state', 'Kerala')
for dname, areas in DISTRICTS:
    d = make_unit(f'd-{slug(dname)}', f'{dname} District Committee', 'district', dname, 'state')
    for aname in areas:
        a = make_unit(f"{d['id']}-{slug(aname)}", f'{aname} Area Committee', 'area', aname,
                      d['id'], 2400 + spread(5600))
        for lname in LOCALS.get(aname, []):
            loc = make_unit(f"{a['id']}-{slug(lname)}", f'{lname} Local Committee', 'local', lname,
                            a['id'], 280 + spread(600))
            for bname in BRANCHES.get(lname, []):
                make_unit(f"{loc['id']}-{slug(bname)}", f'{bname} Branch', 'branch', bname, loc['id'])


def venue(u):
    return {'state': 'AKG Centre, Thiruvananthapuram',
            'district': f"{u['place']} District Committee office",
            'area': f"{u['place']} Area Committee office",
            'local': f"{u['place']} Local Committee office",
            'branch': f"Community hall, {u['place']}"}[u['level']]


def agenda(level, k):
    pool = AGENDA[level]
    return [pool[(k + i) % len(pool)] for i in range(3)]


meetings = []   # dicts
actions = []
for u in units.values():
    k = order[u['id']]
    lvl = u['level']
    title = f"{LEVEL_TITLE[lvl]} meeting"
    last_held = 4 + (k * 5) % 24
    def add_meeting(key, offset, ag, held):
        meetings.append({'key': f"mt-{u['id']}-{key}", 'unit': u['id'], 'title': title,
                         'offset': offset, 'time': MEETING_TIME[lvl], 'venue': venue(u),
                         'agenda': ag, 'held': held})
    if LEVELS.index(lvl) <= LEVELS.index('area'):
        add_meeting('0', -(last_held + 30), agenda(lvl, k + 2), True)
    add_meeting('1', -last_held, agenda(lvl, k), True)
    if u['id'] in DEMO_UNITS:
        add_meeting('y', -1, agenda(lvl, k + 3), False)
    add_meeting('2', 1 + (k * 3) % 18, agenda(lvl, k + 1), False)

for u in units.values():
    k = order[u['id']]
    pool = TASKS[u['level']]
    seats = u['seats']
    for i in range(2):
        n = k + i
        actions.append({
            'key': f"ac-{u['id']}-{i}", 'unit': u['id'], 'title': pool[n % len(pool)],
            'assignee': seats[0][0] if i == 1 else seats[(n + 1) % len(seats)][0],
            'due': ((k * 5 + i * 9) % 22) - 7,
            'status': {0: 'done', 1: 'in_progress'}.get(n % 4, 'open'),
            'meeting': f"mt-{u['id']}-1" if i == 0 else None,
        })

amaravathi = 'd-ernakulam-kochi-fort-kochi-amaravathi'
kochi = 'd-ernakulam-kochi'
shaji = next(pid for pid, r in units[amaravathi]['seats'] if r == 'member')
pradeep = next(pid for pid, r in units[kochi]['seats'] if r == 'member')
actions.append({'key': f'ac-{amaravathi}-member', 'unit': amaravathi,
                'title': 'Collect membership fees from houses in Ward 2', 'assignee': shaji,
                'due': 5, 'status': 'open', 'meeting': f'mt-{amaravathi}-1'})
actions.append({'key': f'ac-{kochi}-committee-member-1', 'unit': kochi,
                'title': 'Visit Fort Kochi branches about the house-visit campaign',
                'assignee': pradeep, 'due': 4, 'status': 'open', 'meeting': f'mt-{kochi}-1'})
actions.append({'key': f'ac-{kochi}-committee-member-2', 'unit': kochi,
                'title': 'Collect membership renewal figures from Palluruthy',
                'assignee': pradeep, 'due': 9, 'status': 'open', 'meeting': f'mt-{kochi}-1'})

# ---------------------------------------------------------------- circulars
def kids(uid_):
    return [x['id'] for x in units.values() if x['parent'] == uid_]


districts = kids('state')
ekm, tvm = 'd-ernakulam', 'd-thiruvananthapuram'
ekm_areas, tvm_areas, kochi_locals = kids(ekm), kids(tvm), kids(kochi)
P = ('pending', None, '')


def reply(status, days_ago, note=''):
    return (status, days_ago, note)


RENEWAL_TITLE = 'Membership renewal: send district reports'
RENEWAL_BODY = ('All district committees should complete membership renewal in '
                'their areas and send a consolidated report with area-wise figures, '
                'new members enrolled, and members not renewed with reasons.')
circulars = []


def circ(key, frm, title, body, issued, due, targets, responses, urgent=False, parent=None):
    circulars.append({'key': key, 'from': frm, 'title': title, 'body': body, 'issued': issued,
                      'due': due, 'targets': targets, 'responses': responses,
                      'urgent': urgent, 'parent': parent})


r = {}
for i, d in enumerate(districts):
    r[d] = {0: reply('acknowledged', 5 - i % 3), 1: reply('acknowledged', 5 - i % 3),
            2: reply('acted_on', 2, 'Area-wise figures compiled and sent.'),
            3: reply('acknowledged', 4)}.get(i % 5, P)
r[ekm] = reply('acknowledged', 5, 'Passed on to area committees.')
r[tvm] = reply('acknowledged', 5, 'Passed on to area committees.')
circ('cr-renewal', 'state', RENEWAL_TITLE, RENEWAL_BODY, -6, 8, districts, r)

r = {a: (reply('acknowledged', 4 - i) if i < 3 else P) for i, a in enumerate(ekm_areas)}
r[kochi] = reply('acknowledged', 4, 'Passed on to local committees.')
circ('cr-renewal-ekm', ekm, RENEWAL_TITLE, RENEWAL_BODY, -5, 5, ekm_areas, r, parent='cr-renewal')

r = {x: (reply('acknowledged', 3) if i % 2 == 0 else P) for i, x in enumerate(kochi_locals)}
circ('cr-renewal-kochi', kochi, RENEWAL_TITLE, RENEWAL_BODY, -4, 3, kochi_locals, r,
     parent='cr-renewal-ekm')

r = {x: (reply('acted_on', 2, 'Membership registers verified.') if i < 2 else P)
     for i, x in enumerate(tvm_areas)}
circ('cr-renewal-tvm', tvm, RENEWAL_TITLE, RENEWAL_BODY, -5, 6, tvm_areas, r, parent='cr-renewal')

r = {d: (reply('acknowledged', 1) if i % 4 == 0 else P) for i, d in enumerate(districts)}
circ('cr-booths', 'state', 'Local body elections: form ward-level booth committees',
     'Booth committees must be formed in every ward before the end of '
     'the month. District committees should confirm the schedule for each '
     'area and report any ward where a committee cannot be formed.',
     -2, 5, districts, r, urgent=True)

r = {d: reply('acted_on', 33, 'Volunteer teams deployed.') for d in districts}
circ('cr-relief', 'state', 'Monsoon relief: coordinate volunteer teams',
     'Districts should set up volunteer teams for relief camps, work '
     'with local bodies, and report the number of volunteers deployed.',
     -40, -30, districts, r)

r = {a: {0: reply('acted_on', 1, 'Delegate list sent.'), 1: reply('acknowledged', 2)}.get(i, P)
     for i, a in enumerate(ekm_areas)}
circ('cr-convention', ekm, 'District cadre convention: confirm delegates',
     'Each area committee should confirm the names of its delegates '
     'for the district cadre convention.', -3, 4, ekm_areas, r)

FK = 'd-ernakulam-kochi-fort-kochi'
VN = 'd-thiruvananthapuram-thiruvananthapuram-city-vanchiyoor'
applications = [
    ('join', 'Aswathy K. R.', 24, '+91 50000 00318', 'Nurse', 'Amaravathi, Ward 2',
     f'{FK}-amaravathi', 1, 'Branch members of Amaravathi', ''),
    ('join', 'Rahul P. S.', 29, '+91 50000 00507', 'Fish worker', 'Veli',
     f'{FK}-veli', 3, 'Two members of Veli branch', ''),
    ('renew', 'Sherin Thomas', 41, '+91 50000 00226', 'Teacher', 'Amaravathi, Ward 3',
     f'{FK}-amaravathi', 4, '', 'EKM-FK-0412'),
    ('join', 'Nikhil Raj', 22, '+91 50000 00894', 'Student', 'Vanchiyoor',
     f'{VN}-vanchiyoor-north', 2, 'Local committee member', ''),
]

# The seven demo logins (test numbers) are these people.
logins = {
    '919000000001': units['state']['seats'][0][0],
    '919000000002': units['d-ernakulam']['seats'][0][0],
    '919000000003': units[kochi]['seats'][0][0],
    '919000000004': units[FK]['seats'][0][0],
    '919000000005': units[amaravathi]['seats'][0][0],
    '919000000006': shaji,
    '919000000007': pradeep,
}
for phone, pid in logins.items():
    members[pid]['phone'] = phone


# ---------------------------------------------------------------- SQL output
def q(s):
    return 'null' if s is None else "'" + str(s).replace("'", "''") + "'"


def arr(items):
    return 'array[' + ', '.join(q(x) for x in items) + ']::text[]' if items else "'{}'::text[]"


def ts(offset, hhmm):
    return f"((current_date + {offset}) + time '{hhmm}') at time zone 'Asia/Kolkata'"


out = []
out.append('-- Generated by gen_seed.py from the app\'s sample organisation. Fictional people.')
out.append('delete from public.circular_targets; delete from public.circulars;')
out.append('delete from public.action_items; delete from public.meetings;')
out.append('delete from public.membership_applications; delete from public.volunteer_signups;')
out.append('delete from public.public_issues; delete from public.seats;')
out.append('delete from public.members; delete from public.units;')

out.append('insert into public.units (id, parent_id, level, name, place, reported_membership, is_demo) values')
out.append(',\n'.join(
    f"({q(u['id'])}, {q(u['parent'])}, '{u['level']}', {q(u['name'])}, {q(u['place'])}, {u['reported']}, true)"
    for u in units.values()) + ';')

out.append('insert into public.members (id, full_name, phone, occupation, member_since, home_branch_id, membership_number, is_demo) values')
out.append(',\n'.join(
    f"({q(m['id'])}, {q(m['name'])}, {q(m['phone'])}, {q(m['occupation'])}, {m['since']}, {q(m['home'])}, {q('KL-' + m['pid'].upper().replace('P', '') .zfill(5))}, true)"
    for m in members.values()) + ';')

seat_rows = []
for u in units.values():
    seen = set()
    for pid, role in u['seats']:
        if pid in seen:
            continue
        seen.add(pid)
        seat_rows.append(f"({q(u['id'])}, {q(members[pid]['id'])}, '{role}')")
out.append('insert into public.seats (unit_id, member_id, role) values')
out.append(',\n'.join(seat_rows) + ';')

out.append('insert into public.meetings (id, unit_id, title, starts_at, venue, agenda, agenda_notes, summary, status, minutes_recorded_at) values')
rows = []
for m in meetings:
    held = m['held']
    rows.append(
        f"({q(uid(m['key']))}, {q(m['unit'])}, {q(m['title'])}, {ts(m['offset'], m['time'])}, "
        f"{q(m['venue'])}, {arr(m['agenda'])}, '{{}}'::text[], {q(MINUTES if held else '')}, "
        f"'{'held' if held else 'scheduled'}', {ts(m['offset'], m['time']) if held else 'null'})")
out.append(',\n'.join(rows) + ';')

out.append('insert into public.action_items (id, unit_id, meeting_id, title, assignee_id, due, status) values')
out.append(',\n'.join(
    f"({q(uid(a['key']))}, {q(a['unit'])}, {q(uid(a['meeting'])) if a['meeting'] else 'null'}, "
    f"{q(a['title'])}, {q(members[a['assignee']]['id'])}, current_date + {a['due']}, '{a['status']}')"
    for a in actions) + ';')

out.append('insert into public.circulars (id, from_unit_id, parent_id, subject, body, urgent, issued_at, due_by) values')
out.append(',\n'.join(
    f"({q(uid(c['key']))}, {q(c['from'])}, {q(uid(c['parent'])) if c['parent'] else 'null'}, "
    f"{q(c['title'])}, {q(c['body'])}, {'true' if c['urgent'] else 'false'}, "
    f"{ts(c['issued'], '11:00')}, current_date + {c['due']})"
    for c in circulars) + ';')

rows = []
for c in circulars:
    for t in c['targets']:
        status, ago, note = c['responses'].get(t, P)
        rows.append(f"({q(uid(c['key']))}, {q(t)}, '{status}', {q(note)}, "
                    f"{ts(-ago, '11:00') if ago is not None else 'null'})")
out.append('insert into public.circular_targets (circular_id, unit_id, status, note, responded_at) values')
out.append(',\n'.join(rows) + ';')

out.append('insert into public.membership_applications (kind, full_name, age, phone, occupation, locality, branch_id, submitted_at, recommended_by, membership_number) values')
out.append(',\n'.join(
    f"('{k}', {q(n)}, {age}, {q(ph)}, {q(occ)}, {q(loc)}, {q(br)}, {ts(-ago, '10:30')}, {q(rec)}, {q(num)})"
    for k, n, age, ph, occ, loc, br, ago, rec, num in applications) + ';')

sql = '\n'.join(out) + '\n'
open('/home/claude/seed/seed.sql', 'w').write(sql)

print('units', len(units), 'members', len(members), 'seats', len(seat_rows),
      'meetings', len(meetings), 'actions', len(actions), 'circulars', len(circulars),
      'bytes', len(sql))
for phone, pid in logins.items():
    m = members[pid]
    print(phone, m['name'])


# ====================================================================
# Compact version: unit list + rules, expanded inside Postgres.
# ====================================================================
def compact_sql():
    L = []
    L.append("-- Demo organisation (fictional people), expanded from the same rules as the")
    L.append("-- app's sample data: lib/organisation/data/org_sample_data.dart.")
    L.append("delete from public.circular_targets; delete from public.circulars;")
    L.append("delete from public.action_items; delete from public.meetings;")
    L.append("delete from public.membership_applications; delete from public.volunteer_signups;")
    L.append("delete from public.public_issues; delete from public.seats;")
    L.append("delete from public.members; delete from public.units;")
    L.append("create temp table seed_u (ord int primary key, id text, parent text, level public.org_level, name text, place text, reported int) on commit drop;")
    L.append("insert into seed_u values")
    L.append(',\n'.join(
        f"({order[u['id']]}, {q(u['id'])}, {q(u['parent'])}, '{u['level']}', {q(u['name'])}, {q(u['place'])}, {u['reported']})"
        for u in units.values()) + ';')
    L.append("""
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
""")
    # Extra tasks, circulars and applications: written out.
    extra = [a for a in actions if a['key'].endswith('-member') or 'committee-member' in a['key']]
    L.append("insert into public.action_items (id, unit_id, meeting_id, title, assignee_id, due, status) values")
    L.append(',\n'.join(
        f"(md5({q(a['key'])})::uuid, {q(a['unit'])}, md5({q(a['meeting'])})::uuid, {q(a['title'])}, "
        f"md5({q('member-' + a['assignee'])})::uuid, current_date + {a['due']}, '{a['status']}')"
        for a in extra) + ';')
    L.append("insert into public.circulars (id, from_unit_id, parent_id, subject, body, urgent, issued_at, due_by) values")
    L.append(',\n'.join(
        f"(md5({q(c['key'])})::uuid, {q(c['from'])}, {('md5(' + q(c['parent']) + ')::uuid') if c['parent'] else 'null'}, "
        f"{q(c['title'])}, {q(c['body'])}, {'true' if c['urgent'] else 'false'}, "
        f"((current_date + {c['issued']}) + time '11:00') at time zone 'Asia/Kolkata', current_date + {c['due']})"
        for c in circulars) + ';')
    rows = []
    for c in circulars:
        for t in c['targets']:
            status, ago, note = c['responses'].get(t, P)
            when = f"((current_date - {ago}) + time '11:00') at time zone 'Asia/Kolkata'" if ago is not None else 'null'
            rows.append(f"(md5({q(c['key'])})::uuid, {q(t)}, '{status}', {q(note)}, {when})")
    L.append("insert into public.circular_targets (circular_id, unit_id, status, note, responded_at) values")
    L.append(',\n'.join(rows) + ';')
    L.append("insert into public.membership_applications (kind, full_name, age, phone, occupation, locality, branch_id, submitted_at, recommended_by, membership_number) values")
    L.append(',\n'.join(
        f"('{k}', {q(n)}, {age}, {q(ph)}, {q(occ)}, {q(loc)}, {q(br)}, ((current_date - {ago}) + time '10:30') at time zone 'Asia/Kolkata', {q(rec)}, {q(num)})"
        for k, n, age, ph, occ, loc, br, ago, rec, num in applications) + ';')
    # The seven demo logins.
    for phone, pid in logins.items():
        L.append(f"update public.members set phone = '{phone}' where id = md5('member-{pid}')::uuid;")
    return '\n'.join(L) + '\n'


csql = compact_sql()
open('/home/claude/seed/seed_compact.sql', 'w').write(csql)
print('compact bytes', len(csql))

# Fingerprints to compare with the database afterwards.
import hashlib
def h(s): return hashlib.md5(s.encode()).hexdigest()
mem_fp = h('\n'.join(f"{m['name']}|{m['phone']}|{m['occupation']}|{m['since']}|{m['home'] or ''}"
                     for m in sorted(members.values(), key=lambda m: int(m['pid'][1:]))))
seat_list = []
for u in units.values():
    for pid, role in u['seats']:
        seat_list.append(f"{u['id']}|{int(pid[1:])}|{role}")
seat_fp = h('\n'.join(sorted(seat_list)))
act_fp = h('\n'.join(sorted(f"{a['unit']}|{a['title']}|{int(a['assignee'][1:])}|{a['due']}|{a['status']}" for a in actions)))
mt_fp = h('\n'.join(sorted(f"{m['unit']}|{m['title']}|{m['offset']}|{'/'.join(m['agenda'])}|{'held' if m['held'] else 'scheduled'}" for m in meetings)))
print('fp members', mem_fp); print('fp seats', seat_fp); print('fp actions', act_fp); print('fp meetings', mt_fp)
