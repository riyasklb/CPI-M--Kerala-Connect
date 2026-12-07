# Edappal geography: research notes (demo scope)

Malappuram → Thavanur (AC 47) → Edappal Grama Panchayat → wards → polling stations.
Sources accessed **7 Dec 2026**. Scope: every SEC ward and local-body polling station in Edappal, plus **one** Assembly booth (AC 47, Part 185) taken from the official roll PDF.

## 1. Verified hierarchy

| Level | Value | Status | Evidence |
|---|---|---|---|
| State | Kerala (ECI state code S11) | verified | ECI roll file name and portal |
| District | Malappuram | verified | Roll cover, Part 185 |
| Parliamentary constituency | 7 – Ponnani (General) | verified | Roll cover, Part 185 |
| Assembly Constituency | 47 – Thavanur (General) | verified | Roll cover, Part 185 |
| Local body | Edappal Grama Panchayat, Ponnani block, Ponnani taluk | verified | Roll cover (Panchayat / Block / Taluk fields) and SEC list |
| Local body SEC code | G10094 | derived | Common prefix of all 21 SEC ward codes. It is not printed as a separate field |
| Edappal ⊂ Thavanur | at least partly | verified (partial) | Part 185 of AC 47 lists Panchayat = Edappal. Whether **all** of Edappal lies in Thavanur is UNVERIFIED |

## 2. Ward count: **21**, not 20

The SEC "Polling Station List of Edappal" shows **21 wards** (G10094001–G10094021) and **31 polling stations**. The task's estimate of ~20 is wrong. The page doesn't say why the count is 21. A recent ward delimitation is the likely reason, but that is **not verified** here. Ward numbers come from the last three digits of each ward code.

| # | Ward code | Ward name | SEC stations |
|---|---|---|---|
| 1 | G10094001 | THUYYAM NORTH | 2 |
| 2 | G10094002 | THATTANPADI | 1 |
| 3 | G10094003 | PONNAZHIKKARA | 1 |
| 4 | G10094004 | THARAYKKAL | 1 |
| 5 | G10094005 | POLPPAKKARA | 2 |
| 6 | G10094006 | PERUMPARAMBA | 1 |
| 7 | G10094007 | VAIDHYAR PADI | 1 |
| 8 | G10094008 | POROOKKARA | 1 |
| 9 | G10094009 | EDAPPAL ANGAADI | 1 |
| 10 | G10094010 | EDAPPAL CENTRE | 1 |
| 11 | G10094011 | THALAMUNDA | 2 |
| 12 | G10094012 | VENGINIKKARA | 1 |
| 13 | G10094013 | PONKUNNU | 1 |
| 14 | G10094014 | PULIKKAD | 2 |
| 15 | G10094015 | KOTTAPURAM | 1 |
| 16 | G10094016 | KOLOLAMB | 2 |
| 17 | G10094017 | VAIDHYAR MOOLA | 2 |
| 18 | G10094018 | POOKKARATHARA | 2 |
| 19 | G10094019 | AYILAKKAD EAST | 2 |
| 20 | G10094020 | AYILAKKAD WEST | 2 |
| 21 | G10094021 | THUYYAM SOUTH | 2 |

The full station list, with building and room or side, is in `sec_edappal_polling_stations.csv`. The building and side columns are parsed from the official station name, which is kept verbatim alongside them.

## 3. Assembly booth: AC 47, Part 185 (separate dataset)

| Field | Value |
|---|---|
| Polling station | 185 – ഗവ. അപ്പര്‍ പ്രൈമറി സ്കൂള്‍, കോലളമ്പ് (Govt. Upper Primary School, Kolalamb: transliteration) |
| Type / auxiliary stations | General / 0 |
| Sections | 1 – കോലൊളമ്പ് ഭാഗം 1 (serials 1–723); 999 – Overseas electors (serials 724–738) |
| Post office / police station / PIN | Kololamb / Ponnani / 679576 |
| Electors | Male 355, Female 383, Third gender 0, **Total 738** |
| Roll | SSR Draft Roll 2027 (Revision1), qualifying date 01-01-2027, published 12-11-2026, Malayalam, with photos, 29 pages |

Only the cover (page 1) and the summary (page 29) were used. No individual voter entries were extracted or stored.

## 4. Mapping discrepancies and open questions

1. **Ward ↔ Part 185 is UNVERIFIED.** There are two candidates:
   - **Ward 16 KOLOLAMB.** The roll's section name "Kololamb Bhagam 1" matches the ward name, and its SEC stations are in G.U.P. School, Kololamba.
   - **Ward 14 PULIKKAD.** Its SEC stations are in the same school (East-West building), but the names don't match.
   No official ward-to-part concordance was found. Possible sources: the SEC ward-wise roll, the delimitation notification, or confirmation from the ERO.
