"""Imports roll PDFs queued from the app (roll_import_jobs).

Runs in GitHub Actions (.github/workflows/import-rolls.yml) with two secrets:
SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY. For each queued job it downloads
the PDF from the private 'electoral-rolls' bucket, reads the cover and every
voter card (with OCR when the pages are pictures, see ocr_roll.py), checks the
count against the roll's own totals, groups families, and calls import_roll() which saves everything in one transaction.

Logs show job ids, booth numbers and counts only, never names: Actions logs
can be visible to anyone with access to the repository.

Offline check: python3 -I import_worker.py --dry-run roll.pdf
"""
import json, os, re, sys, tempfile, time
from collections import Counter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from parse_roll import parse_voters      # noqa: E402
from roll_cover import parse_cover       # noqa: E402
from households import group             # noqa: E402
import ocr_roll                         # noqa: E402

BUCKET = 'electoral-rolls'
FILE_RE = re.compile(r'(\d{4})-(?:[A-Z]+-)?EROLLGEN-S11-(\d+)-([A-Za-z]+)-([A-Za-z]+)-(Revision\d+)?-?([A-Z]{3})-(\d+)-W[IO]\.pdf$')
REL = {'father', 'mother', 'husband', 'wife', 'other'}


class RollProblem(Exception):
    """The roll could not be read safely; nothing is loaded."""


def file_facts(file_name):
    """Year, roll type, revision and language from an ECI file name."""
    m = FILE_RE.search(file_name)
    if not m:
        return {}
    year, _ac, kind, roll, revision, lang, _part = m.groups()
    return {
        'roll_type': f"{kind} {re.sub(r'Roll$', ' Roll', roll)} {year}".replace('  ', ' '),
        'revision_label': revision,
        'language': {'MAL': 'Malayalam', 'ENG': 'English'}.get(lang, lang),
    }


NOT_READ = 'പേര് വായിക്കാനായില്ല'          # "the name could not be read"
WORDS = {'voter ID': 'voter ID', 'name': 'name', 'age': 'age', 'gender': 'gender', 'house_raw': 'house',
         'relation_type': 'relation'}


def _serials(items, most=12):
    s = [str(p['serial']) for p in items]
    return ', '.join(s[:most]) + (f' and {len(s) - most} more' if len(s) > most else '')


def _genders(cover, voters):
    """Fills genders the roll does not print, only where there is one possible
    answer: a husband's name is printed for women, a wife's for men, and what
    is left when the roll's own totals are short of one gender only."""
    for v in voters:
        if not v['gender']:
            v['gender'] = {'husband': 'female', 'wife': 'male'}.get(v['relation_type'])
    left = [v for v in voters if not v['gender']]
    have = Counter(v['gender'] for v in voters)
    short = {k: (cover.get(k) or 0) - have[k] for k in ('male', 'female', 'third_gender')}
    short = {k: n for k, n in short.items() if n}
    if left and len(short) == 1 and next(iter(short.values())) == len(left):
        for v in left:
            v['gender'] = next(iter(short))


