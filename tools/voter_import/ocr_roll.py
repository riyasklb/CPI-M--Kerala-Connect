"""Reads an ECI Kerala roll PDF whose pages are pictures (no text inside).

The final rolls on the Election Commission site (for example
2026-FC-EROLLGEN-...-FinalRoll-...) are published this way. The pages are
printed by a computer on a fixed grid, so every card is cut out and read with
Tesseract: Malayalam text with the Malayalam model, and serial number, voter
ID, age and house number as digits on their own, where the Malayalam model is
weak. Nothing is guessed: import_worker.py loads a roll only if the result
agrees with the roll's own totals.

Entries stamped DELETED (a letter before the serial number: E, S, R, M or Q)
are returned separately and are not voters.
"""
import concurrent.futures, difflib, importlib, io, os, re, shutil, subprocess, sys, tempfile, unicodedata
from collections import Counter

# Page layout, in pixels of a 1187-pixel-wide page picture.
PAGE_W = 1187
COLS = [28, 407, 786]
ROW0, ROW_STEP, ROWS = 55, 158.25, 10
CARD_W, CARD_H = 370, 149


def has_text(path):
    """True when the PDF carries readable text (the older kind of roll)."""
    out = subprocess.run(['pdftotext', '-f', '1', '-l', '3', path, '-'], capture_output=True, text=True).stdout
    return len(out.strip()) > 200


def ensure_tools():
    """Installs Tesseract and numpy on the GitHub runner, only when needed."""
    langs = ''
    if shutil.which('tesseract'):
        langs = subprocess.run(['tesseract', '--list-langs'], capture_output=True, text=True).stdout
    if 'mal' not in langs.split() or 'eng' not in langs.split():
        subprocess.run('sudo apt-get update -qq && sudo apt-get install -y -qq tesseract-ocr tesseract-ocr-mal tesseract-ocr-eng',
                       shell=True, check=True, stdout=subprocess.DEVNULL)
    try:
        import cv2, numpy  # noqa: F401
    except ImportError:
        subprocess.run([sys.executable, '-m', 'pip', 'install', '-q', 'numpy', 'opencv-python-headless'], check=True)
        importlib.invalidate_caches()


# ---------------------------------------------------------------- reading

def _tess(img, lang, psm, scale=3, allow=None):
    """Text in a grey numpy picture."""
    from PIL import Image
    import numpy as np
    if img.size == 0:
        return ''
    img = np.pad(img, 6, constant_values=255)
    pic = Image.fromarray(img)
    pic = pic.resize((int(pic.width * scale), int(pic.height * scale)), Image.BICUBIC)
    buf = io.BytesIO()
    pic.save(buf, 'PNG')
    cmd = ['tesseract', '-', '-', '-l', lang, '--oem', '1', '--psm', str(psm)]
    if allow:
        cmd += ['-c', f'tessedit_char_whitelist={allow}']
    out = subprocess.run(cmd, input=buf.getvalue(), capture_output=True, env={**os.environ, 'OMP_THREAD_LIMIT': '1'})
    return unicodedata.normalize('NFC', out.stdout.decode('utf-8', 'ignore')).strip()


def _digits(img, allow='0123456789', psm=7):
    """Digits read at three sizes; the answer most of them agree on."""
    seen = Counter(t for t in (_tess(img, 'eng', psm, s, allow).replace(' ', '') for s in (3, 4, 5)) if t)
    return seen.most_common(1)[0] if seen else ('', 0)


CHILLU = {'ണ്‍': 'ൺ', 'ന്‍': 'ൻ', 'ര്‍': 'ർ', 'ല്‍': 'ൽ', 'ള്‍': 'ൾ', 'ക്‍': 'ൿ'}


def tidy(s):
    """Modern chillu letters, no invisible joiners, and the two words every
    other house name ends with spelled properly."""
    s = unicodedata.normalize('NFC', s or '')
    for k, v in CHILLU.items():
        s = s.replace(k, v)
    s = s.replace('‍', '').replace('‌', '')
    s = re.sub(r'(?<=[ഀ-൥ൺ-ൿ])൯|൯(?=[ഀ-൥ൺ-ൿ])', 'ൻ', s)     # rolls use 0-9 only; this is the letter
    s = re.sub(r'\s+(?=[ാ-്ൗ])', '', s)
    s = re.sub(r'(?<!\S)(?:ഹസ്|ഹാസ്|ഹൌസ്|ഹൗസ്|ഹഹസ്)(?!\S)', 'ഹൗസ്', s)
    s = re.sub(r'(?<!\S)വിട്(?!\S)', 'വീട്', s)
    return re.sub(r'\s+', ' ', s).strip(' ,:|')


