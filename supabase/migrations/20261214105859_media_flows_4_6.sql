-- Media Centre, Phase 1 flows 4-6 (concept note, December 2026).
--
-- Flow 4: safety without approval. Secretaries and media admins see every
--         post in their tree and can remove one with a reason (the poster is
--         told). The State team can share any lower post to all of Kerala.
-- Flow 5: Reach. Opened and shared, as totals at every level with
--         drill-down; member names only for a branch secretary's own branch.
-- Flow 6: Archive (posts older than 30 days, Malayalam/Manglish search) and
--         the party's official accounts (links only, added by the State and
--         district media teams).

alter table public.media_posts
  add column all_kerala_notified_at timestamptz,
  add column search_text text generated always as (private.ml_norm(caption)) stored,
  add column search_key text generated always as (private.study_key(private.ml_norm(caption))) stored;

-- ------------------------------------------------------------------ feed

drop function public.media_feed(int);

-- One post as the feed shows it, for the signed-in member.
create or replace function public.media_feed(p_days int default 30)
returns table (
  id uuid, unit_id text, unit_name text, unit_level text, kind text, caption text,
  image_bucket text, image_path text, video_path text, video_url text,
  author_name text, created_at timestamptz, publish_at timestamptz,
  is_pending boolean, is_mine boolean, all_kerala boolean,
  opened boolean, shared boolean, can_manage boolean)
language sql stable security definer set search_path = '' as $$
  with me as (
    select private.my_member_id() as mid, private.my_upward_unit_ids() as up,
           private.media_manage_unit_ids() as manage
  )
  select p.id, p.unit_id, u.name, u.level::text, p.kind, p.caption,
         p.image_bucket, p.image_path, p.video_path, p.video_url,
         a.full_name, p.created_at, p.publish_at,
         p.publish_at > now(), p.created_by = me.mid, p.all_kerala_at is not null,
         exists (select 1 from public.media_post_events e where e.post_id = p.id and e.member_id = me.mid and e.kind = 'opened'),
         exists (select 1 from public.media_post_events e where e.post_id = p.id and e.member_id = me.mid and e.kind = 'shared'),
         p.unit_id = any (me.manage)
  from public.media_posts p
  cross join me
  join public.units u on u.id = p.unit_id
  left join public.members a on a.id = p.created_by
  where p.cancelled_at is null and p.removed_at is null
    and (
      (p.publish_at <= now()
       and p.publish_at > now() - make_interval(days => greatest(1, least(p_days, 365)))
       and (p.unit_id = any (me.up) or p.all_kerala_at is not null))
      or (p.publish_at > now() and p.created_by = me.mid)
    )
  order by (p.publish_at > now()) desc, p.publish_at desc
  limit 200
$$;

-- ---------------------------------------------------------------- flow 4

-- Every post in my tree (my own committee and everything below), with how
-- many it reached, opened and shared. For secretaries and media admins.
create or replace function public.media_area_posts(p_days int default 30)
returns table (
  id uuid, unit_id text, unit_name text, unit_level text, kind text, caption text,
  image_bucket text, image_path text, video_url text, author_name text,
  publish_at timestamptz, is_pending boolean, all_kerala boolean,
  members int, opened int, shared int)
language sql stable security definer set search_path = '' as $$
  select p.id, p.unit_id, u.name, u.level::text, p.kind, p.caption,
         p.image_bucket, p.image_path, p.video_url, a.full_name,
         p.publish_at, p.publish_at > now(), p.all_kerala_at is not null,
         (select count(*)::int from private.unit_tree_member_ids(p.unit_id)),
         (select count(*)::int from public.media_post_events e where e.post_id = p.id and e.kind = 'opened'),
         (select count(*)::int from public.media_post_events e where e.post_id = p.id and e.kind = 'shared')
  from public.media_posts p
  join public.units u on u.id = p.unit_id
  left join public.members a on a.id = p.created_by
  where p.unit_id = any (private.media_manage_unit_ids())
    and p.cancelled_at is null and p.removed_at is null
    and p.publish_at > now() - make_interval(days => greatest(1, least(p_days, 365)))
  order by p.publish_at desc
  limit 200
$$;

