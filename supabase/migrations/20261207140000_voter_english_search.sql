-- Search voters in English (Manglish) as well as Malayalam.
--
-- Each Malayalam name, relation name and house name is written out in Latin
-- letters (private.ml_latin) and reduced to a sound key (private.lat_key),
-- so "majeed", "majid" and "Majeedh" all find മജീദ്. A consonant skeleton
-- (private.lat_skel) catches vowel differences such as "mohammed" and
-- "muhammad". The keys are filled by triggers, so new imports get them too.

-- 1. Malayalam to Latin letters ---------------------------------------------

create or replace function private.ml_latin(t text)
returns text language plpgsql immutable parallel safe set search_path = '' as $$
declare
  s text := private.ml_norm(t);
  out text := '';
  ch text;
  part text;
  pending boolean := false;  -- a consonant waiting for its vowel
  init record;
begin
  if s = '' then return ''; end if;
  -- Initials are read as English letters: "സി വി" is "C V", "കെ." is "K."
  for init in select * from (values
      ('എ', 'a'), ('ബി', 'b'), ('സി', 'c'), ('ഡി', 'd'), ('ഇ', 'e'), ('എഫ്', 'f'), ('ജി', 'g'),
      ('എച്ച്', 'h'), ('ഐ', 'i'), ('ജെ', 'j'), ('കെ', 'k'), ('എൽ', 'l'), ('എം', 'm'), ('എൻ', 'n'),
      ('ഒ', 'o'), ('പി', 'p'), ('ക്യു', 'q'), ('ആർ', 'r'), ('എസ്', 's'), ('ടി', 't'), ('യു', 'u'),
      ('വി', 'v'), ('ഡബ്ല്യു', 'w'), ('എക്സ്', 'x'), ('വൈ', 'y'), ('ഇസഡ്', 'z')) m(ml, en)
  loop
    s := regexp_replace(s, '(^|[\s.,])' || init.ml || '(?=$|[\s.,])', '\1' || init.en, 'g');
  end loop;
  for i in 1 .. char_length(s) loop
    ch := substr(s, i, 1);
    part := case ch
      when 'ക' then 'k' when 'ഖ' then 'kh' when 'ഗ' then 'g' when 'ഘ' then 'gh' when 'ങ' then 'ng'
      when 'ച' then 'ch' when 'ഛ' then 'chh' when 'ജ' then 'j' when 'ഝ' then 'jh' when 'ഞ' then 'nj'
      when 'ട' then 't' when 'ഠ' then 'th' when 'ഡ' then 'd' when 'ഢ' then 'dh' when 'ണ' then 'n'
      when 'ത' then 'th' when 'ഥ' then 'th' when 'ദ' then 'd' when 'ധ' then 'dh' when 'ന' then 'n'
      when 'പ' then 'p' when 'ഫ' then 'f' when 'ബ' then 'b' when 'ഭ' then 'bh' when 'മ' then 'm'
      when 'യ' then 'y' when 'ര' then 'r' when 'റ' then 'r' when 'ല' then 'l' when 'ള' then 'l'
      when 'ഴ' then 'zh' when 'വ' then 'v' when 'ശ' then 'sh' when 'ഷ' then 'sh' when 'സ' then 's'
      when 'ഹ' then 'h'
    end;
    if part is not null then                       -- consonant
      if pending then out := out || 'a'; end if;
      out := out || part;
      pending := true;
      continue;
    end if;
    part := case ch                                -- vowel sign
      when 'ാ' then 'aa' when 'ി' then 'i' when 'ീ' then 'ee' when 'ു' then 'u' when 'ൂ' then 'oo'
      when 'ൃ' then 'ri' when 'െ' then 'e' when 'േ' then 'e' when 'ൈ' then 'ai' when 'ൊ' then 'o'
      when 'ോ' then 'o' when 'ൌ' then 'au' when 'ൗ' then 'au'
    end;
    if part is not null then
      out := out || part;
      pending := false;
      continue;
    end if;
    if ch = '്' then                               -- virama: no vowel
      pending := false;
      continue;
    end if;
    if pending then out := out || 'a'; pending := false; end if;
    out := out || case ch
      when 'അ' then 'a' when 'ആ' then 'aa' when 'ഇ' then 'i' when 'ഈ' then 'ee' when 'ഉ' then 'u'
      when 'ഊ' then 'oo' when 'ഋ' then 'ri' when 'എ' then 'e' when 'ഏ' then 'e' when 'ഐ' then 'ai'
      when 'ഒ' then 'o' when 'ഓ' then 'o' when 'ഔ' then 'au'
      when 'ം' then 'm' when 'ഃ' then 'h'
      when 'ൺ' then 'n' when 'ൻ' then 'n' when 'ർ' then 'r' when 'ൽ' then 'l' when 'ൾ' then 'l' when 'ൿ' then 'k'
      else ch
    end;
  end loop;
  if pending then out := out || 'a'; end if;
  -- ന്റ is said "nt", റ്റ is said "tt".
  return replace(replace(out, 'nr', 'nt'), 'rr', 'tt');
