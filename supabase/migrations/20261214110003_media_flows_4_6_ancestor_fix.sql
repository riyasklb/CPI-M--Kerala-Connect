-- `x = any ((select array))` compared text with text[]; read the ancestors into a variable first.

create or replace function public.remove_media_post(p_id uuid, p_reason text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v public.media_posts;
  v_me uuid := private.my_member_id();
  v_reason text := nullif(trim(coalesce(p_reason, '')), '');
  v_by text;
  v_anc text[];
begin
  select * into v from public.media_posts where id = p_id;
  if v.id is null or not (v.unit_id = any (private.media_manage_unit_ids())) then
    raise exception 'You cannot remove this post.' using errcode = 'P0001';
  end if;
  if v.removed_at is not null then return; end if;
  if v.created_by is distinct from v_me and (v_reason is null or length(v_reason) < 3) then
    raise exception 'Write the reason. The person who posted it will see it.' using errcode = 'P0001';
  end if;
  update public.media_posts
     set removed_at = now(), removed_by = v_me, removed_reason = v_reason
   where id = p_id;
  if v.created_by is not null and v.created_by is distinct from v_me then
    select ancestors into v_anc from public.units where id = v.unit_id;
    select u.name into v_by
    from public.units u
    where u.id = any (private.media_post_unit_ids()) and u.id = any (v_anc)
    order by array_length(u.ancestors, 1) desc limit 1;
    perform private.notify_push(jsonb_build_object(
      'type', 'direct', 'member_ids', jsonb_build_array(v.created_by),
      'title', 'Your post was removed' || coalesce(' by ' || v_by, ''),
      'body', v_reason,
      'data', jsonb_build_object('type', 'media_removed', 'post_id', v.id)));
  end if;
end $$;

create or replace function public.media_reach(p_post uuid, p_unit text default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v public.media_posts;
  v_manage text[] := private.media_manage_unit_ids();
  v_scope text;
  v_scope_row public.units;
  v_post_anc text[];
  v_out jsonb;
  v_names jsonb;
begin
  select * into v from public.media_posts where id = p_post and removed_at is null and cancelled_at is null;
  if v.id is null or cardinality(v_manage) = 0 then
    raise exception 'Reach is for secretaries and media admins.' using errcode = 'P0001';
  end if;
  select ancestors into v_post_anc from public.units where id = v.unit_id;

  if p_unit is not null then
    if not (p_unit = any (v_manage)) then
      raise exception 'You can see reach only for your own units.' using errcode = 'P0001';
    end if;
    v_scope := p_unit;
  elsif v.unit_id = any (v_manage) then
    v_scope := v.unit_id;
  else
    select u.id into v_scope from public.units u
    where u.id = any (private.media_post_unit_ids())
      and (v.all_kerala_at is not null or v.unit_id = any (u.ancestors))
    order by array_length(u.ancestors, 1) limit 1;
  end if;
  if v_scope is null then
    raise exception 'This post did not go to your units.' using errcode = 'P0001';
  end if;

  select * into v_scope_row from public.units where id = v_scope;
  -- A unit above the posting committee only counts the committee's tree.
  if v.all_kerala_at is null and not (v.unit_id = any (v_scope_row.ancestors)) then
    if v_scope = any (v_post_anc) then
      v_scope := v.unit_id;
      select * into v_scope_row from public.units where id = v_scope;
    else
      raise exception 'This post did not go to that unit.' using errcode = 'P0001';
    end if;
  end if;

  with scope_members as (
    select t.member_id from private.unit_tree_member_ids(v_scope) t
  ), ev as (
    select e.member_id, bool_or(e.kind = 'opened') o, bool_or(e.kind = 'shared') s
    from public.media_post_events e where e.post_id = v.id group by e.member_id
  ), kids as (
    select c.id, c.name, c.level::text as level,
           (select count(*) from private.unit_tree_member_ids(c.id)) as members,
           (select count(*) from private.unit_tree_member_ids(c.id) t join ev on ev.member_id = t.member_id where ev.o) as opened,
           (select count(*) from private.unit_tree_member_ids(c.id) t join ev on ev.member_id = t.member_id where ev.s) as shared
    from public.units c where c.parent_id = v_scope
  )
  select jsonb_build_object(
    'unit_id', v_scope, 'unit_name', v_scope_row.name, 'level', v_scope_row.level::text,
    'members', (select count(*) from scope_members),
    'with_app', (select count(*) from scope_members sm join public.members m on m.id = sm.member_id where m.user_id is not null),
    'opened', (select count(*) from scope_members sm join ev on ev.member_id = sm.member_id where ev.o),
    'shared', (select count(*) from scope_members sm join ev on ev.member_id = sm.member_id where ev.s),
    'children', coalesce((select jsonb_agg(jsonb_build_object('unit_id', k.id, 'unit_name', k.name, 'level', k.level,
                                   'members', k.members, 'opened', k.opened, 'shared', k.shared)
                                   order by k.name) from kids k where k.members > 0), '[]'::jsonb))
  into v_out;

  -- Names: only the branch's own secretary, for their own branch.
  if v_scope_row.level = 'branch' and v_scope = any (private.my_secretary_unit_ids()) then
    select jsonb_agg(jsonb_build_object('member_id', m.id, 'name', m.full_name,
             'status', case when ev.s then 'shared' when ev.o then 'opened' else 'none' end,
             'has_app', m.user_id is not null)
           order by case when ev.s then 0 when ev.o then 1 else 2 end, m.full_name)
      into v_names
    from private.unit_tree_member_ids(v_scope) t
    join public.members m on m.id = t.member_id
    left join (select e.member_id, bool_or(e.kind = 'opened') o, bool_or(e.kind = 'shared') s
               from public.media_post_events e where e.post_id = v.id group by e.member_id) ev
      on ev.member_id = m.id;
    v_out := v_out || jsonb_build_object('names', coalesce(v_names, '[]'::jsonb));
  end if;
  return v_out;
end $$;
