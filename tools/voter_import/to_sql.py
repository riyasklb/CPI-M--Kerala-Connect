"""Writes SQL that loads parsed voters for one booth.

Usage: python3 -I to_sql.py <parsed.json> <ac_number> <part_number> <roll_file_name> > out.sql
Run as the database owner (migration or SQL editor); it replaces that roll's
voters and rebuilds the booth's households.
"""
import json, sys, collections
sys.path.insert(0, __file__.rsplit('/', 1)[0])
from households import group

def q(v):
    if v is None: return 'null'
    if isinstance(v, bool): return 'true' if v else 'false'
    if isinstance(v, int): return str(v)
    return "'" + str(v).replace("'", "''") + "'"

data = json.load(open(sys.argv[1]))['voters']
ac, part, roll_file = int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
houses = group(data)
part_sql = f"(select p.id from public.ac_polling_parts p join public.assembly_constituencies a on a.id = p.ac_id where a.ac_number = {ac} and p.part_number = {part})"
roll_sql = f"(select r.id from public.electoral_roll_documents r where r.ac_part_id = {part_sql} and r.file_name = {q(roll_file)})"
print('-- Voters of AC', ac, 'booth', part, 'from', roll_file)
print(f"delete from public.voters where roll_document_id = {roll_sql};")
print(f"delete from public.households where ac_part_id = {part_sql} and is_guess;")
rows = []
for k, vs in houses.items():
    label = collections.Counter(v['house_raw'] or v['name'] for v in vs).most_common(1)[0][0]
    hn = collections.Counter(v['house_no'] for v in vs if v['house_no']).most_common(1)
    rows.append(f"({q(k)}, {q(label)}, {q(hn[0][0] if hn else None)})")
print("insert into public.households (ac_part_id, house_key, label_ml, house_no)\nselect " + part_sql + ", v.k, v.l, v.n from (values\n  " + ",\n  ".join(rows) + "\n) as v(k, l, n);")
keymap = {v['serial']: k for k, vs in houses.items() for v in vs}
vrows = []
for v in data:
    vrows.append('(' + ', '.join(q(x) for x in [v['section_number'], v['serial'], v['epic'], v['name'], v['relation_type'],
                 v['relation_name'], v['house_raw'], v['house_no'], v['house_name'], v['age'], v['gender'],
                 v['section_number'] == 999, keymap[v['serial']]]) + ')')
print(f"""insert into public.voters (ac_part_id, roll_document_id, section_number, serial_no, epic, name_ml, relation_type,
  relation_name_ml, house_raw, house_no, house_name_ml, age, gender, is_overseas, household_id)
select {part_sql}, {roll_sql}, v.sec, v.sl, v.epic, v.nm, v.rt, v.rn, v.hr, v.hno, v.hname, v.age, v.g, v.ov,
       (select h.id from public.households h where h.ac_part_id = {part_sql} and h.house_key = v.hk)
from (values
  """ + ",\n  ".join(vrows) + "\n) as v(sec, sl, epic, nm, rt, rn, hr, hno, hname, age, g, ov, hk);")
