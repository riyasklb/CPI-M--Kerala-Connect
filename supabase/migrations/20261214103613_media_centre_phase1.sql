-- Media Centre, Phase 1 flows 1-3 (concept note, December 2026).
--
-- Flow 1: members open "Today's posts" and share with one tap.
-- Flow 2: a secretary (or a media admin) posts in three taps. The audience
--         follows the committee tree by itself: the posting committee and
--         every unit below it. Posts go live 5 minutes later (undo window),
--         or at a chosen time (Send later).
-- Flow 3: State Committee posts notify straight away; every other level is
--         gathered into two digests a day (8 am and 6 pm IST). Nothing is
--         sent between 10 pm and 7 am IST.
--
-- Removal from above, Share to all Kerala and Reach screens come in the next
-- round; their columns are added now so no second table change is needed.

-- ------------------------------------------------------------ media admins

create table public.media_admins (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references public.members (id) on delete cascade,
  unit_id text not null references public.units (id) on delete cascade,
  granted_by uuid references public.members (id) on delete set null,
  created_at timestamptz not null default now(),
  revoked_at timestamptz,
  revoked_by uuid references public.members (id) on delete set null
);
create unique index media_admins_active_uq on public.media_admins (member_id, unit_id) where revoked_at is null;
create index media_admins_unit_idx on public.media_admins (unit_id);
create index media_admins_granted_by_idx on public.media_admins (granted_by);
create index media_admins_revoked_by_idx on public.media_admins (revoked_by);

create or replace function private.my_media_admin_unit_ids()
returns text[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(a.unit_id), '{}')
  from public.media_admins a
  where a.member_id = (select private.my_member_id()) and a.revoked_at is null
$$;

-- Committees this person may post for: any committee where they are
-- secretary (branch included), or where they are a media admin.
create or replace function private.media_post_unit_ids()
returns text[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct x), '{}')
  from unnest(private.my_secretary_unit_ids() || private.my_media_admin_unit_ids()) x
$$;

-- Every unit at or below a committee this person runs (secretary or media admin).
create or replace function private.media_manage_unit_ids()
returns text[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(u.id), '{}')
  from public.units u
  where u.ancestors && (select private.media_post_unit_ids())
$$;

create or replace function private.can_manage_media_admins(p_unit text)
returns boolean language sql stable security definer set search_path = '' as $$
  select p_unit = any (private.media_manage_unit_ids())
$$;

-- The units above (and including) every place this member belongs:
-- their home branch and each committee they hold a seat on.
create or replace function private.my_upward_unit_ids()
returns text[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct a), '{}')
  from public.units u, unnest(u.ancestors) a
  where u.id = any (private.my_seat_unit_ids())
     or u.id = (select m.home_branch_id from public.members m where m.user_id = (select auth.uid()))
$$;

-- Active members inside a committee's tree (home branch below it, or a seat below it).
create or replace function private.unit_tree_member_ids(p_unit text)
returns table (member_id uuid) language sql stable security definer set search_path = '' as $$
  select m.id
  from public.members m join public.units b on b.id = m.home_branch_id
  where m.status = 'active' and p_unit = any (b.ancestors)
  union
  select s.member_id
  from public.seats s
  join public.units u on u.id = s.unit_id
  join public.members m on m.id = s.member_id and m.status = 'active'
  where p_unit = any (u.ancestors)
$$;

alter table public.media_admins enable row level security;
create policy "See media admins in my tree" on public.media_admins
  for select to authenticated
  using (member_id = (select private.my_member_id())
         or unit_id = any ((select private.media_manage_unit_ids())::text[]));
grant select on public.media_admins to authenticated;

create or replace function public.appoint_media_admin(p_member uuid, p_unit text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if not private.can_manage_media_admins(p_unit) then
    raise exception 'You can appoint media admins only for your own committee or those below it.' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.members where id = p_member and status = 'active') then
    raise exception 'That member was not found.' using errcode = 'P0001';
  end if;
  select id into v_id from public.media_admins where member_id = p_member and unit_id = p_unit and revoked_at is null;
  if v_id is not null then return v_id; end if;
  insert into public.media_admins (member_id, unit_id, granted_by)
  values (p_member, p_unit, private.my_member_id()) returning id into v_id;
  perform private.notify_push(jsonb_build_object(
    'type', 'direct', 'member_ids', jsonb_build_array(p_member),
    'title', 'You are now a media admin',
    'body', (select name from public.units where id = p_unit) || ' · you can post in Media',
    'data', jsonb_build_object('type', 'media_admin')));
  return v_id;
end $$;