def _trim(s):
    """Without the stray marks OCR sometimes puts at either end of a line."""
    s = re.sub(r'(?<!\S)[^ഀ-ൿA-Za-z0-9/]+(?!\S)', ' ', s or '')       # marks standing alone
    s = re.sub(r'(?<!\S)[ഀ-ഃാ-്ൗ]+(?!\S)', ' ', s)
    s = re.sub(r'\s+', ' ', re.sub(r'[\[\]{}!;?“”"]', '', s)).strip()
    return re.sub(r'^(?:[^ഀ-ൿA-Za-z0-9/]|[ഀ-ഃാ-്ൗ])+|[^ഀ-ൿA-Za-z0-9.)]+$', '', re.sub('[।॥|]', '', s or '')).strip()


def _bands(dark, min_gap):
    """Runs of True in a 1-D array, joined when closer than min_gap."""
    runs, start, last = [], None, None
    for i, on in enumerate(dark):
        if on:
            if start is None:
                start = i
            elif i - last > min_gap:
                runs.append((start, last + 1))
                start = i
            last = i
    if start is not None:
        runs.append((start, last + 1))
    return runs


RELATIONS = [('അച്ഛ', 'father'), ('അമ്മ', 'mother'), ('ഭർത്താ', 'husband'), ('ഭാര്യ', 'wife'), ('മറ്റു', 'other')]

LABEL_WORDS = [('അച്ഛന്റെ', 'father'), ('അമ്മയുടെ', 'mother'), ('ഭർത്താവിന്റെ', 'husband'), ('ഭാര്യയുടെ', 'wife'),
               ('മറ്റുള്ളവ', 'other'), ('മറ്റുള്ളവർ', 'other')]


def _relation_word(text):
    """Relation type of a line starting with its label, a letter or two misread or not."""
    text = text.replace('ററ', 'റ്റ').strip()
    exact = next((v for w, v in RELATIONS if text.startswith(w)), None)
    if exact:
        return exact
    head = re.split(r'[\s:]', text, maxsplit=1)[0]
    scored = sorted(((difflib.SequenceMatcher(None, head, w).ratio(), v) for w, v in LABEL_WORDS), reverse=True)
    other = next((q for q, v in scored if v != scored[0][1]), 0)
    return scored[0][1] if scored[0][0] >= .65 and scored[0][0] - other >= .15 else None


# ------------------------------------------------------- fixed print shapes
#
# Every roll is printed by the same program in the same type. The fixed words
# (Name, Father's name, House number, Age, Male, Female) and the digits are
# therefore found by comparing shapes, which is far surer than OCR. The shapes
# are averages over many cards and hold nothing about any voter.

UP = 4                        # digits are compared at four times the page size
WIDTH = {**{str(d): 27 for d in range(10)}, '1': 21, '/': 28}             # text digits
ID_WIDTH = [31.2, 25.3, 31.3, 31.2, 33.0, 31.2, 31.2, 31.2, 31.3, 31.2]   # voter ID digits
_SHAPES = {}


def _shapes():
    import numpy as np
    if not _SHAPES:
        with np.load(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'roll_glyphs.npz')) as z:
            _SHAPES.update({k: z[k].astype(np.float32) for k in z.files})
    return _SHAPES


def _find(area, shape):
    """(how alike 0..1, x, y) of the best place for a shape."""
    import cv2
    if area.shape[0] < shape.shape[0] or area.shape[1] < shape.shape[1]:
        return 0.0, 0, 0
    _, q, _, (x, y) = cv2.minMaxLoc(cv2.matchTemplate(area, shape, cv2.TM_CCOEFF_NORMED))
    return q, x, y


