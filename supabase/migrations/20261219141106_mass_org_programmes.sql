-- DYFI / SFI step 3: programmes. An office-bearer or the reporter plans a
-- programme; everyone in that committee and below gets a notice and can say
-- "I'll come" or "Can't come"; reminders go the evening before and that
-- morning; afterwards the reporter adds how many came, a count for the type
-- (blood donors…), one line and photos.

-- 1. Programme types (each organisation's State committee can change them) ----
create table public.mass_org_programme_kinds (
  org_id text not null references public.mass_orgs (id) on delete cascade,
  key text not null,
  name text not null,
  name_ml text not null,
  -- An extra number asked for after the programme, if the type has one.
  count_label text,
  count_label_ml text,
  sort smallint not null default 0,
  primary key (org_id, key)
);

insert into public.mass_org_programme_kinds (org_id, key, name, name_ml, count_label, count_label_ml, sort) values
  ('dyfi', 'protest', 'Protest', 'സമരം', null, null, 1),
  ('dyfi', 'public_meeting', 'Public meeting', 'പൊതുയോഗം', null, null, 2),
  ('dyfi', 'blood_donation', 'Blood donation', 'രക്തദാനം', 'Gave blood', 'രക്തം നൽകിയവർ', 3),
  ('dyfi', 'anti_drug', 'Anti-drug campaign', 'ലഹരി വിരുദ്ധം', 'Houses reached', 'സന്ദർശിച്ച വീടുകൾ', 4),
  ('dyfi', 'study_class', 'Study class', 'പഠന ക്ലാസ്', null, null, 5),
  ('dyfi', 'arts_sports', 'Arts and sports', 'കല-കായികം', null, null, 6),
  ('dyfi', 'service', 'Service and relief', 'സേവനം', 'People helped', 'സഹായം ലഭിച്ചവർ', 7),
  ('dyfi', 'cleaning', 'Cleaning drive', 'ശുചീകരണം', null, null, 8),
  ('dyfi', 'career', 'Career guidance', 'തൊഴിൽ മാർഗ്ഗനിർദ്ദേശം', null, null, 9),
  ('dyfi', 'membership', 'Membership drive', 'അംഗത്വ കാമ്പയിൻ', 'New members', 'പുതിയ അംഗങ്ങൾ', 10),
  ('sfi', 'campus_campaign', 'Campus campaign', 'ക്യാമ്പസ് കാമ്പയിൻ', null, null, 1),
  ('sfi', 'protest', 'Protest', 'സമരം', null, null, 2),
  ('sfi', 'study_class', 'Study class', 'പഠന ക്ലാസ്', null, null, 3),
  ('sfi', 'admission_help', 'Admission help desk', 'പ്രവേശന സഹായ കേന്ദ്രം', 'Students helped', 'സഹായം ലഭിച്ച വിദ്യാർത്ഥികൾ', 4),
  ('sfi', 'union_election', 'College union election', 'കോളേജ് യൂണിയൻ തിരഞ്ഞെടുപ്പ്', null, null, 5),
  ('sfi', 'arts_culture', 'Arts and culture', 'കലാ-സാംസ്കാരികം', null, null, 6),
  ('sfi', 'student_issue', 'Student issue', 'വിദ്യാർത്ഥി പ്രശ്നം', null, null, 7),
  ('sfi', 'membership', 'Membership drive', 'അംഗത്വ കാമ്പയിൻ', 'New members', 'പുതിയ അംഗങ്ങൾ', 8);

-- 2. Programmes and answers ---------------------------------------------------
create table public.mass_org_programmes (
  id uuid primary key default gen_random_uuid(),
  org_id text not null references public.mass_orgs (id),
  unit_id text not null references public.mass_org_units (id) on delete cascade,
  kind text not null,
  title text not null check (length(btrim(title)) between 2 and 140),
  starts_at timestamptz not null,
  venue text not null default '' check (length(venue) <= 160),
  campaign text not null default '' check (length(campaign) <= 80),
  notes text not null default '' check (length(notes) <= 600),
  status text not null default 'planned' check (status in ('planned', 'held', 'cancelled')),
  going integer not null default 0,
  not_going integer not null default 0,
  attended integer check (attended between 0 and 100000),
  kind_count integer check (kind_count between 0 and 100000),
  outcome text not null default '' check (length(outcome) <= 300),
  photos text[] not null default '{}' check (cardinality(photos) <= 6),
  logged_at timestamptz,
  logged_by uuid references public.mass_org_people (id) on delete set null,
  cancel_reason text not null default '',
  created_by uuid references public.mass_org_people (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  reminded_eve_at timestamptz,
  reminded_day_at timestamptz,
  is_demo boolean not null default false,
  foreign key (org_id, kind) references public.mass_org_programme_kinds (org_id, key)
);
create index mass_org_programmes_unit_idx on public.mass_org_programmes (unit_id, starts_at);
create index mass_org_programmes_starts_idx on public.mass_org_programmes (starts_at) where status = 'planned';
create index mass_org_programmes_logged_by_idx on public.mass_org_programmes (logged_by);
create index mass_org_programmes_created_by_idx on public.mass_org_programmes (created_by);
create index mass_org_programmes_kind_idx on public.mass_org_programmes (org_id, kind);

create table public.mass_org_programme_responses (
  programme_id uuid not null references public.mass_org_programmes (id) on delete cascade,
  person_id uuid not null references public.mass_org_people (id) on delete cascade,
  answer text not null check (answer in ('yes', 'no')),
  updated_at timestamptz not null default now(),
  primary key (programme_id, person_id)
);
create index mass_org_programme_responses_person_idx on public.mass_org_programme_responses (person_id);

-- 3. Who is invited, who may plan --------------------------------------------
-- Everyone with a current role in the committee and every unit below it.
create function private.mo_programme_audience(p_unit text) returns uuid[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct r.person_id), '{}')
    from public.mass_org_roles r
    join public.mass_org_units u on u.id = r.unit_id
   where r.ended_on is null and u.ancestors @> array[p_unit]
$$;

-- Secretary, president or reporter of this committee or one above it.
create function private.mo_can_log(p_unit text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.mass_org_roles r
      join public.mass_org_units u on u.id = p_unit
     where r.person_id = (select private.mo_my_person_id())
       and r.ended_on is null and r.role <> 'member'
       and r.unit_id = any (u.ancestors))
$$;

-- Programmes I may see: my own committees and those above them (members),
-- everything below a committee where I hold office, and for the party side
-- the committees linked to their area.
create function private.mo_programme_unit_ids() returns text[]
language sql stable security definer set search_path = '' as $$
  select (select private.mo_my_upward_unit_ids())
      || (select private.mo_visible_unit_ids())
      || (select private.mo_party_unit_ids())
$$;

create function private.mo_can_see_programme(p_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.mass_org_programmes p
                  where p.id = p_id and p.unit_id = any (private.mo_programme_unit_ids()))
$$;

-- Push to DYFI / SFI people: by login, as they have no party record.
create function private.mo_push(p_people uuid[], p_title text, p_body text, p_programme uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  ids uuid[];
begin
  select array_agg(distinct p.user_id) into ids
    from public.mass_org_people p
   where p.id = any (p_people) and p.user_id is not null
     and p.id is distinct from private.mo_my_person_id();
  if ids is null then return; end if;
  perform private.notify_push(jsonb_build_object(
    'type', 'direct', 'user_ids', to_jsonb(ids), 'member_ids', '[]'::jsonb,
    'title', p_title, 'body', p_body,
    'data', jsonb_build_object('type', 'mo_programme', 'programme_id', p_programme)));
end;
$$;

create function private.mo_when(p_at timestamptz, p_venue text) returns text
language sql stable set search_path = '' as $$
  select to_char(p_at at time zone 'Asia/Kolkata', 'Dy DD Mon, HH12:MI AM')
         || case when coalesce(p_venue, '') <> '' then ' · ' || p_venue else '' end
$$;

-- 4. Planning, answering, logging, cancelling ---------------------------------
-- Plans a programme, or with p_id changes one still to come.
create function public.mo_plan_programme(
  p_unit text, p_kind text, p_title text, p_starts_at timestamptz,
  p_venue text default '', p_campaign text default '', p_notes text default '',
  p_notify boolean default true, p_id uuid default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  u public.mass_org_units;
  old public.mass_org_programmes;
  kname text;
  pid uuid;
begin
  select * into u from public.mass_org_units where id = p_unit;
  if u.id is null or not private.mo_can_log(p_unit) then
    raise exception 'Only office-bearers and the reporter can plan programmes.' using errcode = 'P0001';
  end if;
  select k.name into kname from public.mass_org_programme_kinds k where k.org_id = u.org_id and k.key = p_kind;
  if kname is null then raise exception 'Choose the type of programme.' using errcode = 'P0001'; end if;
  if p_starts_at is null or p_starts_at < now() - interval '1 hour' then
    raise exception 'Choose a date and time still to come.' using errcode = 'P0001';
  end if;
  if p_starts_at > now() + interval '1 year' then
    raise exception 'Choose a date within the next year.' using errcode = 'P0001';
  end if;

  if p_id is null then
    insert into public.mass_org_programmes (org_id, unit_id, kind, title, starts_at, venue, campaign, notes, created_by)
    values (u.org_id, p_unit, p_kind, btrim(p_title), p_starts_at, btrim(coalesce(p_venue, '')),
            btrim(coalesce(p_campaign, '')), btrim(coalesce(p_notes, '')), private.mo_my_person_id())
    returning id into pid;
    if p_notify then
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
         campaign = btrim(coalesce(p_campaign, '')), notes = btrim(coalesce(p_notes, '')), updated_at = now(),
         reminded_eve_at = case when starts_at <> p_starts_at then null else reminded_eve_at end,
         reminded_day_at = case when starts_at <> p_starts_at then null else reminded_day_at end
   where id = p_id;
  if p_notify and (old.starts_at <> p_starts_at or old.venue <> btrim(coalesce(p_venue, ''))) then
    perform private.mo_push(
      array(select x from unnest(private.mo_programme_audience(p_unit)) x
             where not exists (select 1 from public.mass_org_programme_responses r
                                where r.programme_id = p_id and r.person_id = x and r.answer = 'no')),
      'Changed: ' || btrim(p_title), private.mo_when(p_starts_at, p_venue), p_id);
  end if;
  return p_id;
end;
$$;

create function public.mo_respond(p_programme uuid, p_answer text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  p public.mass_org_programmes;
  me uuid := private.mo_my_person_id();
begin
  select * into p from public.mass_org_programmes where id = p_programme;
  if me is null or p.id is null or not (me = any (private.mo_programme_audience(p.unit_id))) then
    raise exception 'This programme is not for your unit.' using errcode = 'P0001';
  end if;
  if p.status <> 'planned' or p.starts_at < now() - interval '3 hours' then
    raise exception 'This programme is over.' using errcode = 'P0001';
  end if;
  if p_answer is null then
    delete from public.mass_org_programme_responses where programme_id = p_programme and person_id = me;
  elsif p_answer in ('yes', 'no') then
    insert into public.mass_org_programme_responses (programme_id, person_id, answer)
    values (p_programme, me, p_answer)
    on conflict (programme_id, person_id) do update set answer = excluded.answer, updated_at = now();
  else
    raise exception 'Answer yes or no.' using errcode = 'P0001';
  end if;
  update public.mass_org_programmes
     set going = (select count(*) from public.mass_org_programme_responses where programme_id = p_programme and answer = 'yes'),
         not_going = (select count(*) from public.mass_org_programme_responses where programme_id = p_programme and answer = 'no')
   where id = p_programme;
end;
$$;

-- After the programme: how many came, the type's count, one line, photos.
-- Can be corrected for 7 days.
create function public.mo_log_programme(p_id uuid, p_attended integer, p_kind_count integer,
                                        p_outcome text, p_photos text[] default '{}')
returns void language plpgsql security definer set search_path = '' as $$
declare
  p public.mass_org_programmes;
begin
  select * into p from public.mass_org_programmes where id = p_id;
  if p.id is null or not private.mo_can_log(p.unit_id) then
    raise exception 'Only office-bearers and the reporter can add what happened.' using errcode = 'P0001';
  end if;
  if p.status = 'cancelled' then raise exception 'This programme was cancelled.' using errcode = 'P0001'; end if;
  if p.starts_at > now() + interval '2 hours' then
    raise exception 'Add what happened once the programme has started.' using errcode = 'P0001';
  end if;
  if p.logged_at is not null and p.logged_at < now() - interval '7 days' then
    raise exception 'This was added more than 7 days ago and can no longer be changed.' using errcode = 'P0001';
  end if;
  if p_attended is null or p_attended < 0 then
    raise exception 'Enter how many took part.' using errcode = 'P0001';
  end if;
  if exists (select 1 from unnest(coalesce(p_photos, '{}')) x where x not like p_id::text || '/%') then
    raise exception 'Photo not found.' using errcode = 'P0001';
  end if;
  update public.mass_org_programmes
     set status = 'held', attended = p_attended, kind_count = p_kind_count,
         outcome = btrim(coalesce(p_outcome, '')), photos = coalesce(p_photos, '{}'),
         logged_at = coalesce(logged_at, now()), logged_by = coalesce(logged_by, private.mo_my_person_id()),
         updated_at = now()
   where id = p_id;
end;
$$;

create function public.mo_cancel_programme(p_id uuid, p_reason text default '') returns void
language plpgsql security definer set search_path = '' as $$
declare
  p public.mass_org_programmes;
begin
  select * into p from public.mass_org_programmes where id = p_id;
  if p.id is null or not private.mo_can_log(p.unit_id) then
    raise exception 'Only office-bearers and the reporter can cancel a programme.' using errcode = 'P0001';
  end if;
  if p.status <> 'planned' then raise exception 'This programme can no longer be cancelled.' using errcode = 'P0001'; end if;
  update public.mass_org_programmes
     set status = 'cancelled', cancel_reason = left(btrim(coalesce(p_reason, '')), 200), updated_at = now()
   where id = p_id;
  if p.starts_at > now() then
    perform private.mo_push(
      array(select x from unnest(private.mo_programme_audience(p.unit_id)) x
             where not exists (select 1 from public.mass_org_programme_responses r
                                where r.programme_id = p_id and r.person_id = x and r.answer = 'no')),
      'Cancelled: ' || p.title,
      private.mo_when(p.starts_at, p.venue)
        || case when btrim(coalesce(p_reason, '')) <> '' then ' · ' || btrim(p_reason) else '' end, p_id);
  end if;
end;
$$;

-- 5. Reminders: 6 pm the day before and 7 am on the day (IST) ------------------
create function private.mo_programme_reminders(p_which text) returns integer
language plpgsql security definer set search_path = '' as $$
declare
  v_today date := (now() at time zone 'Asia/Kolkata')::date;
  v_day date := case when p_which = 'eve' then v_today + 1 else v_today end;
  r record;
  n integer := 0;
begin
  for r in
    select p.*, o.short_name from public.mass_org_programmes p join public.mass_orgs o on o.id = p.org_id
     where p.status = 'planned' and (p.starts_at at time zone 'Asia/Kolkata')::date = v_day
       and case when p_which = 'eve' then p.reminded_eve_at is null else p.reminded_day_at is null end
  loop
    perform private.mo_push(
      array(select x from unnest(private.mo_programme_audience(r.unit_id)) x
             where not exists (select 1 from public.mass_org_programme_responses a
                                where a.programme_id = r.id and a.person_id = x and a.answer = 'no')),
      case when p_which = 'eve' then 'Tomorrow: ' else 'Today: ' end || r.title,
      r.short_name || ' · ' || private.mo_when(r.starts_at, r.venue), r.id);
    if p_which = 'eve' then
      update public.mass_org_programmes set reminded_eve_at = now() where id = r.id;
    else
      update public.mass_org_programmes set reminded_day_at = now() where id = r.id;
    end if;
    n := n + 1;
  end loop;
  return n;
end;
$$;

select cron.schedule('mo-programme-reminders-eve', '35 12 * * *', $$select private.mo_programme_reminders('eve')$$);
select cron.schedule('mo-programme-reminders-day', '35 1 * * *', $$select private.mo_programme_reminders('day')$$);

-- 6. Reading ----------------------------------------------------------------
alter table public.mass_org_programme_kinds enable row level security;
alter table public.mass_org_programmes enable row level security;
alter table public.mass_org_programme_responses enable row level security;

create policy "Signed-in users see programme types" on public.mass_org_programme_kinds
  for select to authenticated using (true);
create policy "Programmes by tree" on public.mass_org_programmes
  for select to authenticated using (unit_id = any ((select private.mo_programme_unit_ids())::text[]));
-- My own answers, and the answers below a committee where I hold office.
create policy "Answers by tree" on public.mass_org_programme_responses
  for select to authenticated using (
    person_id = (select private.mo_my_person_id())
    or exists (select 1 from public.mass_org_programmes p
                where p.id = programme_id and p.unit_id = any ((select private.mo_visible_unit_ids())::text[])));

revoke all on public.mass_org_programme_kinds, public.mass_org_programmes, public.mass_org_programme_responses
  from anon, authenticated;
grant select on public.mass_org_programme_kinds, public.mass_org_programmes, public.mass_org_programme_responses
  to authenticated;

revoke all on function private.mo_programme_audience(text), private.mo_can_log(text), private.mo_programme_unit_ids(),
  private.mo_can_see_programme(uuid), private.mo_push(uuid[], text, text, uuid), private.mo_programme_reminders(text)
  from public, anon;
grant execute on function private.mo_programme_unit_ids(), private.mo_can_see_programme(uuid), private.mo_can_log(text)
  to authenticated;
revoke all on function public.mo_plan_programme(text, text, text, timestamptz, text, text, text, boolean, uuid),
  public.mo_respond(uuid, text), public.mo_log_programme(uuid, integer, integer, text, text[]),
  public.mo_cancel_programme(uuid, text) from public, anon;
grant execute on function public.mo_plan_programme(text, text, text, timestamptz, text, text, text, boolean, uuid),
  public.mo_respond(uuid, text), public.mo_log_programme(uuid, integer, integer, text, text[]),
  public.mo_cancel_programme(uuid, text) to authenticated;

-- 7. Photos -------------------------------------------------------------------
-- Private bucket; each photo sits under its programme's id.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('mass-org-photos', 'mass-org-photos', false, 5242880,
        array['image/jpeg', 'image/png', 'image/webp', 'image/heic']);

create function private.mo_photo_programme(p_name text) returns uuid
language sql immutable set search_path = '' as $$
  select case when split_part(p_name, '/', 1) ~ '^[0-9a-f-]{36}$' then split_part(p_name, '/', 1)::uuid end
$$;

create function private.mo_can_add_photo(p_name text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.mass_org_programmes p
                  where p.id = private.mo_photo_programme(p_name) and p.status <> 'cancelled'
                    and private.mo_can_log(p.unit_id))
$$;
grant execute on function private.mo_photo_programme(text), private.mo_can_add_photo(text) to authenticated;

create policy "Programme photos: who can see the programme" on storage.objects
  for select to authenticated
  using (bucket_id = 'mass-org-photos' and private.mo_can_see_programme(private.mo_photo_programme(name)));
create policy "Programme photos: office-bearers and reporter add" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'mass-org-photos' and private.mo_can_add_photo(name));
create policy "Programme photos: office-bearers and reporter remove" on storage.objects
  for delete to authenticated
  using (bucket_id = 'mass-org-photos' and private.mo_can_add_photo(name));

-- 8. Sample programmes for the Edappal pilot (is_demo) --------------------------
insert into public.mass_org_programmes (org_id, unit_id, kind, title, starts_at, venue, campaign, status,
                                        attended, kind_count, outcome, logged_at, is_demo, created_by, logged_by)
select v.org, v.unit, v.kind, v.title, (v.d || ' ' || v.t || '+05:30')::timestamptz, v.venue, v.campaign, v.status,
       v.att, v.cnt, v.outcome, case when v.status = 'held' then (v.d || ' 20:00+05:30')::timestamptz end, true,
       (select id from public.mass_org_people where phone = v.by),
       case when v.status = 'held' then (select id from public.mass_org_people where phone = v.by) end
  from (values
    ('dyfi', 'dyfi-mlp-edappal-vattamkulam-vattamkulam', 'cleaning', 'Bus stand cleaning', '2026-12-07', '07:30', 'Vattamkulam bus stand', '', 'held', 52, null, 'With the panchayat health team; 30 sacks cleared.', '919000000116'),
    ('dyfi', 'dyfi-mlp-edappal-vattamkulam-vattamkulam', 'study_class', 'Study class: Constitution and youth', '2026-12-10', '18:00', 'Vattamkulam reading room', '', 'held', 34, null, 'Class by the block president; good questions from new members.', '919000000116'),
    ('dyfi', 'dyfi-mlp-edappal-vattamkulam-vattamkulam', 'anti_drug', 'Anti-drug march', '2026-12-14', '16:00', 'Vattamkulam junction to school', '', 'held', 120, 85, 'March and house visits; parents joined at the school.', '919000000116'),
    ('dyfi', 'dyfi-mlp-edappal-vattamkulam-vattamkulam', 'blood_donation', 'Blood donation camp', '2026-12-21', '09:00', 'Vattamkulam school hall', 'Drop of life', 'planned', null, null, '', '919000000114'),
    ('dyfi', 'dyfi-mlp-edappal-vattamkulam', 'arts_sports', 'New Year evening: arts programme', '2026-12-31', '18:00', 'Vattamkulam community hall', '', 'planned', null, null, '', '919000000112'),
    ('dyfi', 'dyfi-mlp-edappal', 'career', 'Career guidance class', '2027-01-03', '10:00', 'Edappal panchayat hall', '', 'planned', null, null, '', '919000000101'),
    ('dyfi', 'dyfi-mlp-edappal-thavanur-tavanur', 'service', 'Food kits for flood-hit families', '2026-12-12', '10:00', 'Tavanur riverside', '', 'held', 18, 40, 'Kits for 40 families near the river.', '919000000123'),
    ('sfi', 'sfi-mlp-edappal-thavanur-gasc', 'campus_campaign', 'Fee hike: campus campaign', '2026-12-16', '11:00', 'College main gate', '', 'held', 210, null, 'Signature campaign; memorandum to the principal.', '919000000135'),
    ('sfi', 'sfi-mlp-edappal-thavanur-gasc', 'study_class', 'Study class: history of student movements', '2026-12-22', '14:00', 'Seminar hall', '', 'planned', null, null, '', '919000000135')
  ) as v(org, unit, kind, title, d, t, venue, campaign, status, att, cnt, outcome, by);

-- Sample answers for the planned blood donation camp.
insert into public.mass_org_programme_responses (programme_id, person_id, answer)
select p.id, pe.id, case when pe.phone in ('919000000144') then 'no' else 'yes' end
  from public.mass_org_programmes p
  join public.mass_org_people pe on pe.phone in ('919000000139', '919000000140', '919000000141', '919000000142',
                                                 '919000000143', '919000000144', '919000000115')
 where p.title = 'Blood donation camp' and p.is_demo;
update public.mass_org_programmes p
   set going = (select count(*) from public.mass_org_programme_responses r where r.programme_id = p.id and r.answer = 'yes'),
       not_going = (select count(*) from public.mass_org_programme_responses r where r.programme_id = p.id and r.answer = 'no')
 where p.is_demo;
