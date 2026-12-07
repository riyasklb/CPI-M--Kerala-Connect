-- 1. "Try again" in the app for an import that was not loaded or failed.
create or replace function public.roll_import_retry(p_job_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  update public.roll_import_jobs j set status = 'queued', message = '', started_at = null, finished_at = null
  where j.id = p_job_id
    and j.status in ('needs_review', 'failed')
    and j.ac_number = any (private.geo_ac_numbers());
  if not found then
    raise exception 'This upload cannot be tried again.' using errcode = '42501';
  end if;
end $$;

revoke execute on function public.roll_import_retry(uuid) from public, anon;
grant execute on function public.roll_import_retry(uuid) to authenticated;

-- 2. The importer can send a short note (for example "Serial 912: age not
-- printed on the roll") that is added to the job's message in the app.
do $$
declare
  d text := pg_get_functiondef('public.import_roll(uuid,jsonb)'::regprocedure);
  before text := d;
begin
  d := replace(d, $x$message = format('Loaded %s voters in %s families.%s%s', n_voters, n_houses,$x$,
                  $x$message = format('Loaded %s voters in %s families.%s%s%s', n_voters, n_houses,$x$);
  d := replace(d, $x$case when lb_id is null then ' Panchayat on the roll is not set up in the app yet.' else '' end)$x$,
                  $x$case when lb_id is null then ' Panchayat on the roll is not set up in the app yet.' else '' end,
      coalesce(' ' || nullif(p_payload ->> 'note', ''), ''))$x$);
  if d = before or position('%s%s%s' in d) = 0 or position($x$p_payload ->> 'note'$x$ in d) = 0 then
    raise exception 'import_roll text did not match; nothing changed';
  end if;
  execute d;
end $$;