def _after_colon(ink, x, y, label, width):
    """The print behind a label, enlarged, with the colon always at one place."""
    import cv2, numpy as np
    h, w = label.shape
    page = np.pad(ink, ((4, 12), (0, 80)))
    row = page[y + 4:y + 4 + h, :]
    lo = x + w - 6
    k = max(lo + int(row[3:15, lo:lo + 7].sum(0).argmax()), 2)
    dots = row[:, k - 2:k + 3]
    dots = np.where(dots > 12, dots, 0)
    cx = float((dots.sum(0) * np.arange(k - 2, k + 3)).sum() / max(dots.sum(), 1))
    move = np.float32([[UP, 0, -UP * cx], [0, UP, -UP * y]])
    return cv2.warpAffine(page, move, (width * UP, 26 * UP), flags=cv2.INTER_CUBIC).clip(0), cx


def _closest(pic, shape, xs, ys):
    """(how unlike, x, y) where the print is most like a shape, looking with its
    corner at xs and ys (ranges). 0 is the very same shape; None outside."""
    import cv2
    h, w = shape.shape
    x0, x1 = max(xs[0], 0), min(xs[-1], pic.shape[1] - w)
    y0, y1 = max(ys[0], 0), min(ys[-1], pic.shape[0] - h)
    if x1 < x0 or y1 < y0:
        return None
    inner = shape[:, 1:-1]
    m = cv2.matchTemplate(pic[y0:y1 + h, x0 + 1:x1 + w - 1], inner, cv2.TM_SQDIFF)
    e, _, (x, y), _ = cv2.minMaxLoc(m)
    return max(e, 0) / float((shape ** 2).sum()), x0 + x, y0 + y


def _number(pic, allow, limit=.16, ys=range(0, 40)):
    """Digits printed straight after a label: (text, end x, how unlike)."""
    shapes = {c: _shapes()['n_' + ('slash' if c == '/' else c)] for c in allow}
    at, text, worst = 31, '', 0.0
    while True:
        seen = []
        for c, t in shapes.items():
            near = 3 if text else 5
            best = _closest(pic, t, range(at - 2 - near, at - 1 + near), ys)
            if best:
                seen.append((best, c))
        seen.sort()
        if not seen or seen[0][0][0] > limit or (len(seen) > 1 and seen[0][0][0] > .75 * seen[1][0][0]):
            return text, at, worst
        (e, x, y), c = seen[0]
        text, worst, at = text + c, max(worst, e), x + 2 + WIDTH[c]
        ys = range(max(y - 1, 0), y + 2)


def _voter_id(top):
    """(last seven digits, how unlike, picture of the letters before them).
    Read from the right edge, where every voter ID ends."""
    import cv2, numpy as np
    ink = 255. - top[:, 257:].astype(np.float32)
    pic = cv2.warpAffine(ink[:, :105], np.float32([[UP, 0, 0], [0, UP, 0]]), (105 * UP, ink.shape[0] * UP), flags=cv2.INTER_CUBIC).clip(0)
    pic = np.pad(pic, ((0, 0), (0, 20)))
    on = np.where(pic[8:80, :416].sum(0) > 700)[0]
    rows = np.where(pic[:, 100:400].sum(1) > 3000)[0]
    if not len(on) or not len(rows):
        return '', 9.0, None
    top_y = rows[0]
    ways = [(0.0, on[-1] + 4.0, '', 0.0)]
    for n in range(7):
        more = []
        for cost, x, text, worst in ways:
            for d in range(10):
                t = _shapes()[f'id_{d}']
                want = int(round(x - ID_WIDTH[d])) - 3
                best = _closest(pic, t, range(want - 6, want + 5) if n == 0 else range(want - 2, want + 3), range(top_y - 8, top_y - 3))
                if best and best[0] < .9:
                    more.append((cost + best[0], x - ID_WIDTH[d] + best[1] - want, str(d) + text, max(worst, best[0])))
        ways = sorted(more)[:6]
        if not ways:
            return '', 9.0, None
    _, x, text, worst = ways[0]
    return text, worst, pic[max(top_y - 8, 0):top_y + 60, max(int(x) - 130, 0):int(x)]


def _letters(cards):
    """The three letters of each voter ID. A booth uses only a few sets of
    letters, so equal pictures are read together and the majority decides."""
    import cv2, numpy as np
    groups = []
    for c in cards:
        pic = c.pop('id_letters')
        if pic is None:
            continue
        pic = np.pad(pic, ((0, max(0, 70 - pic.shape[0])), (max(0, 130 - pic.shape[1]), 0)))[:70]
        for g in groups:
            if _find(np.pad(g['pic'], 6), pic)[0] > .95:
                g['cards'].append(c)
                break
        else:
            groups.append({'pic': pic, 'cards': [c]})
    for g in groups:
        votes = Counter()
        for c in g['cards'][:12]:
            t, n = _digits(c['id_top'], 'ABCDEFGHIJKLMNOPQRSTUVWXYZ')
            votes[t[:3] if len(t) >= 3 else t] += n
        word = votes.most_common(1)[0][0] if votes else ''
        for c in g['cards']:
            c['epic'] = word + c['epic']


