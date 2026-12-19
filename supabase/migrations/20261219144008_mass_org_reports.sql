-- Step 5: the monthly report.
--
-- The DYFI block and the SFI area (the committees that report to a party
-- Area Committee) send one report a month, due by the 5th. The figures fill
-- themselves from the programmes logged in that month; the office-bearers
-- add how things are going, membership, highlights, issues and help needed.
-- A sent report can be corrected for 7 days. The party area secretary (or
-- the in-charge) marks it as seen and can add a note the sender sees.
--
-- Reading goes only through mo_reports(), which hides the text from
-- people who see the summary.

create table public.mass_org_reports (
  id            uuid primary key default gen_random_uuid(),
  org_id        text not null references public.mass_orgs (id),
  unit_id       text not null references public.mass_org_units (id) on delete cascade,
  area_id       text references public.units (id),
  month         date not null check (extract(day from month) = 1),
  status        text not null default 'draft' check (status in ('draft', 'sent')),
  mood          text check (mood in ('good', 'attention', 'serious')),
  members_total integer check (members_total between 0 and 1000000),
  members_new   integer check (members_new between 0 and 100000),
  highlights    text not null default '' check (length(highlights) <= 1500),
  issues        text not null default '' check (length(issues) <= 1500),
  help_needed   text not null default '' check (length(help_needed) <= 1000),
  figures       jsonb not null default '{}'::jsonb,
  created_by    uuid references public.mass_org_people (id),
  updated_by    uuid references public.mass_org_people (id),
  sent_at       timestamptz,
  sent_by       uuid references public.mass_org_people (id),
  corrected_at  timestamptz,
  party_seen_at timestamptz,
  party_seen_by uuid references public.members (id),
  party_note    text check (length(party_note) <= 500),
  is_demo       boolean not null default false,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (unit_id, month)
);

create index mass_org_reports_area_idx on public.mass_org_reports (area_id, month);
create index mass_org_reports_sent_by_idx on public.mass_org_reports (sent_by);
create index mass_org_reports_party_seen_by_idx on public.mass_org_reports (party_seen_by);
create index mass_org_reports_org_idx on public.mass_org_reports (org_id);
create index mass_org_reports_created_by_idx on public.mass_org_reports (created_by);
create index mass_org_reports_updated_by_idx on public.mass_org_reports (updated_by);

alter table public.mass_org_reports enable row level security;
revoke all on public.mass_org_reports from anon, authenticated;
-- No policies: read with mo_reports(), write with the functions below.

-- ------------------------------------------------------------- helpers

create function private.mo_month_name(p_month date)
returns text language sql immutable set search_path = ''
as $$ select trim(to_char(p_month, 'FMMonth')) $$;

create function private.mo_is_reporting_unit(p_unit text)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.mass_org_units u
                   join public.mass_org_levels l on l.org_id = u.org_id and l.key = u.level_key
                  where u.id = p_unit and l.reports_to_party)
$$;

-- Secretary, president or reporter of this committee.
create function private.mo_can_report(p_unit text)
returns boolean language sql stable security definer set search_path = ''
as $$
  select private.mo_is_reporting_unit(p_unit)
     and p_unit = any (private.mo_my_office_unit_ids())
$$;

-- Figures for a committee and everything below it, for one month.
create function private.mo_report_figures(p_unit text, p_month date)
returns jsonb language sql stable security definer set search_path = ''
as $$
  with progs as (
    select p.*
      from public.mass_org_programmes p
      join public.mass_org_units pu on pu.id = p.unit_id
     where pu.ancestors @> array[p_unit]
       and p.status <> 'cancelled'
       and (p.starts_at at time zone 'Asia/Kolkata')::date >= p_month
       and (p.starts_at at time zone 'Asia/Kolkata')::date < (p_month + interval '1 month')::date
  ),
  units as (
    select id from public.mass_org_units where ancestors @> array[p_unit] and level_key = 'unit'
  ),
  members as (
    select r.started_on
      from public.mass_org_roles r
      join public.mass_org_units ru on ru.id = r.unit_id
     where r.role = 'member' and r.ended_on is null and ru.ancestors @> array[p_unit]
  )
  select jsonb_build_object(
    'held',        (select count(*) from progs where status = 'held'),
    'not_logged',  (select count(*) from progs where status = 'planned' and starts_at < now()),
    'took_part',   (select coalesce(sum(attended), 0) from progs where status = 'held'),
    'units_total', (select count(*) from units),
    'units_active',(select count(distinct unit_id) from progs where status = 'held' and unit_id in (select id from units)),
    'by_kind',     (select coalesce(jsonb_agg(jsonb_build_object('kind', kind, 'count', c, 'took_part', t, 'kind_count', kc)
                                              order by c desc, kind), '[]'::jsonb)
                      from (select kind, count(*) c, coalesce(sum(attended), 0) t, sum(kind_count) kc
                              from progs where status = 'held' group by kind) k),
    'campaigns',   (select coalesce(jsonb_agg(jsonb_build_object('campaign', campaign, 'count', c) order by c desc), '[]'::jsonb)
                      from (select campaign, count(*) c from progs
                             where status = 'held' and coalesce(campaign, '') <> '' group by campaign) cc),
    'members_in_app', (select count(*) from members),
    'members_new_in_app', (select count(*) from members
                            where started_on >= p_month and started_on < (p_month + interval '1 month')::date)
  )