2. **House-number prefix.** Most house numbers in Part 185 start with "13/". This may reflect older panchayat ward numbering. It doesn't match current ward codes 014 or 016, so treat it as a lead only.
3. **Spelling variants** of the same place: Kololamb, Kololamba, Kololambam (SEC); കോലൊളമ്പ്, കോലളമ്പ്, കോലൊളംമ്പ് (roll). Match on codes, never on names.
4. **Different datasets.** SEC has 31 local-body stations with codes that restart at 001 in every ward. ECI parts are numbered across the whole AC (185 here). Never merge these identifiers.
5. **Draft roll.** Part 185 comes from the 2027 *draft* roll. When the final roll is published, add it as a new `electoral_roll_documents` row. Don't overwrite the draft row.
6. **SEC list date.** The SEC page shows no publication date, so only the access date is recorded.
7. **Not yet collected:** the other AC 47 parts that cover Edappal, and a CEO Kerala cross-check of AC polling-station names (CEO Kerala polling station list).

## 5. Getting official booth-wise roll PDFs

- **Portal:** https://voters.eci.gov.in/download-eroll?stateCode=S11. These fields were checked on the live page on 7 Dec 2026.
- **Fields:** State (Kerala) → Year of Revision (2027 / 2026 / 2025 / 2024) → Roll Type (currently "SSR DraftRoll - 2027") → District (MALAPPURAM) → Assembly Constituency ("47 - THAVANUR") → Language → select Part(s) → CAPTCHA → "Download Selected PDFs". There is also a "Download SIR Draft Roll for full AC" option.
- **CAPTCHA:** required. Download by hand. Don't automate or bypass it.
- **Public API:** none documented. The app should store an official link, or a PDF the admin uploads, together with its revision metadata.
- **File-name pattern** (useful for checking uploads): `2027-EROLLGEN-S11-47-SSR-DraftRoll-Revision1-MAL-185-WI.pdf` = year, state S11, AC 47, roll type, revision, language MAL, part 185, WI = with images.

## 6. Recommended Flutter admin import workflow

1. **Select scope.** District → AC → Local body, using cascading dropdowns read from `districts`, `assembly_constituencies` and `local_bodies`.
2. **Import SEC wards and stations.** The admin pastes the SEC page URL or uploads a CSV in this repo's format. An Edge Function or client parser creates an `import_history` row (status `running`), upserts on `ward_code` and `(ward_id, station_code)`, and counts rows inserted, updated and flagged.
3. **Import AC parts.** For each part PDF: upload it to the private `electoral-rolls` bucket. The admin types (or confirms) the cover fields and summary totals. Store the SHA-256 and the revision metadata. Never parse voter rows.
4. **Review queue.** List rows flagged as `unverified` or `candidate` (new codes, name changes, unmatched parts). Show both datasets side by side, and show the shared building as a hint, not as proof.
5. **Verify.** An authorised reviewer attaches a `data_sources` row and sets `status = 'verified'`. The database refuses `verified` without a reviewer, a review time and a source.
6. **Publish.** Set `import_history.status = 'published'`. Member-facing screens read only `verified` rows.
7. **Audit.** Every insert, update and delete on the geography tables is written to `audit_logs`, which the State office can read.

## Files

| File | Contents |
|---|---|
| `edappal_geography.json` | Full hierarchy: district → AC → local body → wards → SEC stations, plus AC parts, mappings, roll documents and sources |
| `sec_edappal_wards.csv` | 21 wards |
| `sec_edappal_polling_stations.csv` | 31 SEC stations |
| `eci_ac47_polling_parts.csv` | AC 47 Part 185 |
| `ward_ac_part_mappings.csv` | 2 candidate mappings (UNVERIFIED) |
| `electoral_roll_documents.csv` | Metadata for the Part 185 roll |
| `../../../supabase/migrations/20261207090000_geography_and_polling_stations.sql` | Schema, RLS, audit triggers, private bucket |
| `../../../supabase/migrations/20261207090100_seed_edappal_geography.sql` | Seed of the data above |

## Sources