ROW = 17.8                    # height of a printed line on a card


def _one_line(left, first, rows):
    """A field as one long line: the print of each of its rows, kept apart from
    the rows above and below by whole letters, and set one behind the other."""
    import cv2, numpy as np
    ink = (left < 215).astype(np.uint8)
    n, marks, stats, mid = cv2.connectedComponentsWithStats(ink, connectivity=8)
    out = []
    for k in range(rows):
        centre = first + ROW * k
        # Letters of two lines that touch: each line keeps its own half.
        joint = [i for i in range(1, n) if stats[i][3] > 20
                 and min(stats[i][1] + stats[i][3], centre + ROW / 2) - max(stats[i][1], centre - ROW / 2) > 5]
        own = [i for i in range(1, n) if i not in joint and stats[i][4] > 1 and stats[i][3] < 30
               and abs(mid[i][1] - centre) <= ROW / 2 + .5
               and not (stats[i][3] <= 2 and abs(mid[i][1] - centre) > 5)]      # rests of a wiped label
        big = [i for i in own if stats[i][3] >= 5] + joint
        if not big:
            continue
        y0 = int(round(centre - 14))
        pic = np.full((28, left.shape[1]), 255, np.uint8)
        src = left[max(y0, 0):y0 + 28]
        keep = np.isin(marks[max(y0, 0):y0 + 28], own)
        if joint:
            half = np.isin(marks[max(y0, 0):y0 + 28], joint)
            lines = np.arange(max(y0, 0), max(y0, 0) + half.shape[0])
            half[(lines < centre - ROW / 2) | (lines > centre + ROW / 2)] = False
            keep |= half
        off = max(-y0, 0)
        pic[off:off + src.shape[0]][keep] = src[keep]
        x0, x1 = min(stats[i][0] for i in own + joint), max(stats[i][0] + stats[i][2] for i in own + joint)
        out += [pic[:, max(x0 - 1, 0):x1 + 1], np.full((28, 5), 255, np.uint8)]
    return np.hstack(out) if out else None


def _numbers_inside(line):
    """Numbers standing inside a house name ("CC 28"): taken out of the picture
    and returned as [(x, text)], because OCR is weak on single digits."""
    import cv2, numpy as np
    ink = 255. - line.astype(np.float32)
    found = []
    for w0, x1 in _bands((ink[4:24] > 60).any(0), 3):
        # At the start of the word, or behind a comma inside it.
        starts = [w0] + [w0 + a for a, _ in _bands((ink[4:24, w0:x1] > 60).any(0), 0)[1:]]
        for x0 in starts:
            if x1 - x0 < 4:
                break
            page = np.pad(ink[:, x0:], ((0, 0), (9, 80)))[:, :90]
            pic = cv2.warpAffine(page, np.float32([[UP, 0, 0], [0, UP, 0]]), (page.shape[1] * UP, 28 * UP), flags=cv2.INTER_CUBIC).clip(0)
            text, end, _ = _number(pic, '0123456789/', .12, range(18, 38))
            stop = x0 + int(round((end - 3) / UP)) - 9
            whole = stop >= x1 - 3
            if re.search(r'\d', text) and ((len(text) > 1 or whole) if x0 == w0 else ('/' in text and len(text) > 2)):
                found.append((x0, text + ('' if whole else '+')))
                line[:, x0:stop + 1] = 255
                break
    return found


