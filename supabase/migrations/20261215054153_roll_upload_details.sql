-- Every roll upload keeps: revision year, roll type, district, assembly
-- constituency, part number, publication date and import date.
-- District and constituency come from ac_number / ac_part_id (one place only).

alter table public.electoral_roll_documents add column if not exists imported_at timestamptz;
comment on column public.electoral_roll_documents.imported_at is 'When the voters of this roll were last loaded; null when only the PDF is kept.';

alter table public.roll_import_jobs
  add column if not exists revision_year int,
  add column if not exists roll_type text,
  add column if not exists published_date date;
comment on column public.roll_import_jobs.finished_at is 'For a loaded roll this is the import date.';

-- Year and type are known from the Election Commission file name at once; the
-- publication date is printed inside the roll and comes with the import.
create or replace function private.roll_job_details()
returns trigger
language plpgsql set search_path to ''
as $function$
declare m text[];
begin
  m := regexp_match(new.file_name, '^(\d{4})-(?:[A-Z]+-)?EROLLGEN-S11-\d+-([A-Za-z]+)-([A-Za-z]+)-', 'i');
  if m is not null then
    new.revision_year := coalesce(new.revision_year, m[1]::int);
    new.roll_type := coalesce(new.roll_type, m[2] || ' ' || regexp_replace(m[3], 'Roll$', ' Roll') || ' ' || m[1]);
  end if;
  return new;
end $function$;
revoke all on function private.roll_job_details() from public, anon, authenticated;
drop trigger if exists roll_import_jobs_details on public.roll_import_jobs;
create trigger roll_import_jobs_details before insert on public.roll_import_jobs
  for each row execute function private.roll_job_details();

do $$
declare
  src text := pg_get_functiondef('public.import_roll(uuid,jsonb)'::regprocedure);
  pair text[];
begin
  foreach pair slice 1 in array array[
    [$a$(c ->> 'revision_year')::int, c ->> 'roll_type', 'Special Summary Revision',$a$,
     $b$(c ->> 'revision_year')::int, c ->> 'roll_type',
      case when c ->> 'roll_type' ilike 'SIR %' then 'Special Intensive Revision' else 'Special Summary Revision' end,$b$],
    [$a$      page_count = coalesce(page_count, (c ->> 'pages')::int)
    where id = roll_id;
  end if;
$a$,
     $b$      page_count = coalesce(page_count, (c ->> 'pages')::int),
      revision_label = coalesce(revision_label, c ->> 'revision_label'),
      qualifying_date = coalesce(qualifying_date, (c ->> 'qualifying_date')::date),
      published_date = coalesce(published_date, (c ->> 'published_date')::date)
    where id = roll_id;
  end if;
  update public.electoral_roll_documents set imported_at = now() where id = roll_id;
$b$],
    [$a$status = 'done', voters_loaded = n_voters, households = n_houses, finished_at = now(),
$a$,
     $b$status = 'done', voters_loaded = n_voters, households = n_houses, finished_at = now(),
    revision_year = coalesce((c ->> 'revision_year')::int, revision_year),
    roll_type = coalesce(c ->> 'roll_type', roll_type),
    published_date = (c ->> 'published_date')::date,
$b$]]
  loop
    if (length(src) - length(replace(src, pair[1], ''))) / length(pair[1]) <> 1 then
      raise exception 'import_roll is not as expected; nothing changed.';
    end if;
    src := replace(src, pair[1], pair[2]);
  end loop;
  execute src;
end $$;

-- Rolls that are already in the app.
update public.electoral_roll_documents r set imported_at = coalesce(
  (select max(j.finished_at) from public.roll_import_jobs j where j.file_name = r.file_name and j.status = 'done'), r.created_at)
where r.imported_at is null and exists (select 1 from public.voters v where v.roll_document_id = r.id);
update public.electoral_roll_documents set roll_identification = 'Special Intensive Revision'
where roll_type ilike 'SIR %' and roll_identification = 'Special Summary Revision';
update public.roll_import_jobs j set
  revision_year = coalesce(j.revision_year, m.x[1]::int),
  roll_type = coalesce(j.roll_type, m.x[2] || ' ' || regexp_replace(m.x[3], 'Roll$', ' Roll') || ' ' || m.x[1]),
  published_date = coalesce(j.published_date, case when j.status = 'done' then
    (select r.published_date from public.electoral_roll_documents r where r.file_name = j.file_name limit 1) end)
from (select id, regexp_match(file_name, '^(\d{4})-(?:[A-Z]+-)?EROLLGEN-S11-\d+-([A-Za-z]+)-([A-Za-z]+)-', 'i') x from public.roll_import_jobs) m
where m.id = j.id and m.x is not null;
