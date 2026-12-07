"""Groups voters into likely households (families) from house number and name.

The roll has no family field. Two entries are put in one house when the
number after the slash matches and the house names start the same, or, with
no number, when the house names match. Spelling in the roll varies
("13/133" vs "0/133", ല്‍ vs ൽ), so names and numbers are normalised first.
This is a best guess: admins can move people between houses in the app.
"""
import re, unicodedata

CHILLU = {'ല്‍': 'ൽ', 'ന്‍': 'ൻ', 'ര്‍': 'ർ', 'ള്‍': 'ൾ', 'ണ്‍': 'ൺ', 'ക്‍': 'ൿ'}
DROP = ['ഹൗസ്', 'ഹൌസ്', 'ഹൗസ', 'ഹൗ', 'ഹൌ', 'വീട്', 'house']

def norm_name(s):
    s = unicodedata.normalize('NFC', s or '')
    for k, v in CHILLU.items():
        s = s.replace(k, v)
    s = s.replace('‍', '').replace('‌', '')
    for d in DROP:
        s = s.replace(d, '')
    s = re.sub(r'[\s.,/0-9A-Za-z-]+', '', s)
    s = s.replace('ു', '').replace('ി', '').replace('്', '')  # vowel-sign noise between spellings
    return s

def house_number(no):
    if not no:
        return None
    m = re.search(r'/\s*(\d+)', no)
    return m.group(1) if m else (re.match(r'\d+', no).group() if re.match(r'\d+', no) else None)

def key(v):
    n = norm_name(v.get('house_name'))
    num = house_number(v.get('house_no'))
    if num and n:
        return f'{num}|{n[:4]}'
    if n:
        return f'-|{n[:7]}'
    return f'#|{v["serial"]}'

def group(voters):
    houses = {}
    for v in voters:
        houses.setdefault(key(v), []).append(v)
    # A nameless-number entry joins a numbered house with the same name start.
    by_name = {}
    for k in houses:
        if not k.startswith('-|'):
            by_name.setdefault(k.split('|', 1)[1], []).append(k)
    for k in [k for k in houses if k.startswith('-|')]:
        cands = [c for nm, cs in by_name.items() if k[2:].startswith(nm) for c in cs]
        if len(cands) == 1:
            houses[cands[0]].extend(houses.pop(k))
    return houses
