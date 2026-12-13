-- Restricted member details: caste / community, and whether the party gave
-- the member a job (and where). Kept apart from public.members so that the
-- usual member lists never carry them. Recorded only with the member's
-- consent. Readable by the member themself, the secretaries above them in
-- the tree (private.can_manage_member) and the State office. Written only
-- through public.set_member_profile.

create table if not exists public.member_private (
  member_id uuid primary key references public.members (id) on delete cascade,
  caste text not null default '',
  party_job boolean,
  party_job_place text not null default '',
  consent boolean not null default false,
  recorded_by uuid references auth.users (id) on delete set null,
  updated_at timestamptz not null default now()
);

alter table public.member_private enable row level security;

drop policy if exists "Member and secretaries above read restricted details" on public.member_private;
create policy "Member and secretaries above read restricted details" on public.member_private
  for select to authenticated using (
    exists (select 1 from public.members m where m.id = member_id and m.user_id = (select auth.uid()))
    or (select private.can_manage_member(member_id))
    or (select private.is_state_office())
  );

revoke all on public.member_private from anon;
revoke insert, update, delete on public.member_private from authenticated;
grant select on public.member_private to authenticated;

create or replace function public.set_member_profile(
  p_member_id uuid,
  p_birth_date date,
  p_caste text,
  p_party_job boolean,
  p_party_job_place text,
  p_consent boolean
) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not (private.can_manage_member(p_member_id) or private.is_state_office()) then
    raise exception 'You can only change members in your own area.' using errcode = 'P0001';
  end if;
  if p_birth_date is not null and (p_birth_date < date '1900-01-01' or p_birth_date > current_date) then
    raise exception 'Enter a real date of birth.' using errcode = 'P0001';
  end if;
  update public.members set birth_date = p_birth_date, updated_at = now() where id = p_member_id;

  if not coalesce(p_consent, false) then
    delete from public.member_private where member_id = p_member_id;
    return;
  end if;
  insert into public.member_private (member_id, caste, party_job, party_job_place, consent, recorded_by, updated_at)
  values (p_member_id, coalesce(trim(p_caste), ''), p_party_job,
          case when p_party_job then coalesce(trim(p_party_job_place), '') else '' end,
          true, auth.uid(), now())
  on conflict (member_id) do update
    set caste = excluded.caste,
        party_job = excluded.party_job,
        party_job_place = excluded.party_job_place,
        consent = true,
        recorded_by = excluded.recorded_by,
        updated_at = now();
end $$;

revoke all on function public.set_member_profile(uuid, date, text, boolean, text, boolean) from public, anon;
grant execute on function public.set_member_profile(uuid, date, text, boolean, text, boolean) to authenticated;