def _read_fields(pics, inside=()):
    """Reads the fields of a card in one go: one line of the picture each."""
    from PIL import Image
    import numpy as np
    used = [(k, p) for k, p in pics.items() if p is not None]
    if not used:
        return {}
    wide = max(p.shape[1] for _, p in used) + 16
    sheet = np.full((34 * len(used) + 8, wide), 255, np.uint8)
    for i, (_, p) in enumerate(used):
        sheet[6 + 34 * i:34 + 34 * i, 8:8 + p.shape[1]] = p
    buf = io.BytesIO()
    Image.fromarray(sheet).resize((wide * 3, sheet.shape[0] * 3), Image.BICUBIC).save(buf, 'PNG')
    tsv = subprocess.run(['tesseract', '-', '-', '-l', 'mal', '--oem', '1', '--psm', '6', 'tsv'], input=buf.getvalue(),
                         capture_output=True, env={**os.environ, 'OMP_THREAD_LIMIT': '1'}).stdout.decode('utf-8', 'ignore')
    out = {k: [] for k, _ in used}
    boxes = {k: [] for k, _ in used}
    for line in tsv.splitlines()[1:]:
        f = line.split('\t')
        if len(f) == 12 and f[0] == '5' and f[11].strip():
            i = int(((int(f[7]) + int(f[9]) / 2) / 3 - 3) // 34)
            key = used[min(max(i, 0), len(used) - 1)][0]
            out[key].append((int(f[6]), f[11]))
            boxes[key].append((int(f[6]) / 3 - 8, (int(f[6]) + int(f[8])) / 3 - 8))
    if inside:
        out['house'] += [((x + 8) * 3 - 9, t) for x, t in inside]
    out = {k: tidy(' '.join(t for _, t in sorted(v)).replace('+ ', '').replace('+', '')) for k, v in out.items()}
    for k, p in used:           # print that no word covers: read again
        ink = (p[4:24] < 130).any(0)
        bare = ink.copy()
        for a, b in boxes[k]:
            bare[max(int(a) - 1, 0):int(b) + 2] = False
        if bare.sum() > 5:
            again = [tidy(_tess(p, 'mal', 7, size)) for size in (3, 4)]
            best = max([out[k]] + again, key=lambda t: len(re.findall('[ഀ-ൿ]', t)))
            if k != 'house' or not inside:
                out[k] = best
    for k, p in used:           # a field the first reading missed: on its own
        if not re.search('[ഀ-ൿA-Za-z0-9]', out[k]):
            out[k] = tidy(_tess(p, 'mal', 7, 4))
        elif len(out[k]) < 4 and k != 'house':     # very short names lose a letter easily
            out[k] = max(out[k], tidy(_tess(p, 'mal', 7, 4)), key=len)
    return out


def _card(job):
    """One card cut out of a page, or None when that place holds no voter."""
    import numpy as np
    page_no, row, col, cell = job
    G = _shapes()
    body = cell[26:147, 3:276]
    ink = 255. - body.astype(np.float32)
    aq, ax, ay = _find(ink[:, :150], G['age'])
    if aq < .6:
        return None
    top = cell[4:27]
    digits, unlike, letters = _voter_id(top)
    out = {'page': page_no, 'place': (page_no, row, col), 'epic': digits if unlike < .2 else '',
           'id_letters': letters, 'id_top': None}
    if letters is not None:
        end = 257 + (np.where((255. - top[:, 257:362]).sum(0) > 150)[0].max() if digits else 60)
        wide = int(round(sum(ID_WIDTH[int(d)] for d in digits) / UP))
        out['id_top'] = top[:, 262:max(end - wide + 2, 270)]

    # The serial box, and on added lists a second small box with the section.
    dark = top[3:20, :] < 120
    walls = [i for i in range(100, 255) if dark[:, i].mean() > .9]
    raw = _tess(top[2:21, 7:(walls[0] if walls else 133) - 1], 'eng', 7, 4)
    sm = re.search(r'^\W*([ESRMQ]\s?\d?(?=\s+\d)|#\s?\d(?=\s+\d))?\s*(\d+)', raw)
    out['serial'] = int(sm.group(2)) if sm else None
    out['mark'] = (sm.group(1) or '').replace(' ', '') if sm else ''
    out['deleted'] = bool(out['mark']) and out['mark'][0] != '#'
    out['box_section'] = None
    if len(walls) > 1 and walls[-1] - walls[0] > 40:
        second = [w for w in walls if w - walls[0] > 8]
        s, _ = _digits(top[2:21, second[0] + 2:walls[-1] - 1])
        out['box_section'] = int(s) if s else None

    # Age and gender
    pic, _ = _after_colon(ink, ax, ay, G['age'], 40)
    text, _, _ = _number(pic, '0123456789')
    out['age'] = int(text) if text and 17 < int(text) < 126 else None
    last = ink[max(ay - 3, 0):ay + 25, 120:]
    alike = {g: _find(last, G[g])[0] for g in ('male', 'female')}
    g = max(alike, key=alike.get)
    out['gender'] = g if alike[g] > .8 and alike[g] - min(alike.values()) > .1 else None
    if out['gender'] is None and not out['deleted']:
        t = _tess(body[max(ay - 2, 0):ay + 22, 120:], 'mal', 7)
        out['gender'] = 'third_gender' if 'മൂന്നാം' in t or 'ട്രാൻസ്' in t or 'മറ്റു' in t else None

    # Where each field starts; the labels and the number are then wiped out
    # so that only the names are left to read.
    left = body.copy()
    nq, nx, ny = _find(ink[:26, :70], G['name'])
    hq, hx, hy = _find(ink[:ay + 4, :130], G['house'])
    if nq > .7:
        left[:ny + 18, :nx + G['name'].shape[1] + 2] = 255
    number, joined = '', False
    if hq > .7:
        pic, cx = _after_colon(ink, hx, hy, G['house'], 75)
        number, end, _ = _number(pic, '0123456789/')
        stop = int(round(cx + (end - 3) / UP)) if number else hx + G['house'].shape[1] + 2
        joined = bool(number) and pic[12:80, end + 3:end + 18].sum() / 255 > 30
        stop += 3 if number and not joined else 0
        left[max(hy - 2, 0):hy + 18, :stop] = 255
    else:
        hy = None
    rel = {r: _find(ink[14:(hy if hy is not None else ay) + 4, :145], G[r]) for r in ('father', 'mother', 'husband', 'other')}
    r = max(rel, key=lambda k: rel[k][0])
    out['relation_type'], ry = None, None
    if rel[r][0] > .8:
        out['relation_type'], ry = r, rel[r][2] + 14
        left[max(ry - 1, 0):ry + G[r].shape[0] + 1, :rel[r][1] + G[r].shape[1] + 2] = 255
    left = left[:max(ay - 1, 1)]
    field = {}
    if not out['deleted']:
        start = {'name': ny + 9, 'relation': ry + 8 if ry is not None else None, 'house': hy + 7 if hy is not None else None}
        order = [(k, v) for k, v in start.items() if v is not None] + [('age', ay + 9)]
        pics = {k: _one_line(left, v, max(1, round((order[i + 1][1] - v) / ROW))) for i, (k, v) in enumerate(order[:-1])}
        if ry is None:          # a rarer label (wife, others): known by its first word
            rows = round((order[1][1] - order[0][1]) / ROW)
            seen = {}
            for size in (3, 4, 2):
                for k in range(1, rows):
                    mid = int(order[0][1] + ROW * k)
                    seen.setdefault(k, tidy(_tess(left[max(mid - 11, 0):mid + 11], 'mal', 7, size)))
                    word = _relation_word(tidy(_tess(left[max(mid - 11, 0):mid + 11], 'mal', 7, size)) if size != 3 else seen[k])
                    if word:
                        break
                if rows < 2 or word:
                    break
            else:
                word = None
            if rows > 1:
                if not word:    # still unknown: the line with a colon, else the second one
                    k = next((n for n in range(1, rows) if ':' in seen[n][:30]), 1)
                out['relation_type'] = word
                pics['name'] = _one_line(left, order[0][1], k)
                pics['relation'] = _one_line(left, order[0][1] + ROW * k, rows - k)
        inside = _numbers_inside(pics['house']) if pics.get('house') is not None else []
        field = _read_fields(pics, inside)
        if ry is None and field.get('relation'):
            field['relation'] = re.sub(r'^(?:.*?പേ\S*\s*:?|\S+\s*:)', '', field['relation'], count=1)
        field = {k: _trim(v) for k, v in field.items()}
    out['name'], out['relation_name'] = field.get('name') or None, field.get('relation') or None
    number = number if re.search(r'\d', number) else ''
    name = field.get('house') or ''
    if joined and name:          # 1/79A is printed without a space
        first, _, name = name.partition(' ')
        number += re.sub(r'[^ഀ-൥ൺ-ൿA-Za-z0-9/]', '', first)      # an unreadable letter is left out
    if not number:              # "/ 2/168": the number follows a lone slash
        hm = re.match(r'(\d+/\d+\S{0,3})(?:\s+(.*))?$', name)
        if hm:
            number, name = hm.group(1), (hm.group(2) or '').strip()
    out['house_no'], out['house_name'] = number or None, name or None
    out['house_raw'] = ' '.join(x for x in (number, name) if x) or None
    return out


def _pages(path):
    from PIL import Image
    import numpy as np
    with tempfile.TemporaryDirectory() as d:
        subprocess.run(['pdftoppm', '-r', '144', '-gray', '-png', path, os.path.join(d, 'p')], check=True)
        for name in sorted(os.listdir(d)):
            pic = Image.open(os.path.join(d, name)).convert('L')
            if pic.width != PAGE_W:
                pic = pic.resize((PAGE_W, round(pic.height * PAGE_W / pic.width)), Image.LANCZOS)
            yield np.asarray(pic)


def read_roll(path):
    """Returns (cover, voters, deleted, problems) for a roll made of pictures."""
    ensure_tools()
    pages = list(_pages(path))
    cover = read_cover(pages[0])
    cover['pages'] = len(pages)
    jobs, head = [], {}
    for n, im in enumerate(pages[1:], 2):
        found = 0
        for r in range(ROWS):
            y0 = round(ROW0 + ROW_STEP * r)
            for c, x0 in enumerate(COLS):
                # The printed frame: its top line, then its left line.
                tops = (im[y0 - 7:y0 + 8, x0 + 10:x0 + 360] < 130).mean(1)
                if tops.size == 0 or tops.max() < .85:
                    continue
                y = y0 - 7 + int(tops.argmax())
                x = x0 - 7 + int((im[y + 30:y + 140, x0 - 7:x0 + 8] < 130).mean(0).argmax())
                cell = im[y:y + CARD_H, x:min(x + CARD_W + 2, PAGE_W)]
                # A card has the photo box on its right.
                if cell.shape[0] < CARD_H - 8 or (cell[40:110, 268:292] < 130).mean(0).max() < .85:
                    continue
                jobs.append((n, r, c, cell))
                found += 1
        if found:
            h = _tess(im[22:48, 20:900], 'eng', 7)
            hm = re.search(r'(\d{1,3})\s*[-–—]', h)
            head[n] = int(hm.group(1)) if hm else None
    with concurrent.futures.ThreadPoolExecutor(os.cpu_count() or 2) as pool:
        cards = [c for c in pool.map(_card, jobs) if c]
    _letters(cards)
    # Cards are printed in serial order, so a misread serial shows itself:
    # it is put right only when the cards before and after agree on it.
    first = cover.get('serial_from') or 1
    offsets = Counter(c['serial'] - i for i, c in enumerate(cards) if c['serial'])
    if offsets and offsets.most_common(1)[0][0] == first and offsets.most_common(1)[0][1] > .9 * len(cards):
        for i, c in enumerate(cards):
            c['serial'] = first + i
    names = {s['number']: s['name_ml'] for s in cover.get('sections', [])}
    only = next(iter(names)) if len(names) == 1 else None
    voters, deleted, problems = [], [], []
    for c in cards:
        c.pop('id_top', None)
        s = c.pop('box_section') or head.get(c['page'])
        c['section_number'] = s if s in names or s == 999 else (only or s)
        c['section_name'] = names.get(c['section_number'])
        if c['deleted']:
            deleted.append(c)
            continue
        missing = [k for k in ('name', 'age', 'gender', 'house_raw', 'relation_type') if not c.get(k)]
        if not re.fullmatch(r'[A-Z]{3}\d{7}', c['epic'] or ''):
            missing.append('voter ID')
        if missing:
            problems.append({'serial': c['serial'], 'page': c['page'], 'missing': missing, 'not_printed': []})
        voters.append(c)
    return cover, voters, deleted, problems


def read_cover(im):
    """Constituency, booth, places, dates and totals from page 1."""
    dark = im < 120
    wide = [b[0] for b in _bands(dark[:, 30:1160].mean(1) > .95, 3)]
    out = {'sections': []}
    top = _tess(im[112:148, 30:945], 'mal', 7)
    m = re.search(r':\s*(\d{1,3})\s*[-–]\s*([^()]+)', top)
    out['ac_number'] = int(m.group(1)) if m else None
    out['ac_name_ml'] = tidy(m.group(2)) if m else None
    m = re.search(r'(\d+)\s*$', _tess(im[112:148, 960:1155], 'mal', 7))
    out['part_number'] = int(m.group(1)) if m else None
    t = _tess(im[152:184, 30:1155], 'mal', 7)
    m = re.search(r':\s*(\d{1,2})\s*[-–]\s*([^()]+)', t)
    out['pc_number'], out['pc_name_ml'] = (int(m.group(1)), tidy(m.group(2))) if m else (None, None)
    left = _tess(im[226:370, 245:500], 'eng', 6)
    dates = re.findall(r'(\d{2})-(\d{2})-(\d{4})', left)
    iso = [f'{y}-{mo}-{d}' for d, mo, y in dates]
    m = re.search(r'\b(20\d\d)\b', left)
    out['revision_year'] = int(m.group(1)) if m else None
    out['qualifying_date'], out['published_date'] = (iso + [None, None])[:2]
    for line in _tess(im[445:780, 28:500], 'mal', 6).splitlines():
        m = re.match(r'^\W*(\d+)\s*[-–]\s*(.+)$', line.strip())
        if m:
            out['sections'].append({'number': int(m.group(1)), 'name_ml': tidy(m.group(2))})
    right = [tidy(l) for l in _tess(im[458:660, 815:1150], 'mal', 6).splitlines()]
    labels = [tidy(l) for l in _tess(im[458:660, 512:790], 'mal', 6).splitlines() if l.strip()]
    keys = [('main_town_ml', 'വില്ല'), ('post_office_ml', 'പോസ്റ്റ്'), ('police_station_ml', 'പോലീസ്'), ('panchayat_ml', 'പഞ്ചായ'),
            ('block_ml', 'ബ്ലോ'), ('taluk_ml', 'താലൂ'), ('district_ml', 'ജില്ല'), ('pincode', 'പിൻ')]
    rows = [_tess(im[462 + round(24.2 * i):462 + round(24.2 * (i + 1)), 828:1150], 'mal' if i < 7 else 'eng', 7) for i in range(8)]
    for (key, _), value in zip(keys, rows):
        v = tidy(value)
        out[key] = v if len(re.findall('[ക-ഹൺ-ൿഅ-ഔA-Za-z0-9]', v)) > 1 else None
    # City and town booths have nothing printed here. Print that could not be
    # read is something else, and is said so instead of being taken as blank.
    y = 462 + round(24.2 * 3)
    out['panchayat_unclear'] = out['panchayat_ml'] is None and bool((im[y + 2:y + 22, 832:1150] < 120).sum() > 25)
    out['pincode'] = (re.search(r'\d{6}', out['pincode'] or '') or [None])[0]
    # Polling station: name lines, then the address label, then address lines.
    # How far down they sit depends on how long the name is.
    top, low = max([w for w in wide if w < 880], default=820), min([w for w in wide if w > 900], default=1000)
    lines = [tidy(_tess(im[top + a + 1:top + b + 8, 28:500], 'mal', 7))
             for a, b in _bands((im[top + 4:low - 2, 28:500] < 130).sum(1) > 0, 4) if b - a > 6]
    at = next((i for i, t in enumerate(lines) if 'വിലാസ' in t), None)
    name = ' '.join(lines[1:at])
    m = re.search(r'(\d+)\s*[-–]\s*(.+)', name)
    out['station_number'], out['station_name_ml'] = (int(m.group(1)), tidy(m.group(2))) if m else (None, None)
    out['station_address_ml'] = (tidy(' '.join(lines[at + 1:])) or None) if at is not None else None
    kind = tidy(_tess(im[828:856, 960:1155], 'mal', 7))
    out['station_type_ml'] = kind
    out['station_type'] = 'General' if 'ജന' in kind else 'Male' if 'പുരു' in kind else 'Female' if 'സ്ത്ര' in kind else None
    aux, _ = _digits(im[895:940, 960:1155])
    out['auxiliary_count'] = int(aux) if aux else 0
    # Totals: the last row of the bottom table.
    low = wide[-2:] if len(wide) > 1 else []
    if len(low) == 2 and 25 < low[1] - low[0] < 90:
        row = im[low[0] + 4:low[1] - 2]
        walls = [b[0] for b in _bands((row < 120).mean(0) > .9, 3)]
        cells = [_digits(row[:, a + 4:b - 2])[0] for a, b in zip(walls, walls[1:])]
        if len(cells) == 6 and all(c.isdigit() for c in cells):
            for key, v in zip(('serial_from', 'serial_to', 'male', 'female', 'third_gender', 'total'), cells):
                out[key] = int(v)
    return out