end $$;

-- 2. Sound key: the same for common English spellings of one name ---------

create or replace function private.lat_key(t text)
returns text language plpgsql immutable parallel safe set search_path = '' as $$
declare
  s text := lower(coalesce(t, ''));
begin
  s := regexp_replace(s, '[^a-z]+', ' ', 'g');
  s := replace(s, 'zh', 'l');
  s := replace(s, 'sh', 's');
  s := replace(s, 'ch', 'c');
  s := replace(s, 'th', 't');
  s := replace(s, 'dh', 'd');
  s := replace(s, 'ph', 'f');
  s := replace(s, 'kh', 'k');
  s := replace(s, 'gh', 'g');
  s := replace(s, 'bh', 'b');
  s := replace(s, 'jh', 'j');
  s := replace(s, 'ck', 'k');
  s := replace(s, 'x', 'ks');
  s := replace(s, 'q', 'k');
  s := replace(s, 'w', 'v');
  s := replace(s, 'z', 's');
  s := replace(s, 'ee', 'i');
  s := replace(s, 'oo', 'u');
  s := replace(s, 'ou', 'u');
  s := replace(s, 'y', 'i');
  s := regexp_replace(s, '([a-z])\1+', '\1', 'g');      -- kk -> k, aa -> a
  s := regexp_replace(s, 'h([^aeiou ]|$)', '\1', 'g');  -- stray h: "majeedh"
  s := trim(regexp_replace(s, ' +', ' ', 'g'));
  -- Initials written apart or together match: "c v" and "cv" are both "cv".
  return regexp_replace(s, '\m([a-z])\M (?=[a-z]\M)', '\1', 'g');
end $$;

-- Consonants only (first letter of each word kept), for vowel differences.
create or replace function private.lat_skel(k text)
returns text language sql immutable parallel safe set search_path = '' as $$
  select regexp_replace(regexp_replace(coalesce(k, ''), '(\S)[aeiou]+', '\1', 'g'), '([a-z])\1+', '\1', 'g')
$$;

-- English spelling for showing: "abdul majeed" -> "Abdul Majeed".
create or replace function private.ml_english(t text)
returns text language sql immutable parallel safe set search_path = '' as $$
  select nullif(initcap(replace(replace(private.ml_latin(t), 'aa', 'a'), 'thth', 'tth')), '')
$$;

-- 3. Stored keys ---------------------------------------------------------

alter table public.voters
  add column name_en text,
  add column name_key text,
  add column name_skel text,
  add column other_key text,
  add column other_skel text;

alter table public.households add column label_key text;

create or replace function private.voter_search_keys()
returns trigger language plpgsql set search_path = '' as $$
declare
  other text := private.lat_key(private.ml_latin(concat_ws(' ', new.relation_name_ml, new.house_name_ml, new.house_raw)));
begin
  new.name_en := private.ml_english(new.name_ml);
  new.name_key := private.lat_key(private.ml_latin(new.name_ml));
  new.name_skel := private.lat_skel(new.name_key);
  new.other_key := other;
  new.other_skel := private.lat_skel(other);
  return new;
end $$;

create trigger voters_search_keys before insert or update of name_ml, relation_name_ml, house_name_ml, house_raw
  on public.voters for each row execute function private.voter_search_keys();

create or replace function private.household_search_key()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.label_key := private.lat_key(private.ml_latin(new.label_ml));
  return new;
end $$;

create trigger households_search_key before insert or update of label_ml
  on public.households for each row execute function private.household_search_key();