$$;

-- Party members who read this organisation's report for the area in full:
-- the area secretary and the in-charge.
create function private.mo_area_readers(p_area text, p_org text)
returns uuid[] language sql stable security definer set search_path = ''
as $$
  select coalesce(array_agg(distinct x), '{}') from (
    select s.member_id x from public.seats s where s.unit_id = p_area and s.role = 'secretary'
    union
    select i.member_id from public.mass_org_incharges i
     where i.unit_id = p_area and i.org_id = p_org and i.revoked_at is null
       and (i.ends_at is null or i.ends_at > now())
  ) t
$$;

create function private.mo_push_people(p_people uuid[], p_title text, p_body text, p_data jsonb)
returns void language plpgsql security definer set search_path = ''
as $$
declare ids uuid[];
begin
  select array_agg(distinct p.user_id) into ids
    from public.mass_org_people p
   where p.id = any (p_people) and p.user_id is not null
     and p.id is distinct from private.mo_my_person_id();
  if ids is null then return; end if;
  perform private.notify_push(jsonb_build_object(
    'type', 'direct', 'user_ids', to_jsonb(ids), 'member_ids', '[]'::jsonb,
    'title', p_title, 'body', p_body, 'data', p_data));
end $$;

create function private.mo_push_members(p_members uuid[], p_title text, p_body text, p_data jsonb)
returns void language plpgsql security definer set search_path = ''
as $$
declare ids uuid[];
begin
  select array_agg(distinct m) into ids from unnest(p_members) m
   where m is distinct from private.my_member_id();
  if ids is null then return; end if;
  perform private.notify_push(jsonb_build_object(
    'type', 'direct', 'member_ids', to_jsonb(ids),
    'title', p_title, 'body', p_body, 'data', p_data));
end $$;

create function private.mo_mood_text(p_mood text)
returns text language sql immutable set search_path = ''
as $$ select case p_mood when 'good' then 'Going well' when 'attention' then 'Needs attention'
                         when 'serious' then 'Serious' else '' end $$;

-- ------------------------------------------------------------ for the app

create function public.mo_report_figures(p_unit text, p_month date)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  if not private.mo_can_report(p_unit) then
    raise exception 'Only the office-bearers and the reporter of this committee can write its report.';
  end if;
  return private.mo_report_figures(p_unit, date_trunc('month', p_month)::date);
end $$;

create function public.mo_save_report(
  p_unit text, p_month date, p_mood text, p_members_total integer, p_members_new integer,
  p_highlights text, p_issues text, p_help text, p_send boolean default false
)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_month date := date_trunc('month', p_month)::date;
  v_this  date := date_trunc('month', (now() at time zone 'Asia/Kolkata'))::date;
  v_me    uuid := private.mo_my_person_id();
  v_unit  public.mass_org_units;
  v_old   public.mass_org_reports;
  v_id    uuid;
  v_fig   jsonb;
  v_org   text;