create or replace function public.remove_media_admin(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_unit text; v_member uuid;
begin
  select unit_id, member_id into v_unit, v_member from public.media_admins where id = p_id and revoked_at is null;
  if v_unit is null then
    raise exception 'You cannot remove this media admin.' using errcode = 'P0001';
  end if;
  -- An admin can't remove themselves through their own grant; the secretary can.
  if not (v_unit = any (private.media_manage_unit_ids()))
     or (v_member = private.my_member_id() and not (v_unit = any (
           select u.id from public.units u where u.ancestors && private.my_secretary_unit_ids()))) then
    raise exception 'You cannot remove this media admin.' using errcode = 'P0001';
  end if;
  update public.media_admins set revoked_at = now(), revoked_by = private.my_member_id() where id = p_id;
end $$;

-- ------------------------------------------------------------------ posts

create table public.media_posts (
  id uuid primary key default gen_random_uuid(),
  unit_id text not null references public.units (id) on delete cascade,
  kind text not null check (kind in ('poster', 'video', 'link', 'notice')),
  caption text not null default '' check (length(caption) <= 2000),
  image_bucket text not null default 'media-posts' check (image_bucket in ('media-posts', 'public-media')),
  image_path text,          -- poster, or a video's cover
  video_path text,          -- uploaded video (up to 50 MB)
  video_url text check (video_url is null or video_url ~ '^https://'),
  created_by uuid references public.members (id) on delete set null default private.my_member_id(),
  created_at timestamptz not null default now(),
  publish_at timestamptz not null,
  cancelled_at timestamptz,             -- undone before it went live
  notified_at timestamptz,              -- included in a push or digest
  removed_at timestamptz,               -- flow 4 (next round)
  removed_by uuid references public.members (id) on delete set null,
  removed_reason text,
  all_kerala_at timestamptz,            -- flow 4 (next round)
  all_kerala_by uuid references public.members (id) on delete set null,
  legacy_share_item_id uuid unique,
  constraint media_posts_has_content check (
    (kind = 'poster' and image_path is not null)
    or (kind = 'video' and video_path is not null)
    or (kind = 'link' and video_url is not null)
    or (kind = 'notice' and length(trim(caption)) > 0)
  )
);
create index media_posts_feed_idx on public.media_posts (publish_at desc)
  where cancelled_at is null and removed_at is null;
create index media_posts_unit_idx on public.media_posts (unit_id);
create index media_posts_created_by_idx on public.media_posts (created_by);
create index media_posts_removed_by_idx on public.media_posts (removed_by);
create index media_posts_all_kerala_by_idx on public.media_posts (all_kerala_by);
create index media_posts_to_notify_idx on public.media_posts (publish_at)
  where notified_at is null and cancelled_at is null and removed_at is null;

-- Opened / tapped Share. One row per member, post and kind.
create table public.media_post_events (
  post_id uuid not null references public.media_posts (id) on delete cascade,
  member_id uuid not null references public.members (id) on delete cascade,
  kind text not null check (kind in ('opened', 'shared')),
  channel text check (channel in ('whatsapp', 'status', 'facebook', 'instagram', 'save', 'other')),
  created_at timestamptz not null default now(),
  primary key (post_id, member_id, kind)
);
create index media_post_events_member_idx on public.media_post_events (member_id);

create or replace function private.can_see_media_post(p public.media_posts)
returns boolean language sql stable security definer set search_path = '' as $$
  select p.created_by = private.my_member_id()
      or p.unit_id = any (private.media_manage_unit_ids())
      or (p.cancelled_at is null and p.removed_at is null and p.publish_at <= now()
          and (p.all_kerala_at is not null or p.unit_id = any (private.my_upward_unit_ids())))
$$;

alter table public.media_posts enable row level security;
create policy "See media posts meant for me" on public.media_posts
  for select to authenticated using ((select private.can_see_media_post(media_posts)));
grant select on public.media_posts to authenticated;

alter table public.media_post_events enable row level security;
create policy "See my own media activity" on public.media_post_events
  for select to authenticated using (member_id = (select private.my_member_id()));
grant select on public.media_post_events to authenticated;

-- Who a post from this committee reaches, shown before sending.
create or replace function public.media_audience(p_unit text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v jsonb;
begin
  if not (p_unit = any (private.media_post_unit_ids())) then
    raise exception 'You cannot post for this committee.' using errcode = 'P0001';
  end if;
  select jsonb_build_object(
    'unit_name', (select name from public.units where id = p_unit),
    'level', (select level::text from public.units where id = p_unit),
    'districts', count(*) filter (where u.level = 'district' and u.id <> p_unit),
    'areas', count(*) filter (where u.level = 'area' and u.id <> p_unit),
    'locals', count(*) filter (where u.level = 'local' and u.id <> p_unit),
    'branches', count(*) filter (where u.level = 'branch' and u.id <> p_unit),
    'members', (select count(*) from private.unit_tree_member_ids(p_unit)))
  into v
  from public.units u where p_unit = any (u.ancestors);
  return v;
end $$;

create or replace function public.create_media_post(
  p_unit text, p_kind text, p_caption text,
  p_image_path text default null, p_video_path text default null,
  p_video_url text default null, p_publish_at timestamptz default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid;
  v_earliest timestamptz := now() + interval '5 minutes';
begin
  if not (p_unit = any (private.media_post_unit_ids())) then
    raise exception 'You cannot post for this committee.' using errcode = 'P0001';
  end if;
  if (p_image_path is not null and split_part(p_image_path, '/', 1) <> p_unit)
     or (p_video_path is not null and split_part(p_video_path, '/', 1) <> p_unit) then
    raise exception 'The file is not in this committee''s folder.' using errcode = 'P0001';
  end if;
  if p_publish_at is not null and p_publish_at > now() + interval '60 days' then
    raise exception 'Choose a time within the next 60 days.' using errcode = 'P0001';
  end if;
  insert into public.media_posts (unit_id, kind, caption, image_path, video_path, video_url, publish_at)
  values (p_unit, p_kind, trim(coalesce(p_caption, '')), p_image_path, p_video_path, nullif(trim(p_video_url), ''),
          greatest(coalesce(p_publish_at, v_earliest), v_earliest))
  returning id into v_id;
  return v_id;
end $$;

-- Undo: only before the post goes live.
create or replace function public.cancel_media_post(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v public.media_posts;
begin
  select * into v from public.media_posts where id = p_id;
  if v.id is null or not (v.created_by = private.my_member_id() or v.unit_id = any (private.media_post_unit_ids())) then
    raise exception 'You cannot undo this post.' using errcode = 'P0001';
  end if;
  if v.cancelled_at is not null then return; end if;
  if v.publish_at <= now() then
    raise exception 'This post is already live and can no longer be undone.' using errcode = 'P0001';
  end if;
  update public.media_posts set cancelled_at = now() where id = p_id;
end $$;

-- Today's posts (and the last p_days days), newest first, plus my own
-- posts still waiting to go live.
create or replace function public.media_feed(p_days int default 30)
returns table (
  id uuid, unit_id text, unit_name text, unit_level text, kind text, caption text,
  image_bucket text, image_path text, video_path text, video_url text,
  author_name text, created_at timestamptz, publish_at timestamptz,
  is_pending boolean, is_mine boolean, all_kerala boolean,
  opened boolean, shared boolean)
language sql stable security definer set search_path = '' as $$
  with me as (
    select private.my_member_id() as mid, private.my_upward_unit_ids() as up
  )
  select p.id, p.unit_id, u.name, u.level::text, p.kind, p.caption,
         p.image_bucket, p.image_path, p.video_path, p.video_url,
         a.full_name, p.created_at, p.publish_at,
         p.publish_at > now(), p.created_by = me.mid, p.all_kerala_at is not null,
         exists (select 1 from public.media_post_events e where e.post_id = p.id and e.member_id = me.mid and e.kind = 'opened'),
         exists (select 1 from public.media_post_events e where e.post_id = p.id and e.member_id = me.mid and e.kind = 'shared')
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

-- Opened / tapped Share, only for posts that are live and meant for me.
create or replace function public.media_record(p_ids uuid[], p_kind text, p_channel text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare v_me uuid := private.my_member_id(); v_up text[] := private.my_upward_unit_ids();
begin
  if v_me is null then return; end if;
  if p_kind not in ('opened', 'shared') then
    raise exception 'Unknown activity.' using errcode = 'P0001';
  end if;
  insert into public.media_post_events (post_id, member_id, kind, channel)
  select p.id, v_me, p_kind, case when p_kind = 'shared' then coalesce(p_channel, 'other') end
  from public.media_posts p
  where p.id = any (p_ids)
    and p.cancelled_at is null and p.removed_at is null and p.publish_at <= now()
    and (p.unit_id = any (v_up) or p.all_kerala_at is not null)
  on conflict do nothing;
  -- Sharing implies it was opened.
  if p_kind = 'shared' then
    insert into public.media_post_events (post_id, member_id, kind)
    select p.id, v_me, 'opened'
    from public.media_posts p
    where p.id = any (p_ids)
      and exists (select 1 from public.media_post_events e where e.post_id = p.id and e.member_id = v_me and e.kind = 'shared')
    on conflict do nothing;
  end if;
end $$;

revoke execute on function public.media_audience(text), public.create_media_post(text, text, text, text, text, text, timestamptz),
  public.cancel_media_post(uuid), public.media_feed(int), public.media_record(uuid[], text, text),
  public.appoint_media_admin(uuid, text), public.remove_media_admin(uuid) from public, anon;
grant execute on function public.media_audience(text), public.create_media_post(text, text, text, text, text, text, timestamptz),
  public.cancel_media_post(uuid), public.media_feed(int), public.media_record(uuid[], text, text),
  public.appoint_media_admin(uuid, text), public.remove_media_admin(uuid) to authenticated;

-- ---------------------------------------------------------------- storage

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('media-posts', 'media-posts', true, 52428800,
        array['image/jpeg', 'image/png', 'image/webp', 'image/heic', 'video/mp4', 'video/quicktime'])
on conflict (id) do nothing;

create policy "Media posters upload to their committee folder" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'media-posts'
              and (storage.foldername(name))[1] = any ((select private.media_post_unit_ids())::text[]));
create policy "Media posters remove from their committee folder" on storage.objects
  for delete to authenticated
  using (bucket_id = 'media-posts'
         and (storage.foldername(name))[1] = any ((select private.media_post_unit_ids())::text[]));

-- ----------------------------------------------------------- notifications

-- IST clock for quiet hours (10 pm - 7 am: nothing is sent).
create or replace function private.ist_quiet_now()
returns boolean language sql stable set search_path = '' as $$
  select extract(hour from (now() at time zone 'Asia/Kolkata')) >= 22
      or extract(hour from (now() at time zone 'Asia/Kolkata')) < 7
$$;

-- Every minute: State Committee posts (and, later, posts shared to all
-- Kerala) notify as soon as they go live, outside quiet hours.
create or replace function private.media_publish_tick()
returns void language plpgsql security definer set search_path = '' as $$
declare v record; v_ids uuid[];
begin
  if private.ist_quiet_now() then return; end if;
  for v in
    select p.id, p.caption, p.created_by, p.kind
    from public.media_posts p join public.units u on u.id = p.unit_id
    where p.notified_at is null and p.cancelled_at is null and p.removed_at is null
      and p.publish_at <= now() and (u.level = 'state' or p.all_kerala_at is not null)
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
    update public.media_posts set notified_at = now() where id = v.id;
  end loop;
end $$;

-- 8 am and 6 pm: one digest per member for everything else that went live.
create or replace function private.media_digest()
returns void language plpgsql security definer set search_path = '' as $$
declare v record; v_posts uuid[];
begin
  select array_agg(p.id) into v_posts
  from public.media_posts p
  where p.notified_at is null and p.cancelled_at is null and p.removed_at is null
    and p.publish_at <= now();
  if v_posts is null then return; end if;

  for v in
    with per_member as (
      select t.member_id,
             count(distinct p.id) as n,
             string_agg(distinct u.name, ' · ') as units
      from public.media_posts p
      join public.units u on u.id = p.unit_id
      cross join lateral private.unit_tree_member_ids(p.unit_id) t
      where p.id = any (v_posts) and t.member_id is distinct from p.created_by
      group by t.member_id
    )
    select n, units, array_agg(member_id) as ids
    from per_member group by n, units
  loop
    perform private.notify_push(jsonb_build_object(
      'type', 'direct', 'member_ids', to_jsonb(v.ids),
      'title', case when extract(hour from (now() at time zone 'Asia/Kolkata')) < 12
                    then 'Morning digest' else 'Evening digest' end,
      'body', v.n || case when v.n = 1 then ' new post' else ' new posts' end || ' to share · ' || v.units,
      'data', jsonb_build_object('type', 'media')));
  end loop;

  update public.media_posts set notified_at = now() where id = any (v_posts);
end $$;

select cron.schedule('media-publish', '* * * * *', 'select private.media_publish_tick()');
select cron.schedule('media-digest-morning', '30 2 * * *', 'select private.media_digest()');   -- 8:00 IST
select cron.schedule('media-digest-evening', '30 12 * * *', 'select private.media_digest()');  -- 18:00 IST

-- ------------------------------------------- move "Posters & videos" across

insert into public.media_posts (unit_id, kind, caption, image_bucket, image_path, video_url,
                                created_by, created_at, publish_at, notified_at, legacy_share_item_id)
select s.unit_id,
       case s.kind when 'poster' then 'poster' else 'link' end,
       trim(both E'\n' from s.title || case when s.caption <> '' then E'\n\n' || s.caption else '' end),
       'public-media', s.image_path, s.video_url,
       s.created_by, s.created_at, s.created_at, s.created_at, s.id
from public.share_items s
where s.is_published
on conflict (legacy_share_item_id) do nothing;