update public.voters set name_ml = name_ml;
update public.households set label_ml = label_ml;

-- 4. Voter list: English search, best matches first -------------------------

drop function if exists public.voter_list(uuid, uuid, uuid, text, text, int, int, int, uuid, text, text, text, boolean, boolean, int, int);

create function public.voter_list(
  p_part_id uuid default null,
  p_local_body_id uuid default null,
  p_ward_id uuid default null,
  p_search text default null,
  p_gender text default null,
  p_age_min int default null,
  p_age_max int default null,
  p_section int default null,
  p_household_id uuid default null,
  p_status text default null,
  p_leaning text default null,
  p_need text default null,
  p_updated boolean default null,
  p_has_phone boolean default null,
  p_limit int default 200,
  p_offset int default 0
) returns table (
  id uuid, ac_part_id uuid, part_number int, section_number int, serial_no int, epic text,
  name_ml text, name_en text, relation_type text, relation_name_ml text, house_raw text, house_no text,
  house_name_ml text, age int, gender text, is_overseas boolean, household_id uuid,
  household_label text, ward_id uuid, ward_source text,
  leaning text, status text, needs text[], phone text, employment text, remark text,
  updated_at timestamptz, updated_by_name text, total_count bigint
) language plpgsql security definer set search_path = '' as $$
declare
  parts uuid[] := private.voter_part_ids();
  q text := nullif(private.ml_norm(p_search), '');
  -- English letters in the search: also match by sound.
  lq text := case when p_search ~ '[A-Za-z]' then nullif(private.lat_key(p_search), '') end;
  ls text := case when p_search ~ '[A-Za-z]' then private.lat_skel(private.lat_key(p_search)) end;
  skel_ok boolean;
  n int;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if p_part_id is null and p_local_body_id is null and p_ward_id is null then
    raise exception 'Choose a booth, local body or ward.' using errcode = '22023';
  end if;
  -- A skeleton of one or two letters matches almost everyone.
  skel_ok := length(replace(coalesce(ls, ''), ' ', '')) >= 3;
  return query
  select v.id, v.ac_part_id, p.part_number, v.section_number, v.serial_no, v.epic,
         v.name_ml, v.name_en, v.relation_type, v.relation_name_ml, v.house_raw, v.house_no,
         v.house_name_ml, v.age, v.gender, v.is_overseas, v.household_id,
         h.label_ml, v.ward_id, v.ward_source,
         f.leaning, f.status, coalesce(f.needs, '{}'), f.phone, f.employment, f.remark,
         f.updated_at, m.full_name, count(*) over ()
  from public.voters v
  join public.ac_polling_parts p on p.id = v.ac_part_id
  left join public.households h on h.id = v.household_id
  left join public.voter_field_notes f on f.voter_id = v.id
  left join public.members m on m.user_id = f.updated_by
  where v.ac_part_id = any (parts)
    and (p_part_id is null or v.ac_part_id = p_part_id)
    and (p_local_body_id is null or p.local_body_id = p_local_body_id)
    and (p_ward_id is null or v.ward_id = p_ward_id)
    and (q is null or private.ml_norm(v.name_ml) like '%' || q || '%'
         or private.ml_norm(v.relation_name_ml) like '%' || q || '%'
         or private.ml_norm(v.house_raw) like '%' || q || '%'
         or lower(v.epic) like q || '%' or v.serial_no::text = q
         or f.phone like q || '%'
         or (lq is not null and (v.name_key like '%' || lq || '%' or v.other_key like '%' || lq || '%'))
         or (skel_ok and (v.name_skel like '%' || ls || '%' or v.other_skel like '%' || ls || '%')))
    and (p_gender is null or v.gender = p_gender)
    and (p_age_min is null or v.age >= p_age_min)
    and (p_age_max is null or v.age <= p_age_max)
    and (p_section is null or v.section_number = p_section)
    and (p_household_id is null or v.household_id = p_household_id)
    and (p_status is null or (p_status = 'none' and f.status is null) or f.status = p_status)
    and (p_leaning is null or (p_leaning = 'none' and f.leaning is null) or f.leaning = p_leaning)
    and (p_need is null or p_need = any (f.needs))
    and (p_updated is null or (f.voter_id is not null) = p_updated)
    and (p_has_phone is null or (f.phone is not null) = p_has_phone)
  order by
    case
      when lq is null then 0
      when (' ' || v.name_key) like '% ' || lq || '%' then 0   -- a name word starts with it
      when v.name_key like '%' || lq || '%' then 1
      when skel_ok and v.name_skel like '%' || ls || '%' then 2
      else 3                                                  -- father/husband or house name
    end,
    p.part_number, v.serial_no
  limit least(coalesce(p_limit, 200), 500) offset coalesce(p_offset, 0);
  get diagnostics n = row_count;
  insert into public.voter_access_log (action, ac_part_id, local_body_id, ward_id, filters, row_count)
  values ('list', p_part_id, p_local_body_id, p_ward_id, jsonb_strip_nulls(jsonb_build_object(
    'search', p_search, 'gender', p_gender, 'age_min', p_age_min, 'age_max', p_age_max,
    'section', p_section, 'household', p_household_id, 'status', p_status, 'leaning', p_leaning,
    'need', p_need, 'updated', p_updated, 'has_phone', p_has_phone, 'offset', p_offset)), n);