begin
  if not private.mo_can_report(p_unit) then
    raise exception 'Only the office-bearers and the reporter of this committee can write its report.';
  end if;
  if v_month > v_this or v_month < (v_this - interval '2 months')::date then
    raise exception 'Choose this month or one of the last two.';
  end if;
  if p_mood is not null and p_mood not in ('good', 'attention', 'serious') then
    raise exception 'Choose how things are going.';
  end if;
  if p_send and p_mood is null then
    raise exception 'Choose how things are going.';
  end if;

  select * into v_unit from public.mass_org_units where id = p_unit;
  select * into v_old from public.mass_org_reports where unit_id = p_unit and month = v_month for update;
  if v_old.id is not null and v_old.status = 'sent' and v_old.sent_at < now() - interval '7 days' then
    raise exception 'This report was sent more than 7 days ago and can no longer be changed.';
  end if;

  v_fig := private.mo_report_figures(p_unit, v_month);

  insert into public.mass_org_reports as r
    (org_id, unit_id, area_id, month, status, mood, members_total, members_new,
     highlights, issues, help_needed, figures, created_by, updated_by,
     sent_at, sent_by)
  values
    (v_unit.org_id, p_unit, v_unit.party_unit_id, v_month,
     case when p_send then 'sent' else 'draft' end, p_mood, p_members_total, p_members_new,
     btrim(coalesce(p_highlights, '')), btrim(coalesce(p_issues, '')), btrim(coalesce(p_help, '')), v_fig,
     v_me, v_me,
     case when p_send then now() end, case when p_send then v_me end)
  on conflict (unit_id, month) do update set
     mood = excluded.mood,
     members_total = excluded.members_total,
     members_new = excluded.members_new,
     highlights = excluded.highlights,
     issues = excluded.issues,
     help_needed = excluded.help_needed,
     figures = excluded.figures,
     area_id = excluded.area_id,
     updated_by = v_me,
     updated_at = now(),
     -- A sent report stays sent; a correction is marked.
     status = case when r.status = 'sent' or p_send then 'sent' else 'draft' end,
     sent_at = case when r.status = 'sent' then r.sent_at when p_send then now() end,
     sent_by = case when r.status = 'sent' then r.sent_by when p_send then v_me end,
     corrected_at = case when r.status = 'sent' then now() else r.corrected_at end
  returning id into v_id;

  -- Newly sent: tell the area secretary and the in-charge.
  if p_send and (v_old.id is null or v_old.status = 'draft') and v_unit.party_unit_id is not null then
    select short_name into v_org from public.mass_orgs where id = v_unit.org_id;
    perform private.mo_push_members(
      private.mo_area_readers(v_unit.party_unit_id, v_unit.org_id),
      case when p_mood = 'serious' then 'Serious: ' else '' end
        || v_org || ' ' || v_unit.name || ': ' || private.mo_month_name(v_month) || ' report',
      private.mo_mood_text(p_mood) || ' · ' || (v_fig->>'held') || ' programmes · '
        || (v_fig->>'took_part') || ' took part',
      jsonb_build_object('type', 'mo_report', 'report_id', v_id));
  end if;
  return v_id;
end $$;

-- The party side marks a report as seen, with an optional note.
create function public.mo_report_seen(p_report uuid, p_note text default null)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  r public.mass_org_reports;
  v_org text;
begin
  select * into r from public.mass_org_reports where id = p_report;
  if r.id is null or r.status <> 'sent' or not exists (
       select 1 from private.mo_party_area_access() a
        where a.area_id = r.area_id and a.org_id = r.org_id and a.full_access) then
    raise exception 'Only the area secretary and the in-charge can mark this report as seen.';
  end if;
  if length(coalesce(p_note, '')) > 500 then
    raise exception 'Keep the note under 500 letters.';
  end if;
  update public.mass_org_reports
     set party_seen_at = now(), party_seen_by = private.my_member_id(),
         party_note = nullif(btrim(coalesce(p_note, '')), '')
   where id = p_report;
  select short_name into v_org from public.mass_orgs where id = r.org_id;
  perform private.mo_push_people(
    array(select person_id from public.mass_org_roles
           where unit_id = r.unit_id and ended_on is null and role in ('secretary', 'reporter'))
      || array[r.sent_by],
    'Area Committee has seen your ' || private.mo_month_name(r.month) || ' report',
    coalesce(nullif(btrim(coalesce(p_note, '')), ''), v_org || ' · seen by the party'),
    jsonb_build_object('type', 'mo_report', 'report_id', r.id));
end $$;

