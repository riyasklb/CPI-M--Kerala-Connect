-- Community make-up and "job through the party" for a committee's tree,
-- as totals only. No names. Groups smaller than 5 are combined, and counts
-- under 5 are not shown, so no single member can be picked out.
create or replace function public.org_community_totals(p_unit text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_min constant int := 5;
  v_total int;
  v_recorded int;
  v_jobs int;
  v_groups jsonb;
  v_small int;
begin
  if not (p_unit = any (private.managed_unit_ids()) or private.is_state_office()) then
    raise exception 'Only the secretaries of this committee and those above see these totals.' using errcode = 'P0001';
  end if;

  with mem as (
    select m.id
    from public.members m join public.units b on b.id = m.home_branch_id
    where m.status = 'active' and p_unit = any (b.ancestors)
  ), priv as (
    select mp.* from public.member_private mp join mem on mem.id = mp.member_id where mp.consent
  )
  select (select count(*) from mem),
         (select count(*) from priv where coalesce(trim(caste), '') <> ''),
         (select count(*) from priv where party_job)
    into v_total, v_recorded, v_jobs;

  with mem as (
    select m.id
    from public.members m join public.units b on b.id = m.home_branch_id
    where m.status = 'active' and p_unit = any (b.ancestors)
  ), g as (
    select initcap(lower(trim(mp.caste))) name, count(*)::int n
    from public.member_private mp join mem on mem.id = mp.member_id
    where mp.consent and coalesce(trim(mp.caste), '') <> ''
    group by 1
  )
  select coalesce(jsonb_agg(jsonb_build_object('name', name, 'count', n) order by n desc, name)
                  filter (where n >= v_min), '[]'::jsonb),
         coalesce(sum(n) filter (where n < v_min), 0)::int
    into v_groups, v_small
  from g;

  if v_recorded < v_min then
    v_groups := '[]'::jsonb;
    v_small := 0;
  end if;

  return jsonb_build_object(
    'members', v_total,
    'recorded', v_recorded,
    'not_recorded', v_total - v_recorded,
    'groups', v_groups,
    'small_groups', v_small,
    'party_jobs', case when v_jobs >= v_min then v_jobs else null end,
    'party_jobs_few', v_jobs > 0 and v_jobs < v_min,
    'min_group', v_min,
    'too_few', v_recorded < v_min
  );
end $$;

revoke all on function public.org_community_totals(text) from public, anon;
grant execute on function public.org_community_totals(text) to authenticated;
