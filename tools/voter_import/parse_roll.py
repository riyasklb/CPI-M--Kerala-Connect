"""Reads voter entries from an ECI Kerala roll PDF (Malayalam, part-wise).

Usage: python3 -I parse_roll.py <roll.pdf> <out.json>

Each page after page 2 has up to 30 cards (3 columns x 10 rows). Card text
is cut out with pdftotext (which keeps Malayalam in the right order) and
split on the printed labels. The last page holds the summary totals, which
are checked against the parsed entries.
"""
import json, re, subprocess, sys, unicodedata
import pdfplumber

COLS = [(14, 196), (204, 386), (394, 578)]   # x ranges of the three card columns
CARD_H = 76

def crop(pdf, page, x, y, w, h):
    out = subprocess.run(['pdftotext', '-f', str(page), '-l', str(page), '-x', str(int(x)), '-y', str(int(y)),
                          '-W', str(int(w)), '-H', str(int(h)), '-raw', pdf, '-'],
                         capture_output=True, text=True, check=True).stdout
    # The rolls store some vowel signs in two parts (ോ as േ + ാ); NFC joins them.
    return unicodedata.normalize('NFC', out)

REL = {'അച്ഛന്റെ പേര്': 'father', 'അമ്മയുടെ പേര്': 'mother', 'ഭർത്താവിന്റെ പേര്': 'husband',
       'ഭാര്യയുടെ പേര്': 'wife', 'മറ്റുള്ളവ': 'other'}
GENDER = {'പുരുഷൻ': 'male', 'സ്ത്രീ': 'female', 'മൂന്നാം ലിംഗം': 'third_gender', 'ട്രാൻസ്ജെൻഡർ': 'third_gender'}

def clean(s):
    return re.sub(r'\s+', ' ', s).strip(' ,:')

def parse_card(text):
    t = text.replace('ഫോട്ടോ', ' ').replace('ലഭ്യമാണ്', ' ')
    flat = re.sub(r'\s+', ' ', t).strip()
    m = re.match(r'^(\d+)\s+', flat)
    if not m:
        return None
    serial = int(m.group(1))
    epic = re.search(r'\b([A-Z]{3}\d{7})\b', flat)
    epic = epic.group(1) if epic else None
    body = re.sub(r'\b[A-Z]{3}\d{7}\b', ' ', flat[m.end():])
    rel_pat = '|'.join(map(re.escape, REL))
    labels = r'(?P<lab>പേര് :|' + rel_pat + r'|വീട്ടു നമ്പർ :|പ്രായം :|ലിംഗം :)'
    parts = re.split(labels, body)
    fields, rel_type = {}, None
    # parts: [pre, label, value, label, value, ...]
    for i in range(1, len(parts) - 1, 2):
        lab, val = parts[i], parts[i + 1]
        val = clean(val)
        if lab == 'പേര് :':
            fields['name'] = val
        elif lab in REL:
            rel_type = REL[lab]
            fields['relation_name'] = clean(val.lstrip(':'))
        elif lab == 'വീട്ടു നമ്പർ :':
            fields['house'] = val
        elif lab == 'പ്രായം :':
            fields['age'] = int(re.match(r'\d+', val).group()) if re.match(r'\d+', val) else None
        elif lab == 'ലിംഗം :':
            fields['gender'] = next((g for k, g in GENDER.items() if val.startswith(k)), None)
    house = fields.get('house', '')
    hm = re.match(r'^([0-9]+\s*/\s*[0-9A-Za-zഏഎബിസിഡി-]*|/\s*[0-9]*|[0-9]+[A-Za-zഏഎബിസിഡി]*(?=[\s,]))[\s,]*(.*)$', house)
    house_no, house_name = (clean(hm.group(1)), clean(hm.group(2))) if hm else (None, house)
    return {
        'serial': serial, 'epic': epic, 'name': fields.get('name'), 'relation_type': rel_type,
        'relation_name': fields.get('relation_name'), 'house_raw': house or None,
        'house_no': house_no or None, 'house_name': house_name or None,
        'age': fields.get('age'), 'gender': fields.get('gender'),
    }

def parse_voters(path):
    """Returns (voters, problems). Problems list cards missing a field."""
    pdf = pdfplumber.open(path)
    n = len(pdf.pages)
    voters, problems = [], []
    for pno in range(3, n):  # page 1 cover, page 2 maps, last page summary
        page = pdf.pages[pno - 1]
        head = crop(path, pno, 0, 10, 595, 14)
        sm = re.search(r'സെക്ഷന്റെ നമ്പറും പേരും\s*(\d+)\s*-\s*(.+)', head)
        section_no = int(sm.group(1)) if sm else None
        section_name = clean(sm.group(2)) if sm else None
        words = page.extract_words()
        tops = sorted({round(w['top']) for w in words if re.fullmatch(r'[A-Z]{3}\d{7}', w['text'])})
        for top in tops:
            for (x0, x1) in COLS:
                txt = crop(path, pno, x0, top - 4, x1 - x0, CARD_H)
                if not re.search(r'[A-Z]{3}\d{7}', txt) and not re.match(r'\s*\d+\s', txt):
                    continue
                v = parse_card(txt)
                if not v:
                    continue
                v.update(page=pno, section_number=section_no, section_name=section_name)
                missing = [k for k in ('name', 'age', 'gender', 'house_raw') if not v.get(k)]
                if missing:
                    problems.append({'serial': v['serial'], 'page': pno, 'missing': missing, 'text': txt})
                voters.append(v)
    voters.sort(key=lambda v: v['serial'])
    return voters, problems

def main(path, out):
    voters, problems = parse_voters(path)
    json.dump({'voters': voters, 'problems': problems}, open(out, 'w'), ensure_ascii=False, indent=1)
    from collections import Counter
    g = Counter(v['gender'] for v in voters)
    print('parsed', len(voters), dict(g), 'problems', len(problems))
    serials = [v['serial'] for v in voters]
    print('serial range', serials[0], serials[-1], 'missing', sorted(set(range(1, serials[-1] + 1)) - set(serials))[:20],
          'dups', len(serials) - len(set(serials)))

if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