end $$;

-- 5. Families: English search too --------------------------------------------

create or replace function public.voter_households(
  p_part_id uuid default null,
  p_local_body_id uuid default null,
  p_search text default null
) returns table (
  id uuid, ac_part_id uuid, part_number int, label_ml text, house_no text, is_guess boolean,
  members bigint, men bigint, women bigint, first_time bigint, oldest int,
  updated bigint, with_us bigint, undecided bigint, against bigint, follow_up bigint
) language plpgsql security definer set search_path = '' as $$
declare
  parts uuid[] := private.voter_part_ids();
  q text := nullif(private.ml_norm(p_search), '');
  lq text := case when p_search ~ '[A-Za-z]' then nullif(private.lat_key(p_search), '') end;
  n int;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  return query
  select h.id, h.ac_part_id, p.part_number, h.label_ml, h.house_no, h.is_guess,
         count(v.id), count(v.id) filter (where v.gender = 'male'),
         count(v.id) filter (where v.gender = 'female'),
         count(v.id) filter (where v.age <= 21), max(v.age),
         count(f.voter_id),
         count(f.voter_id) filter (where f.leaning in ('supporter', 'leaning_us')),
         count(f.voter_id) filter (where f.leaning = 'undecided'),
         count(f.voter_id) filter (where f.leaning in ('leaning_away', 'opposed')),
         count(f.voter_id) filter (where 'follow_up' = any (f.needs))
  from public.households h
  join public.ac_polling_parts p on p.id = h.ac_part_id
  join public.voters v on v.household_id = h.id
  left join public.voter_field_notes f on f.voter_id = v.id
  where h.ac_part_id = any (parts)
    and (p_part_id is null or h.ac_part_id = p_part_id)
    and (p_local_body_id is null or p.local_body_id = p_local_body_id)
    and (p_part_id is not null or p_local_body_id is not null)
    and (q is null or private.ml_norm(h.label_ml) like '%' || q || '%'
         or exists (select 1 from public.voters x where x.household_id = h.id
                    and private.ml_norm(x.name_ml) like '%' || q || '%')
         or (lq is not null and (h.label_key like '%' || lq || '%'
             or exists (select 1 from public.voters x where x.household_id = h.id
                        and x.name_key like '%' || lq || '%'))))
  group by h.id, p.part_number
  order by p.part_number, min(v.serial_no);
  get diagnostics n = row_count;
  insert into public.voter_access_log (action, ac_part_id, local_body_id, filters, row_count)
  values ('households', p_part_id, p_local_body_id, jsonb_strip_nulls(jsonb_build_object('search', p_search)), n);
end $$;

revoke execute on function
  public.voter_list(uuid, uuid, uuid, text, text, int, int, int, uuid, text, text, text, boolean, boolean, int, int),
  public.voter_households(uuid, uuid, text) from public, anon;
grant execute on function
  public.voter_list(uuid, uuid, uuid, text, text, int, int, int, uuid, text, text, text, boolean, boolean, int, int),
  public.voter_households(uuid, uuid, text) to authenticated;
revoke execute on function private.ml_latin(text), private.lat_key(text), private.lat_skel(text),
  private.ml_english(text) from public, anon;