-- Every report this person may read, with the text only where they read
-- in full. Office-bearers of the committee or above (in the organisation)
-- see drafts too; the party side sees sent reports.
create function public.mo_reports(p_months integer default 13)
returns table (
  id uuid, org_id text, unit_id text, area_id text, month date, status text, mood text,
  members_total integer, members_new integer, highlights text, issues text, help_needed text,
  figures jsonb, sent_at timestamptz, sent_by_name text, updated_at timestamptz,
  corrected_at timestamptz, party_seen_at timestamptz, party_seen_by_name text, party_note text,
  full_access boolean, can_edit boolean
)
language sql stable security definer set search_path = ''
as $$
  with mine as (select private.mo_my_office_unit_ids() as offices),
  access as (select * from private.mo_party_area_access()),
  rows as (
    select r.*, mine.offices,
           (u.ancestors && mine.offices) as org_side,
           coalesce((select bool_or(a.full_access) from access a
                      where a.area_id = r.area_id and a.org_id = r.org_id), false) as party_full,
           exists (select 1 from access a where a.area_id = r.area_id and a.org_id = r.org_id) as party_any
      from public.mass_org_reports r
      join public.mass_org_units u on u.id = r.unit_id
     cross join mine
     where r.month >= (date_trunc('month', now()) - make_interval(months => greatest(p_months, 1)))::date
  )
  select r.id, r.org_id, r.unit_id, r.area_id, r.month, r.status, r.mood,
         case when f then r.members_total end,
         case when f then r.members_new end,
         case when f then r.highlights end,
         case when f then r.issues end,
         case when f then r.help_needed end,
         r.figures, r.sent_at,
         case when f then (select full_name from public.mass_org_people where id = r.sent_by) end,
         r.updated_at, r.corrected_at, r.party_seen_at,
         (select full_name from public.members where id = r.party_seen_by),
         case when f then r.party_note end,
         f,
         r.unit_id = any (r.offices)
           and private.mo_is_reporting_unit(r.unit_id)
           and (r.status = 'draft' or r.sent_at > now() - interval '7 days')
    from (select rows.*, (org_side or party_full) as f from rows) r
   where r.org_side or (r.party_any and r.status = 'sent')
   order by r.month desc, r.unit_id
$$;

-- ------------------------------------------------------------ reminders

-- 'first' (1st of the month) and 'last' (5th): office-bearers of committees
-- with no sent report for last month. 'late' (6th): the area secretary and
-- in-charge hear which committees have not sent it.
create function private.mo_report_reminders(p_which text)
returns integer language plpgsql security definer set search_path = ''
as $$
declare
  v_month date := (date_trunc('month', (now() at time zone 'Asia/Kolkata')) - interval '1 month')::date;
  r record;
  n integer := 0;
begin
  for r in
    select u.id, u.name, u.org_id, u.party_unit_id, o.short_name
      from public.mass_org_units u
      join public.mass_org_levels l on l.org_id = u.org_id and l.key = u.level_key and l.reports_to_party
      join public.mass_orgs o on o.id = u.org_id
     where not exists (select 1 from public.mass_org_reports x
                        where x.unit_id = u.id and x.month = v_month and x.status = 'sent')
       and exists (select 1 from public.mass_org_roles ro where ro.unit_id = u.id and ro.ended_on is null)
  loop
    if p_which in ('first', 'last') then
      perform private.mo_push_people(
        array(select person_id from public.mass_org_roles
               where unit_id = r.id and ended_on is null and role in ('secretary', 'president', 'reporter')),
        case when p_which = 'first'
             then private.mo_month_name(v_month) || ' report: due by the 5th'
             else 'Last day for the ' || private.mo_month_name(v_month) || ' report' end,
        r.short_name || ' ' || r.name || ' · the figures are filled in from your programmes',
        jsonb_build_object('type', 'mo_report', 'unit_id', r.id, 'month', v_month));
    elsif p_which = 'late' and r.party_unit_id is not null then
      perform private.mo_push_members(
        private.mo_area_readers(r.party_unit_id, r.org_id),
        r.short_name || ' ' || r.name || ': no ' || private.mo_month_name(v_month) || ' report',
        'It was due on the 5th.',
        jsonb_build_object('type', 'mo_report', 'unit_id', r.id, 'month', v_month));
    end if;
    n := n + 1;
  end loop;
  return n;
end $$;

select cron.schedule('mo-report-reminder-first', '35 3 1 * *', $$select private.mo_report_reminders('first')$$);
select cron.schedule('mo-report-reminder-last',  '35 3 5 * *', $$select private.mo_report_reminders('last')$$);
select cron.schedule('mo-report-reminder-late',  '40 3 6 * *', $$select private.mo_report_reminders('late')$$);

revoke all on function private.mo_month_name(date) from public, anon;
revoke all on function private.mo_is_reporting_unit(text) from public, anon;
revoke all on function private.mo_can_report(text) from public, anon;
revoke all on function private.mo_report_figures(text, date) from public, anon;
revoke all on function private.mo_area_readers(text, text) from public, anon;
revoke all on function private.mo_push_people(uuid[], text, text, jsonb) from public, anon;
revoke all on function private.mo_push_members(uuid[], text, text, jsonb) from public, anon;
revoke all on function private.mo_mood_text(text) from public, anon;
revoke all on function private.mo_report_reminders(text) from public, anon;
revoke all on function public.mo_report_figures(text, date) from public, anon;
revoke all on function public.mo_save_report(text, date, text, integer, integer, text, text, text, boolean) from public, anon;
revoke all on function public.mo_report_seen(uuid, text) from public, anon;
revoke all on function public.mo_reports(integer) from public, anon;
grant execute on function public.mo_report_figures(text, date) to authenticated;
grant execute on function public.mo_save_report(text, date, text, integer, integer, text, text, text, boolean) to authenticated;
grant execute on function public.mo_report_seen(uuid, text) to authenticated;
grant execute on function public.mo_reports(integer) to authenticated;

