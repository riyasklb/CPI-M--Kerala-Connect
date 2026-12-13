-- Only branch-level members send complaints to their district secretary:
-- an active member with a home branch who sits on no committee above
-- branch level. They go to the district of the member's home branch.

create or replace function private.can_send_complaint()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.members m
    join public.units b on b.id = m.home_branch_id
    where m.user_id = (select auth.uid())
      and m.status = 'active'
      and exists (select 1 from public.units d where d.id = any (b.ancestors) and d.level = 'district')
      and not exists (select 1 from public.seats s join public.units u on u.id = s.unit_id
                      where s.member_id = m.id and u.level <> 'branch'))
$$;
revoke all on function private.can_send_complaint() from public, anon;

create or replace function public.can_send_complaint()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$ select private.can_send_complaint() $$;
revoke all on function public.can_send_complaint() from public, anon;
grant execute on function public.can_send_complaint() to authenticated;

create or replace function public.send_complaint(p_subject text, p_body text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := private.my_member_id();
  v_branch text;
  v_district text;
  v_id uuid;
  v_secs uuid[];
begin
  if v_me is null then
    raise exception 'Sign in as a party member to send a complaint.' using errcode = 'P0001';
  end if;
  if not private.can_send_complaint() then
    raise exception 'Complaints to the district secretary are sent by branch members. Raise this in your committee.'
      using errcode = 'P0001';
  end if;
  select m.home_branch_id into v_branch from public.members m where m.id = v_me;
  select d.id into v_district
  from public.units b join public.units d on d.id = any (b.ancestors) and d.level = 'district'
  where b.id = v_branch;
  if coalesce(trim(p_body), '') = '' then
    raise exception 'Write the complaint.' using errcode = 'P0001';
  end if;
  if (select count(*) from public.complaints
      where member_id = v_me and created_at > now() - interval '1 day') >= 5 then
    raise exception 'You have sent 5 complaints today. Please try tomorrow.' using errcode = 'P0001';
  end if;
  insert into public.complaints (member_id, district_id, branch_id, subject, body)
  values (v_me, v_district, v_branch,
          case when p_subject in ('organisation', 'work', 'other') then p_subject else 'other' end,
          left(trim(p_body), 4000))
  returning id into v_id;

  select array_agg(s.member_id) into v_secs
  from public.seats s where s.unit_id = v_district and s.role = 'secretary';
  if v_secs is not null then
    perform private.notify_push(jsonb_build_object(
      'type', 'direct', 'member_ids', to_jsonb(v_secs),
      'title', 'New complaint',
      'body', left(trim(p_body), 140),
      'data', jsonb_build_object('type', 'complaint', 'complaint_id', v_id)));
  end if;
  return v_id;
end $$;
revoke all on function public.send_complaint(text, text) from public, anon;
grant execute on function public.send_complaint(text, text) to authenticated;