def _settle(cover, voters, problems, notes):
    """Picture rolls: a whole booth is not held back by a few fields. What the
    roll does not print, and up to 1 in 100 entries with something unreadable,
    is left empty and named in the note. Returns what still stops the roll."""
    by = {v['serial']: v for v in voters}
    # The same voter ID twice means that one of the two was misread.
    seen = Counter(v['epic'] for v in voters)
    for v in voters:
        if seen[v['epic']] > 1 and re.fullmatch(r'[A-Z]{3}\d{7}', v['epic'] or ''):
            p = next((p for p in problems if p['serial'] == v['serial']), None)
            if p is None:
                p = {'serial': v['serial'], 'page': v['page'], 'missing': [], 'not_printed': []}
                problems.append(p)
            p['missing'].append('voter ID')
    unread = [(p, [k for k in p['missing'] if k not in p['not_printed']]) for p in problems]
    unread = [(p, ks) for p, ks in unread if ks]
    if len(unread) > max(5, cover['total'] // 100) or any(p['serial'] not in by for p, _ in unread):
        return [{**p, 'missing': ks} for p, ks in unread]
    for p, ks in unread:
        if 'voter ID' in ks:
            by[p['serial']]['epic'] = None
        if 'name' in ks:
            by[p['serial']]['name'] = NOT_READ
    _genders(cover, voters)
    cut = [p for p in problems if {'age', 'gender'} & set(p['not_printed'])]
    if cut:
        none = sum(1 for p in cut if not by[p['serial']]['gender'])
        notes.append(('1 voter has' if len(cut) == 1 else f'{len(cut)} voters have')
                     + f' no age or gender printed on the roll, because the text is too long for the card (serial {_serials(cut)}).'
                     + (f' The gender of {none} of them is not known.' if none else ''))
    unread = [(p, [k for k in ks if k != 'gender' or not by[p['serial']]['gender']]) for p, ks in unread]
    unread = [(p, ks) for p, ks in unread if ks]
    if unread:
        notes.append('Please check with the roll: ' + '; '.join(
            f"serial {p['serial']} ({', '.join(WORDS.get(k, k) for k in ks)})" for p, ks in unread) + '.')
    return []


def build_payload(pdf_path, file_name):
    # Final rolls on the Election Commission site are pictures without text.
    pictures = not ocr_roll.has_text(pdf_path)
    voters, problems, deleted = [], [], []
    if pictures:
        cover, voters, deleted, problems = ocr_roll.read_roll(pdf_path)
    else:
        cover = parse_cover(pdf_path)
    if pictures and not cover.get('part_number'):
        m = FILE_RE.search(file_name)       # named by the Election Commission itself
        cover['part_number'] = int(m.group(7)) if m else None
    if not cover.get('total') or not cover.get('ac_number') or not cover.get('part_number'):
        raise RollProblem('Could not read the roll cover (constituency, booth or totals).')
    if not pictures:
        voters, problems = parse_voters(pdf_path)
    notes = []
    if pictures:
        problems = _settle(cover, voters, problems, notes)
        notes.append('Names were read from page pictures, so some spellings can be wrong.')
        if deleted:
            notes.append(f'{len(deleted)} deleted {"entry" if len(deleted) == 1 else "entries"} left out.')
    else:
        # Entries whose age/gender line is not printed on the roll (not a reading
        # error): age stays blank.
        unprinted = [p for p in problems if not set(p['missing']) - set(p['not_printed'])]
        problems = [p for p in problems if p not in unprinted]
        if unprinted:
            _genders(cover, voters)
            for k, word in (('age', 'age'), ('house_raw', 'house')):
                some = [p for p in unprinted if k in p['missing']]
                if some:
                    notes.append(f"Serial {_serials(some)}: {word} not printed on the roll.")
    # A few house numbers are typed with Malayalam digits; the database needs 0-9.
    digits = str.maketrans('൦൧൨൩൪൫൬൭൮൯', '0123456789')
    for v in voters:
        for k in ('house_raw', 'house_no', 'house_name'):
            if v[k]:
                v[k] = v[k].translate(digits)
    g = Counter(v['gender'] for v in voters)
    # Deleted entries keep their serial number on the roll but are not voters.
    serials = sorted(v['serial'] or 0 for v in voters + deleted)
    # Voters whose gender is not printed are the only difference allowed, and
    # they have to make up the roll's own totals exactly.
    short = [(cover.get(k) or 0) - g[k] for k in ('male', 'female', 'third_gender')]
    blank = min(short) >= 0 and sum(short) == g[None] if g[None] else False
    checks = [
        (len(voters) == cover['total'], f"read {len(voters)} voters, roll says {cover['total']}"),
        (blank or g['male'] == cover.get('male'), f"read {g['male']} men, roll says {cover.get('male')}"),
        (blank or g['female'] == cover.get('female'), f"read {g['female']} women, roll says {cover.get('female')}"),
        (serials == list(range(cover.get('serial_from', 1), cover.get('serial_to', 0) + 1)), 'serial numbers have gaps'),
        (not problems, f'{len(problems)} entries are missing a field ('
         + ', '.join(f"serial {p['serial']} page {p['page']}: {'/'.join(p['missing'])}" for p in problems[:5]) + ')'),
        (len({v['epic'] for v in voters if v['epic']}) == sum(1 for v in voters if v['epic']) or not pictures,
         'the same voter ID was read twice'),
        (all(v['relation_type'] in REL or (pictures and not v['relation_type']) for v in voters), 'unknown relation type'),
    ]
    failed = [msg for ok, msg in checks if not ok]
    if failed:
        raise RollProblem('Not loaded: ' + '; '.join(failed) + '.')
    cover.update(file_facts(file_name))
    houses = group(voters)
    hh = []
    key_of = {}
    for k, vs in houses.items():
        label = Counter(v['house_raw'] or v['name'] for v in vs).most_common(1)[0][0]
        hn = Counter(v['house_no'] for v in vs if v['house_no']).most_common(1)
        hh.append([k, label, hn[0][0] if hn else None])
        for v in vs:
            key_of[v['serial']] = k
    rows = [[v['section_number'], v['serial'], v['epic'], v['name'], v['relation_type'], v['relation_name'],
             key_of[v['serial']], v['house_raw'], v['house_no'], v['house_name'], v['age'], v['gender']]
            for v in voters]
    return {'cover': cover, 'households': hh, 'voters': rows, 'note': ' '.join(notes) or None}


# --------------------------------------------------------------- Supabase

def _session():
    import requests
    url = os.environ['SUPABASE_URL'].rstrip('/')
    key = os.environ['SUPABASE_SERVICE_ROLE_KEY']
    s = requests.Session()
    s.headers['apikey'] = key
    # Legacy service_role keys are JWTs and also go in Authorization;
    # new secret keys (sb_secret_...) are sent in apikey only.
    if key.startswith('eyJ'):
        s.headers['Authorization'] = f'Bearer {key}'
    return s, url


def _set(s, url, job_id, **fields):
    r = s.patch(f'{url}/rest/v1/roll_import_jobs', params={'id': f'eq.{job_id}'}, json=fields)
    r.raise_for_status()


def run():
    s, url = _session()
    # Jobs stuck in 'processing' for over an hour (a crashed run) go back in the queue.
    stale = time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime(time.time() - 3600))
    s.patch(f'{url}/rest/v1/roll_import_jobs',
            params={'status': 'eq.processing', 'started_at': f'lt.{stale}', 'attempts': 'lt.3'},
            json={'status': 'queued'}).raise_for_status()
    r = s.get(f'{url}/rest/v1/roll_import_jobs',
              params={'status': 'eq.queued', 'order': 'created_at.asc', 'limit': '50', 'select': '*'})
    r.raise_for_status()
    jobs = r.json()
    print(f'{len(jobs)} queued')
    done = failed = 0
    began = time.time()
    for job in jobs:
        # GitHub stops a run after 45 minutes. The rest stays in the queue and
        # the app starts the next run by itself.
        if time.time() - began > 34 * 60:
            print('time is up, the next run goes on')
            break
        claim = s.patch(f'{url}/rest/v1/roll_import_jobs',
                        params={'id': f"eq.{job['id']}", 'status': 'eq.queued'},
                        json={'status': 'processing', 'started_at': time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()), 'attempts': job['attempts'] + 1},
                        headers={'Prefer': 'return=representation'})
        claim.raise_for_status()
        if not claim.json():
            continue  # another run took it
        tag = f"job {job['id'][:8]} AC {job['ac_number']} booth {job['part_number']}"
        try:
            pdf = s.get(f"{url}/storage/v1/object/{BUCKET}/{job['storage_path']}")
            if pdf.status_code != 200:
                raise RollProblem('The uploaded PDF could not be found.')
            with tempfile.NamedTemporaryFile(suffix='.pdf') as f:
                f.write(pdf.content)
                f.flush()
                payload = build_payload(f.name, job['file_name'])
            res = s.post(f'{url}/rest/v1/rpc/import_roll', json={'p_job_id': job['id'], 'p_payload': payload})
            if res.status_code >= 300:
                detail = (res.json() or {}).get('message', '') if res.headers.get('content-type', '').startswith('application/json') else ''
                raise RollProblem((detail or 'The database refused the import.')[:300])
            out = res.json()
            print(f"{tag}: loaded {out['voters']} voters, {out['households']} families")
            done += 1
        except RollProblem as e:
            _set(s, url, job['id'], status='needs_review', message=str(e)[:500],
                 finished_at=time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()))
            print(f'{tag}: needs review')
            failed += 1
        except Exception as e:  # unexpected: keep the message short and free of roll text
            _set(s, url, job['id'], status='failed', message=f'Import error ({type(e).__name__}). It will not retry by itself.',
                 finished_at=time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()))
            print(f'{tag}: failed ({type(e).__name__})')
            failed += 1
    print(f'done {done}, not loaded {failed}')


if __name__ == '__main__':
    if len(sys.argv) == 3 and sys.argv[1] == '--dry-run':
        p = build_payload(sys.argv[2], os.path.basename(sys.argv[2]))
        print(json.dumps({'cover': {k: v for k, v in p['cover'].items() if k != 'sections'},
                          'voters': len(p['voters']), 'households': len(p['households']),
                          'note': p['note']}, ensure_ascii=False))
    else:
        run()
