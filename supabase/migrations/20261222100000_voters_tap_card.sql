-- Voters plan, step 2: the tap-only visit card (22 Dec 2026).
-- * Side: ours, can_win, neutral, udf, bjp, other (replaces the leaning
--   choices). The old "leaning" column stays as a total-friendly bucket worked
--   out from the side, so every count that exists keeps working:
--   ours -> supporter, can_win -> leaning_us, neutral -> undecided,
--   other -> leaning_away, udf / bjp -> opposed.
-- * Community: hindu, muslim, christian, other, not_told (optional).
-- * Job: one-tap codes in the existing "employment" column.
-- * "Will vote?" can be noted for anyone living here too, not only for those away.
-- * "Same for family": one call sets side and community for everyone in the house.

alter table public.voter_field_notes add column if not exists side text;
alter table public.voter_field_notes add column if not exists community text;
alter table public.voter_field_notes drop constraint if exists voter_field_notes_side_check;
alter table public.voter_field_notes add constraint voter_field_notes_side_check
  check (side is null or side in ('ours', 'can_win', 'neutral', 'udf', 'bjp', 'other'));
alter table public.voter_field_notes drop constraint if exists voter_field_notes_community_check;
alter table public.voter_field_notes add constraint voter_field_notes_community_check
  check (community is null or community in ('hindu', 'muslim', 'christian', 'other', 'not_told'));
comment on column public.voter_field_notes.side is
  'Which side, as the worker heard or saw: ours (CPI(M) and LDF), can_win, neutral, udf, bjp, other.';
comment on column public.voter_field_notes.community is
  'Optional, as the voter told: hindu, muslim, christian, other, not_told. Never guessed from a name.';

-- Today's notes move across. Leaning away and opposed are asked again.
update public.voter_field_notes set side = case leaning
    when 'supporter' then 'ours' when 'leaning_us' then 'can_win' when 'undecided' then 'neutral' end
  where side is null and leaning in ('supporter', 'leaning_us', 'undecided');

create or replace function private.side_bucket(p_side text)
 returns text language sql immutable set search_path to ''
as $$
  select case p_side
    when 'ours' then 'supporter' when 'can_win' then 'leaning_us' when 'neutral' then 'undecided'
    when 'other' then 'leaning_away' when 'udf' then 'opposed' when 'bjp' then 'opposed' end
$$;

drop function if exists public.voter_set_note(uuid, text, text, text[], text, text, text, jsonb);
create or replace function public.voter_set_note(
  p_voter_id uuid, p_leaning text default null, p_status text default null, p_needs text[] default '{}',
  p_phone text default null, p_employment text default null, p_remark text default null,
  p_life jsonb default null, p_side text default null, p_community text default null)
 returns void language plpgsql security definer set search_path to ''