-- Remove a post from every feed. Anyone running the posting committee or
-- a committee above it may; a reason is needed unless it is your own post.
create or replace function public.remove_media_post(p_id uuid, p_reason text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v public.media_posts;
  v_me uuid := private.my_member_id();
  v_reason text := nullif(trim(coalesce(p_reason, '')), '');
  v_by text;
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
    select u.name into v_by
    from public.units u
    where u.id = any (private.media_post_unit_ids()) and u.id = any ((select ancestors from public.units where id = v.unit_id))
    order by array_length(u.ancestors, 1) desc limit 1;
    perform private.notify_push(jsonb_build_object(
      'type', 'direct', 'member_ids', jsonb_build_array(v.created_by),
      'title', 'Your post was removed' || coalesce(' by ' || v_by, ''),
      'body', v_reason,
      'data', jsonb_build_object('type', 'media_removed', 'post_id', v.id)));
  end if;
end $$;

-- The State team shares a district (or lower) post with all of Kerala.
create or replace function public.share_media_all_kerala(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v public.media_posts; v_level text;
begin
  if not ('state' = any (private.media_post_unit_ids())) then
    raise exception 'Only the State team can share a post to all of Kerala.' using errcode = 'P0001';
  end if;
  select * into v from public.media_posts where id = p_id;
  select level::text into v_level from public.units where id = v.unit_id;
  if v.id is null or v.removed_at is not null or v.cancelled_at is not null then
    raise exception 'This post is no longer there.' using errcode = 'P0001';
  end if;
  if v_level = 'state' then
    raise exception 'This is already a State post.' using errcode = 'P0001';
  end if;
  if v.publish_at > now() then
    raise exception 'It can be shared once it is live.' using errcode = 'P0001';
  end if;
  if v.all_kerala_at is not null then return; end if;
  update public.media_posts set all_kerala_at = now(), all_kerala_by = private.my_member_id() where id = p_id;
end $$;

-- ---------------------------------------------------------------- flow 5

-- Reach of one post inside one unit, with the units below it. With no unit,
-- the viewer's own scope: the posting committee if it is in their tree,
-- otherwise their own committee (for a post from above).
create or replace function public.media_reach(p_post uuid, p_unit text default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v public.media_posts;
  v_manage text[] := private.media_manage_unit_ids();
  v_scope text;
  v_scope_row public.units;
  v_out jsonb;
  v_names jsonb;
begin
  select * into v from public.media_posts where id = p_post and removed_at is null and cancelled_at is null;
  if v.id is null or cardinality(v_manage) = 0 then
    raise exception 'Reach is for secretaries and media admins.' using errcode = 'P0001';
  end if;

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
    if v_scope = any ((select ancestors from public.units where id = v.unit_id)) then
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

-- ---------------------------------------------------------------- flow 6

-- Posts older than 30 days that were meant for me, with search.
create or replace function public.media_archive(p_query text default null, p_kind text default null)
returns table (
  id uuid, unit_id text, unit_name text, unit_level text, kind text, caption text,
  image_bucket text, image_path text, video_path text, video_url text,
  author_name text, created_at timestamptz, publish_at timestamptz,
  is_pending boolean, is_mine boolean, all_kerala boolean,
  opened boolean, shared boolean, can_manage boolean)
language plpgsql stable security definer set search_path = '' as $$
declare
  v_q text := private.ml_norm(trim(coalesce(p_query, '')));
  v_words text[];
  v_keys text[];
begin
  if length(v_q) >= 2 then
    select array_agg(w), array_agg(private.study_key(w)) into v_words, v_keys
    from (select distinct w from regexp_split_to_table(v_q, '\s+') w where length(w) >= 2) x;
  end if;
  return query
  with me as (
    select private.my_member_id() as mid, private.my_upward_unit_ids() as up,
           private.media_manage_unit_ids() as manage
  )
  select p.id, p.unit_id, u.name, u.level::text, p.kind, p.caption,
         p.image_bucket, p.image_path, p.video_path, p.video_url,
         a.full_name, p.created_at, p.publish_at,
         false, p.created_by = me.mid, p.all_kerala_at is not null,
         true,
         exists (select 1 from public.media_post_events e where e.post_id = p.id and e.member_id = me.mid and e.kind = 'shared'),
         p.unit_id = any (me.manage)
  from public.media_posts p
  cross join me
  join public.units u on u.id = p.unit_id
  left join public.members a on a.id = p.created_by
  where p.cancelled_at is null and p.removed_at is null
    and p.publish_at <= now() - interval '30 days'
    and (p.unit_id = any (me.up) or p.all_kerala_at is not null or p.unit_id = any (me.manage))
    and (p_kind is null or p.kind = p_kind or (p_kind = 'video' and p.kind = 'link'))
    and (v_words is null or not exists (
          select 1 from unnest(v_words, v_keys) as k(w, kk)
          where not (p.search_text like '%' || k.w || '%'
                     or (length(k.kk) >= 3 and p.search_key like '%' || k.kk || '%')
                     or private.ml_norm(u.name) like '%' || k.w || '%')))
  order by p.publish_at desc
  limit 300;
end $$;

-- The party's official accounts: links only, never passwords.
create table public.media_accounts (
  id uuid primary key default gen_random_uuid(),
  unit_id text not null references public.units (id) on delete cascade,
  platform text not null check (platform in ('facebook', 'instagram', 'youtube', 'x', 'whatsapp', 'telegram', 'website')),
  url text not null check (url ~ '^https://'),
  label text not null default '' check (length(label) <= 80),
  added_by uuid references public.members (id) on delete set null default private.my_member_id(),
  created_at timestamptz not null default now(),
  unique (unit_id, platform, url)
);
create index media_accounts_unit_idx on public.media_accounts (unit_id);
create index media_accounts_added_by_idx on public.media_accounts (added_by);

alter table public.media_accounts enable row level security;
-- The State's and my own units' accounts (State, my district, and so on).
create policy "Members see the official accounts above them" on public.media_accounts
  for select to authenticated
  using (unit_id = 'state'
         or unit_id = any ((select private.my_upward_unit_ids())::text[])
         or unit_id = any ((select private.media_manage_unit_ids())::text[]));
grant select on public.media_accounts to authenticated;

-- State and district media teams (secretaries and media admins) keep them.
create or replace function private.can_edit_media_accounts(p_unit text)
returns boolean language sql stable security definer set search_path = '' as $$
  select p_unit = any (private.media_post_unit_ids())
     and exists (select 1 from public.units u where u.id = p_unit and u.level in ('state', 'district'))
$$;

create or replace function public.add_media_account(p_unit text, p_platform text, p_url text, p_label text default '')
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if not private.can_edit_media_accounts(p_unit) then
    raise exception 'Only the State and district media teams can add official accounts.' using errcode = 'P0001';
  end if;
  insert into public.media_accounts (unit_id, platform, url, label)
  values (p_unit, p_platform, trim(p_url), trim(coalesce(p_label, '')))
  on conflict (unit_id, platform, url) do update set label = excluded.label
  returning id into v_id;
  return v_id;
end $$;

create or replace function public.remove_media_account(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_unit text;
begin
  select unit_id into v_unit from public.media_accounts where id = p_id;
  if v_unit is null or not private.can_edit_media_accounts(v_unit) then
    raise exception 'You cannot remove this account.' using errcode = 'P0001';
  end if;
  delete from public.media_accounts where id = p_id;
end $$;

insert into public.media_accounts (unit_id, platform, url, label, added_by)
values ('state', 'youtube', 'https://www.youtube.com/@CPIMKeralam', '@CPIMKeralam', null)
on conflict do nothing;

revoke execute on function public.media_feed(int), public.media_area_posts(int),
  public.remove_media_post(uuid, text), public.share_media_all_kerala(uuid),
  public.media_reach(uuid, text), public.media_archive(text, text),
  public.add_media_account(text, text, text, text), public.remove_media_account(uuid) from public, anon;
grant execute on function public.media_feed(int), public.media_area_posts(int),
  public.remove_media_post(uuid, text), public.share_media_all_kerala(uuid),
  public.media_reach(uuid, text), public.media_archive(text, text),
  public.add_media_account(text, text, text, text), public.remove_media_account(uuid) to authenticated;

-- --------------------------------------------- notifications for all-Kerala

-- Every minute (outside 10 pm - 7 am IST): State posts go to everyone as
-- they go live; a post shared to all Kerala goes to everyone who has not
-- already had it (members outside the posting committee's tree).
create or replace function private.media_publish_tick()
returns void language plpgsql security definer set search_path = '' as $$
declare v record; v_ids uuid[];
begin
  if private.ist_quiet_now() then return; end if;
  for v in
    select p.id, p.caption, p.created_by, p.kind
    from public.media_posts p join public.units u on u.id = p.unit_id
    where p.notified_at is null and p.cancelled_at is null and p.removed_at is null
      and p.publish_at <= now() and u.level = 'state'
    order by p.publish_at
    for update of p skip locked
  loop
    select array_agg(t.member_id) into v_ids
    from private.unit_tree_member_ids('state') t
    where t.member_id is distinct from v.created_by;
    if v_ids is not null then
      perform private.notify_push(jsonb_build_object(
        'type', 'direct', 'member_ids', to_jsonb(v_ids),
        'title', 'State Committee: new ' || case v.kind when 'poster' then 'poster'
                   when 'notice' then 'notice' else 'video' end || ' to share',
        'body', coalesce(nullif(split_part(v.caption, E'\n', 1), ''), 'Open and share'),
        'data', jsonb_build_object('type', 'media', 'post_id', v.id)));
    end if;
    update public.media_posts set notified_at = now(), all_kerala_notified_at = now() where id = v.id;
  end loop;

  for v in
    select p.id, p.caption, p.created_by, p.unit_id, u.name as unit_name
    from public.media_posts p join public.units u on u.id = p.unit_id
    where p.all_kerala_at is not null and p.all_kerala_notified_at is null
      and p.cancelled_at is null and p.removed_at is null and p.publish_at <= now()
    order by p.all_kerala_at
    for update of p skip locked
  loop
    select array_agg(t.member_id) into v_ids
    from private.unit_tree_member_ids('state') t
    where t.member_id is distinct from v.created_by
      and t.member_id not in (select x.member_id from private.unit_tree_member_ids(v.unit_id) x);
    if v_ids is not null then
      perform private.notify_push(jsonb_build_object(
        'type', 'direct', 'member_ids', to_jsonb(v_ids),
        'title', 'Shared to all Kerala · from ' || v.unit_name,
        'body', coalesce(nullif(split_part(v.caption, E'\n', 1), ''), 'Open and share'),
        'data', jsonb_build_object('type', 'media', 'post_id', v.id)));
    end if;
    update public.media_posts set all_kerala_notified_at = now() where id = v.id;
  end loop;
end $$;