-- ------------------------------------------------------------ sample data
-- November programmes for the Edappal block and area, so the sample
-- November reports have figures behind them.

insert into public.mass_org_programmes
  (org_id, unit_id, kind, title, starts_at, venue, status, going, attended, kind_count, outcome, logged_at, is_demo)
values
  ('dyfi', 'dyfi-mlp-edappal-vattamkulam-vattamkulam', 'membership', 'Membership drive',
   '2026-11-08 09:30+05:30', 'Vattamkulam junction', 'held', 14, 22, null, '31 new members joined.', '2026-11-08 18:00+05:30', true),
  ('dyfi', 'dyfi-mlp-edappal-vattamkulam-mudur', 'cleaning', 'Pond cleaning',
   '2026-11-15 07:00+05:30', 'Mudur temple pond', 'held', 9, 18, null, 'Pond cleared before the festival.', '2026-11-15 13:00+05:30', true),
  ('dyfi', 'dyfi-mlp-edappal-thavanur-tavanur', 'protest', 'March against fuel price hike',
   '2026-11-20 17:00+05:30', 'Tavanur bus stand', 'held', 30, 75, null, 'March and street meeting.', '2026-11-20 20:00+05:30', true),
  ('dyfi', 'dyfi-mlp-edappal', 'arts_sports', 'Block youth football league final',
   '2026-11-29 16:00+05:30', 'Edappal panchayat ground', 'held', 60, 240, null, 'Eight teams; Vattamkulam won.', '2026-11-29 21:00+05:30', true),
  ('sfi', 'sfi-mlp-edappal-thavanur-kcaet', 'student_issue', 'Hostel water problem: memorandum',
   '2026-11-12 11:00+05:30', 'KCAET Tavanur', 'held', 25, 40, null, 'Memorandum given to the Dean.', '2026-11-12 15:00+05:30', true),
  ('sfi', 'sfi-mlp-edappal-thavanur-gasc', 'membership', 'Campus membership week',
   '2026-11-18 10:00+05:30', 'GASC Tavanur', 'held', 20, 35, null, '58 new members.', '2026-11-25 15:00+05:30', true);

insert into public.mass_org_reports
  (org_id, unit_id, area_id, month, status, mood, members_total, members_new,
   highlights, issues, help_needed, figures, created_by, updated_by, sent_at, sent_by,
   party_seen_at, party_seen_by, party_note, is_demo)
select 'dyfi', 'dyfi-mlp-edappal', 'd-malappuram-malappuram', date '2026-11-01', 'sent', 'good', 2140, 85,
       'Youth football league final drew 240 people. Membership drive in Vattamkulam added 31 members.',
       'Two units in Thuyyam mekhala have not met for two months.',
       'A party speaker for the career guidance programme on 3 January.',
       private.mo_report_figures('dyfi-mlp-edappal', date '2026-11-01'),
       p.id, p.id, timestamptz '2026-12-03 19:10+05:30', p.id,
       timestamptz '2026-12-04 09:00+05:30', (select id from public.members where phone = '915000000513'),
       'Good work. We will send a speaker for 3 January.', true
  from public.mass_org_people p where p.phone = '919000000101';

insert into public.mass_org_reports
  (org_id, unit_id, area_id, month, status, mood, members_total, members_new,
   highlights, issues, help_needed, figures, created_by, updated_by, sent_at, sent_by, is_demo)
select 'sfi', 'sfi-mlp-edappal', 'd-malappuram-malappuram', date '2026-11-01', 'sent', 'attention', 1320, 58,
       'Membership week at GASC Tavanur. Memorandum on the KCAET hostel water problem.',
       'The KCAET hostel water problem is still not solved; students are angry.',
       'Party help to raise the hostel water issue with the panchayat.',
       private.mo_report_figures('sfi-mlp-edappal', date '2026-11-01'),
       p.id, p.id, timestamptz '2026-12-05 20:30+05:30', p.id, true
  from public.mass_org_people p where p.phone = '919000000127';