- State Election Commission, Kerala. *Polling Station List of Edappal.* https://sec.kerala.gov.in/public/ps/ps/96efa22d-1634-40bd-af2b-13454ef78c61. No publication date shown; accessed 2026-12-07.
- Election Commission of India / CEO Kerala. *Electoral Roll 2027, AC 47 Thavanur, Part 185, SSR Draft Roll* (file `2027-EROLLGEN-S11-47-SSR-DraftRoll-Revision1-MAL-185-WI.pdf`). Published 2026-11-12; supplied by the user on 2026-12-07.
- Election Commission of India. *Download Electoral Roll.* https://voters.eci.gov.in/download-eroll?stateCode=S11. Accessed 2026-12-07.

## 7. Who manages this in the app

| Person | Test login | Area | Can edit | Can mark "verified" |
|---|---|---|---|---|
| Nasar | 9000000008 | Edappal Grama Panchayat | Edappal wards, SEC stations, Edappal booths and their roll PDFs | No |
| Arif | 9000000009 | Thavanur AC (47) | Everything in Thavanur, including all of Edappal and every AC 47 booth | Yes |
| State office | existing logins | All of Kerala | Everything | Yes |

These roles are stored in the `geo_admins` table and assigned by the State office. Anyone who edits a verified record without verify rights must set it back to "unverified", so Arif reviews it again.

## 8. In the app

Code is in `lib/geography/`: data and rights in `geo_repository.dart`, screens in `screens/`.

- **Nasar or Arif** (no committee seat) log in as a new `dataAdmin` session role. Their **Party** tab becomes **Booths & wards**.
- **State office** (and any committee member who also has a geography role) gets a **Booths & wards** card on the Party dashboard, under Quick actions.
- **Screens:**
  - Booths & wards home: your areas, a "waiting for your check" count for verifiers, and a link to the ECI roll portal.
  - Wards: the 21 Edappal wards. Each ward shows its SEC polling stations and its linked Assembly booths, with a "Link a booth" button.
  - Booths: Assembly booths. Each booth shows the roll cover details, elector totals, areas, linked wards, and roll PDFs (with an "Add roll PDF" button).
  - Waiting for your check (verifiers only): Verify / Reject buttons. Verifying a link asks which official document confirms it.
- **Malayalam** strings for these screens are in `lib/l10n/ml_strings_geo.dart`.

Originals of the edited app files are in `CPIM Kerala Connect backups/before_booths_wards/`.

## 9. Voter lists

- **Source:** official roll PDFs. Every text field is read (serial, voter ID, name, relation, house, age, gender, section). The roll PDFs contain no voter photos.
- **Who can see:** Nasar and Arif for their own areas, plus the State office. The app has no direct table access; it calls `voter_list`, `voter_households`, `voter_summary` and `voter_set_note`, which check the area. Every list is recorded in `voter_access_log`.
- **Views:** booth-wise, whole panchayat, and families (a house-number and house-name guess). Ward-wise needs the SEC ward roll and stays empty until it is imported.
- **Field notes:** status (abroad, shifted, died, not voting, duplicate), employment and remark. These are kept in `voter_field_notes`, separate from roll data, and every change is audited.
- **Importing a roll:** run `tools/voter_import/parse_roll.py roll.pdf out.json`, then `to_sql.py out.json <AC> <booth> <file name> > supabase/voter_imports/x.sql`. Then run that file in the Supabase SQL editor. The roll PDF must already be added to the booth in the app. `supabase/voter_imports/` is git-ignored: never commit voter data.

## 10. Bulk roll import

- **In the app:** Booths & wards → **Upload roll PDFs**. Pick any number of Election Commission roll PDFs. The constituency and booth are read from each file name, and only your own constituencies are accepted. The PDFs go to the private `electoral-rolls` bucket and join the queue (`roll_import_jobs`).
- **Worker:** `tools/voter_import/import_worker.py` runs in GitHub Actions (`.github/workflows/import-rolls.yml`, hourly, or by hand with "Run workflow"). For each roll it:
  1. reads the cover and every voter with poppler;
  2. checks the number of voters, men and women, and the serial numbers, against the roll's own totals;
  3. calls `import_roll()`, which creates or updates the booth, sections, roll document, voters and families in one transaction.
  A roll that doesn't add up is marked "Needs attention", and nothing is loaded from it.
- **Field notes** move to a newer roll of the same booth by voter ID. Booth details already verified are never overwritten.
- **Setup (one time):**
  1. Copy `tools/voter_import/import-rolls.yml` to `.github/workflows/`.
  2. In GitHub, add the repository secrets `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY`.
  3. Push.
- **Privacy:** Actions logs show only job ids, booth numbers and counts. The service-role key lives only in GitHub secrets, never in the app.
- **Search:** both the stored text and what you type are normalised (NFC, standard chillu letters), so names typed on a phone keyboard match the roll.