as $$
declare
  ph text := nullif(regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g'), '');
  sd text := nullif(p_side, '');
  lean text;
  com text := nullif(p_community, '');
  st text := nullif(p_status, '');
  nd text[] := coalesce(array(select distinct x from unnest(coalesce(p_needs, '{}')) x where x <> '' order by 1), '{}');
  job text := nullif(trim(coalesce(p_employment, '')), '');
  rem text := trim(coalesce(p_remark, ''));
  v_today date := (now() at time zone 'Asia/Kolkata')::date;
  o public.voter_field_notes;
  l jsonb;
  s_on date; s_place text; plan text; born date; wed date;
begin
  if not private.voter_visible(p_voter_id) then
    raise exception 'You can only change records in your own area.' using errcode = '42501';
  end if;
  perform private.require_visit_change(array[p_voter_id]);
  -- An older app sends the leaning only.
  if sd is null and nullif(p_leaning, '') is not null then
    sd := case p_leaning when 'supporter' then 'ours' when 'leaning_us' then 'can_win' when 'undecided' then 'neutral' end;
    lean := p_leaning;
  else
    lean := private.side_bucket(sd);
  end if;
  if ph is not null and length(ph) = 12 and left(ph, 2) = '91' then ph := substr(ph, 3); end if;
  if ph is not null and ph !~ '^[6-9][0-9]{9}$' then
    raise exception 'Enter a 10-digit mobile number.' using errcode = '22023';
  end if;
  select * into o from public.voter_field_notes where voter_id = p_voter_id;
  l := coalesce(p_life, jsonb_build_object('born_on', o.born_on, 'wedding_on', o.wedding_on)
         || case when o.status is not distinct from st then jsonb_build_object('status_on', o.status_on, 'status_place', o.status_place,
                                                            'vote_plan', o.vote_plan) else '{}'::jsonb end);
  born := nullif(l ->> 'born_on', '')::date;
  wed := nullif(l ->> 'wedding_on', '')::date;
  if st is not null and st <> 'duplicate' then s_on := nullif(l ->> 'status_on', '')::date; end if;
  if st in ('abroad', 'away', 'shifted', 'married') then
    s_place := left(nullif(trim(coalesce(l ->> 'status_place', '')), ''), 120);
  end if;
  -- Will they vote: for those living here, and for those away.
  if st is null or st in ('abroad', 'away') then plan := nullif(l ->> 'vote_plan', ''); end if;
  if s_on > v_today or born > v_today then
    raise exception 'That date is in the future.' using errcode = '22023';
  end if;
  if sd is null and lean is null and com is null and st is null and cardinality(nd) = 0 and ph is null
     and job is null and rem = '' and born is null and wed is null and plan is null then
    delete from public.voter_field_notes where voter_id = p_voter_id;
    return;
  end if;
  insert into public.voter_field_notes (voter_id, side, leaning, community, status, needs, phone, employment, remark,
    status_on, status_place, vote_plan, born_on, wedding_on, updated_by, updated_at)
  values (p_voter_id, sd, lean, com, st, nd, ph, job, rem, s_on, s_place, plan, born, wed, auth.uid(), now())
  on conflict (voter_id) do update set
    side = excluded.side, leaning = excluded.leaning, community = excluded.community,
    status = excluded.status, needs = excluded.needs, phone = excluded.phone,
    employment = excluded.employment, remark = excluded.remark, status_on = excluded.status_on,
    status_place = excluded.status_place, vote_plan = excluded.vote_plan, born_on = excluded.born_on,
    wedding_on = excluded.wedding_on, updated_by = excluded.updated_by, updated_at = excluded.updated_at;
end $$;
revoke execute on function public.voter_set_note(uuid, text, text, text[], text, text, text, jsonb, text, text) from public, anon;
grant execute on function public.voter_set_note(uuid, text, text, text[], text, text, text, jsonb, text, text) to authenticated;

-- "Same for family": side and community for everyone on the roll in the house.
create or replace function public.voter_family_apply(p_voter_id uuid, p_side text default null, p_community text default null)
 returns integer language plpgsql security definer set search_path to ''
as $$
declare
  fam uuid;
  ids uuid[];
  sd text := nullif(p_side, '');
  com text := nullif(p_community, '');
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  if sd is not null and sd not in ('ours', 'can_win', 'neutral', 'udf', 'bjp', 'other') then
    raise exception 'Choose a side.' using errcode = '22023';
  end if;
  if com is not null and com not in ('hindu', 'muslim', 'christian', 'other', 'not_told') then
    raise exception 'Choose a community.' using errcode = '22023';
  end if;
  select household_id into fam from public.voters where id = p_voter_id;
  if fam is null or not private.voter_visible(p_voter_id) then
    raise exception 'This voter has no family on the list.' using errcode = 'P0001';
  end if;
  select array_agg(v.id) into ids from public.voters v where v.household_id = fam;
  perform private.require_visit_change(ids);
  insert into public.voter_field_notes (voter_id, side, leaning, community, updated_by, updated_at)
  select x, sd, private.side_bucket(sd), com, auth.uid(), now() from unnest(ids) x
  on conflict (voter_id) do update set
    side = coalesce(excluded.side, public.voter_field_notes.side),
    leaning = coalesce(excluded.leaning, public.voter_field_notes.leaning),
    community = coalesce(excluded.community, public.voter_field_notes.community),
    updated_by = excluded.updated_by, updated_at = excluded.updated_at;
  return cardinality(ids);
end $$;
revoke execute on function public.voter_family_apply(uuid, text, text) from public, anon;
grant execute on function public.voter_family_apply(uuid, text, text) to authenticated;

-- The voter list also returns side and community.
do $do$
declare d text;
begin
  d := pg_get_functiondef('public.voter_list'::regproc);
  if position('community text)' in d) > 0 then return; end if;
  d := replace(d, 'born_on date, wedding_on date)', 'born_on date, wedding_on date, side text, community text)');
  d := replace(d, 'f.born_on, f.wedding_on' || chr(10) || '  from public.voters v',
                  'f.born_on, f.wedding_on, f.side, f.community' || chr(10) || '  from public.voters v');
  if position('f.side, f.community' in d) = 0 or position('community text)' in d) = 0 then
    raise exception 'voter_list did not look as expected';
  end if;
  drop function public.voter_list(uuid, uuid, uuid, text, text, integer, integer, integer, uuid, text, text, text, boolean, boolean, integer, integer, text);
  execute d;
end $do$;
revoke execute on function public.voter_list(uuid, uuid, uuid, text, text, integer, integer, integer, uuid, text, text, text, boolean, boolean, integer, integer, text) from public, anon;
grant execute on function public.voter_list(uuid, uuid, uuid, text, text, integer, integer, integer, uuid, text, text, text, boolean, boolean, integer, integer, text) to authenticated;
