"""Loads voter lists already read and checked on this Mac into the LIVE database.

  python3 tools/voter_import/load_ready_rolls.py "<folder with booth-*.json>"

Asks for the live project's secret key (Supabase -> cpim-connect-live ->
Project Settings -> API Keys -> Secret keys). The key is not shown, saved or
sent anywhere except to that project. Safe to run again: booths that are
already loaded from the same file are skipped. Prints counts only, never names.
Needs nothing but the Python that comes with the Mac's developer tools.
"""
import getpass, glob, json, os, re, sys, time, urllib.error, urllib.parse, urllib.request

LIVE = 'https://nwxaalzjnvtwmwrddqqq.supabase.co'


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    url = os.environ.get('ROLL_TEST_URL', LIVE)
    files = sorted(glob.glob(os.path.join(sys.argv[1], 'booth-*.json')), key=lambda f: int(re.search(r'booth-(\d+)', f).group(1)))
    if not files:
        sys.exit('No booth files in that folder.')
    rolls = [json.load(open(f, encoding='utf-8')) for f in files]
    total = sum(len(r['payload']['voters']) for r in rolls)
    print(f"{len(rolls)} booths, {total:,} voters -> {url}")
    key = getpass.getpass('Live secret key (typing is hidden): ').strip()
    if not key.startswith(('sb_secret_', 'eyJ')):
        sys.exit('That is not a secret key. Nothing was loaded.')

    def call(method, path, body=None, params=None, prefer=None):
        q = '?' + urllib.parse.urlencode(params) if params else ''
        req = urllib.request.Request(url + '/rest/v1/' + path + q, method=method,
                                     data=None if body is None else json.dumps(body).encode('utf-8'))
        req.add_header('apikey', key)
        if key.startswith('eyJ'):
            req.add_header('Authorization', 'Bearer ' + key)
        req.add_header('Content-Type', 'application/json')
        if prefer:
            req.add_header('Prefer', prefer)
        with urllib.request.urlopen(req, timeout=120) as res:
            text = res.read().decode('utf-8')
        return json.loads(text) if text else None

    def reason(e):
        if isinstance(e, urllib.error.HTTPError):
            try:
                return json.loads(e.read().decode('utf-8')).get('message', '')[:300] or f'error {e.code}'
            except ValueError:
                return f'error {e.code}'
        return str(getattr(e, 'reason', e))[:200]

    try:
        jobs = {j['storage_path']: j for j in call('GET', 'roll_import_jobs', params={'select': 'id,storage_path,status,voters_loaded', 'storage_path': 'like.mac/*'})}
    except (urllib.error.URLError, OSError) as e:
        sys.exit(f'Could not sign in to the live database: {reason(e)}. Nothing was loaded.')

    done = skipped = 0
    failed = []
    for r in rolls:
        c, name = r['payload']['cover'], r['file_name']
        booth, n = c['part_number'], len(r['payload']['voters'])
        path = f"mac/{c['ac_number']}/{booth}/{name}"
        old = jobs.get(path)
        if old and old['status'] == 'done' and old['voters_loaded'] == n:
            skipped += 1
            print(f'booth {booth}: already loaded')
            continue
        job = None
        now = time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())
        try:
            if old:
                job = old['id']
                call('PATCH', 'roll_import_jobs', {'status': 'processing', 'started_at': now}, {'id': f'eq.{job}'})
            else:
                job = call('POST', 'roll_import_jobs', {'ac_number': c['ac_number'], 'part_number': booth, 'file_name': name,
                           'storage_path': path, 'status': 'processing', 'started_at': now, 'attempts': 1},
                           prefer='return=representation')[0]['id']
            out = call('POST', 'rpc/import_roll', {'p_job_id': job, 'p_payload': r['payload']})
            if out['voters'] != n:
                raise RuntimeError(f"{out['voters']} loaded, {n} expected")
            print(f"booth {booth}: {out['voters']} voters, {out['households']} families")
            done += 1
        except (urllib.error.URLError, OSError, RuntimeError) as e:
            why = reason(e)
            failed.append(booth)
            print(f'booth {booth}: NOT loaded. {why}')
            if job:
                try:
                    call('PATCH', 'roll_import_jobs', {'status': 'needs_review', 'message': why}, {'id': f'eq.{job}'})
                except (urllib.error.URLError, OSError):
                    pass
    print(f'\nLoaded {done}, already there {skipped}, not loaded {len(failed)}' + (f': booths {failed}' if failed else ''))


if __name__ == '__main__':
    main()
