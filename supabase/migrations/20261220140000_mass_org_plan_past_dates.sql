-- A programme or meeting can be added up to 30 days back (to record one
-- that already happened, e.g. this morning's meeting), not only in the
-- future. Members are told only when it is still to come.
create or replace function public.mo_plan_programme(p_unit text, p_kind text, p_title text, p_starts_at timestamp with time zone, p_venue text DEFAULT ''::text, p_campaign text DEFAULT ''::text, p_notes text DEFAULT ''::text, p_notify boolean DEFAULT true, p_id uuid DEFAULT NULL::uuid, p_campaign_id uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  u public.mass_org_units;
  old public.mass_org_programmes;
  kname text;
  pid uuid;
  camp public.mass_org_campaigns;
  v_campaign text := btrim(coalesce(p_campaign, ''));
  v_day date := (p_starts_at at time zone 'Asia/Kolkata')::date;
  v_coming boolean := p_starts_at > now();
begin
  select * into u from public.mass_org_units where id = p_unit;
  if u.id is null or not private.mo_can_log(p_unit) then
    raise exception 'Only office-bearers and the reporter can plan programmes.' using errcode = 'P0001';
  end if;
  select k.name into kname from public.mass_org_programme_kinds k where k.org_id = u.org_id and k.key = p_kind;
  if kname is null then raise exception 'Choose the type of programme.' using errcode = 'P0001'; end if;
  if p_starts_at is null then raise exception 'Choose the date and time.' using errcode = 'P0001'; end if;
  if p_starts_at < now() - interval '30 days' then
    raise exception 'Choose a date within the last 30 days or still to come.' using errcode = 'P0001';
  end if;
  if p_starts_at > now() + interval '1 year' then
    raise exception 'Choose a date within the next year.' using errcode = 'P0001';
  end if;
  if p_campaign_id is not null then
    select * into camp from public.mass_org_campaigns where id = p_campaign_id;
    if camp.id is null or camp.org_id <> u.org_id or not (u.ancestors @> array[camp.unit_id]) then
      raise exception 'This campaign is not for your committee.' using errcode = 'P0001';
    end if;
    if v_day < camp.starts_on or v_day > camp.ends_on then
      raise exception 'The programme date is outside the campaign.' using errcode = 'P0001';
    end if;
    v_campaign := camp.title;
  end if;

  if p_id is null then
    insert into public.mass_org_programmes (org_id, unit_id, kind, title, starts_at, venue, campaign, campaign_id, notes, created_by)
    values (u.org_id, p_unit, p_kind, btrim(p_title), p_starts_at, btrim(coalesce(p_venue, '')),
            v_campaign, p_campaign_id, btrim(coalesce(p_notes, '')), private.mo_my_person_id())
    returning id into pid;
    if p_notify and v_coming then
      perform private.mo_push(private.mo_programme_audience(p_unit),
        (select short_name from public.mass_orgs where id = u.org_id) || ' · ' || btrim(p_title),
        private.mo_when(p_starts_at, p_venue) || ' · ' || u.name, pid);
    end if;
    return pid;
  end if;

  select * into old from public.mass_org_programmes where id = p_id;
  if old.id is null or old.unit_id <> p_unit or old.status <> 'planned' then
    raise exception 'This programme can no longer be changed.' using errcode = 'P0001';
  end if;
  update public.mass_org_programmes
     set kind = p_kind, title = btrim(p_title), starts_at = p_starts_at, venue = btrim(coalesce(p_venue, '')),
         campaign = v_campaign, campaign_id = p_campaign_id, notes = btrim(coalesce(p_notes, '')), updated_at = now(),
         reminded_eve_at = case when starts_at <> p_starts_at then null else reminded_eve_at end,
         reminded_day_at = case when starts_at <> p_starts_at then null else reminded_day_at end
   where id = p_id;
  if p_notify and v_coming and (old.starts_at <> p_starts_at or old.venue <> btrim(coalesce(p_venue, ''))) then
    perform private.mo_push(
      array(select x from unnest(private.mo_programme_audience(p_unit)) x
             where not exists (select 1 from public.mass_org_programme_responses r
                                where r.programme_id = p_id and r.person_id = x and r.answer = 'no')),
      'Changed: ' || btrim(p_title), private.mo_when(p_starts_at, p_venue), p_id);
  end if;
  return p_id;
end;
$function$;
