"""Reads page 1 (cover) of an ECI Kerala roll PDF: booth, sections, places,
dates and totals. Text comes from pdftotext -raw, which keeps Malayalam in
reading order."""
import re, subprocess, unicodedata

def _page_text(path, page):
    raw = subprocess.run(['pdftotext', '-f', str(page), '-l', str(page), '-raw', path, '-'],
                         capture_output=True, text=True, check=True).stdout
    # The rolls store some vowel signs in two parts (ോ as േ + ാ); NFC joins them.
    return unicodedata.normalize('NFC', raw)

def _after(label, text):
    # Same line only: city rolls leave the panchayat empty.
    m = re.search(re.escape(label) + r'[ \t]*:[ \t]*(.*)', text)
    return (m.group(1).strip() or None) if m else None

def _date(s):
    m = re.search(r'(\d{2})-(\d{2})-(\d{4})', s or '')
    return f'{m.group(3)}-{m.group(2)}-{m.group(1)}' if m else None

def parse_cover(path):
    t = _page_text(path, 1)
    lines = [l.strip() for l in t.splitlines()]
    ac = re.search(r'സംവരണ പദവിയും\s*:\s*(\d+)\s*-\s*(.+?)\s*\((.+?)\)\s*ഭാഗം നമ്പർ\s*:\s*(\d+)', t)
    pc = re.search(r'ലോകസഭാ മണ്ഡലത്തിന്റെ.*?:\s*(\d+)\s*-\s*(.+?)\s*\((.+?)\)', t)
    out = {
        'ac_number': int(ac.group(1)) if ac else None,
        'ac_name_ml': ac.group(2).strip() if ac else None,
        'part_number': int(ac.group(4)) if ac else None,
        'pc_number': int(pc.group(1)) if pc else None,
        'pc_name_ml': pc.group(2).strip() if pc else None,
        'revision_year': int(m.group(1)) if (m := re.search(r'പട്ടിക പുതുക്കൽ വർഷം\s*(\d{4})', t)) else None,
        'qualifying_date': _date(_after('യോഗ്യതാ നിർണ്ണയ തീയതി', t) or (m.group(1) if (m := re.search(r'യോഗ്യതാ നിർണ്ണയ തീയതി\s*(\S+)', t)) else '')),
        'roll_kind_ml': (m.group(1).strip() if (m := re.search(r'പട്ടികപുതുക്കലിന്റെ സ്വഭാവം\s*(.+)', t)) else None),
        'published_date': _date(m.group(1) if (m := re.search(r'പ്രസിദ്ധീകരിച്ച തീയതി\s*(\S+)', t)) else ''),
        'main_town_ml': _after('പ്രധാന ടൌൺ /വില്ലേജ്', t),
        'post_office_ml': _after('പോസ്റ്റ് ഓഫീസ്', t),
        'police_station_ml': _after('പോലീസ് സ്റ്റേഷൻ', t),
        'panchayat_ml': _after('പഞ്ചായത്ത്', t),
        'block_ml': _after('ബ്ലോക്ക്', t),
        'taluk_ml': _after('താലൂക്ക്', t),
        'district_ml': _after('ജില്ല', t),
        'pincode': (m.group(1) if (m := re.search(r'പിൻകോഡ്\s*:\s*(\d{6})', t)) else None),
    }
    # Sections: lines like "1-കോലൊളമ്പ് ഭാഗം 1" between the section heading and the places.
    sections = []
    try:
        i = next(k for k, l in enumerate(lines) if 'സെക്ഷന്റെ നമ്പറും പേരും' in l)
        for l in lines[i + 1:]:
            # A booth with one section has it on the same line as the town.
            l = l.split('പ്രധാന ടൌൺ')[0].strip()
            m = re.match(r'^(\d+)\s*-\s*(.+)$', l)
            if not m or ':' in l:
                break
            sections.append({'number': int(m.group(1)), 'name_ml': m.group(2).strip()})
    except StopIteration:
        pass
    out['sections'] = sections
    # Polling station number, name and address.
    m = re.search(r'വോട്ടെടുപ്പ് കേന്ദ്രത്തിന്റെ നമ്പറും പേരും\s*:\s*\n?\s*(\d+)\s*-\s*'
                  r'(.+?)(?=\n\s*(?:വോട്ടെടുപ്പ് കേന്ദ്രത്തിന്റെ|ഈ പാർട്ടിലെ|4\.)|\Z)', t, re.S)
    out['station_number'] = int(m.group(1)) if m else None
    out['station_name_ml'] = re.sub(r'\s+', ' ', m.group(2)).strip() if m else None
    m = re.search(r'വോട്ടെടുപ്പ് കേന്ദ്രത്തിന്റെ വിലാസം\s*:\s*\n(.+?)\n(?:ഈ പാർട്ടിലെ|4\.)', t, re.S)
    out['station_address_ml'] = re.sub(r'\s+', ' ', m.group(1)).strip() if m else None
    m = re.search(r'\(പുരുഷൻ\s*\n?/സ്ത്രീ/ ജനറൽ \)\s*\n(\S+)', t)
    out['station_type_ml'] = m.group(1).strip() if m else None
    out['station_type'] = {'ജനറല്‍': 'General', 'ജനറൽ': 'General', 'പുരുഷൻ': 'Male', 'സ്ത്രീ': 'Female'}.get(out['station_type_ml'] or '', out['station_type_ml'])
    m = re.search(r'സ്റ്റേഷനുകളുടെ എണ്ണം\s*:\s*\n?\s*(\d+)', t)
    out['auxiliary_count'] = int(m.group(1)) if m else 0
    # Totals: "start end male female third total".
    m = re.search(r'ആകെ\s*\n(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)', t)
    if m:
        out['serial_from'], out['serial_to'], out['male'], out['female'], out['third_gender'], out['total'] = map(int, m.groups())
    out['pages'] = int(m.group(1)) if (m := re.search(r'ആകെ പേജുകൾ\s*(\d+)', t)) else None
    return out

if __name__ == '__main__':
    import json, sys
    print(json.dumps(parse_cover(sys.argv[1]), ensure_ascii=False, indent=1))
