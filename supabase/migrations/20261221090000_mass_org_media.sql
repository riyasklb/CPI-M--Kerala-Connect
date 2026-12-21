-- DYFI / SFI Media, the party way: secretaries, presidents and media admins
-- post; a post goes to the posting committee and everything below it; members
-- share with one tap; opened / shared is counted and read down the tree.

create table public.mass_org_posts (
  id uuid primary key default gen_random_uuid(),
  org_id text not null references public.mass_orgs (id),
  unit_id text not null references public.mass_org_units (id),
  kind text not null check (kind in ('poster', 'link', 'notice')),
  caption text not null default '' check (char_length(caption) <= 2000),
  image_path text,
  video_url text,
  created_by uuid references public.mass_org_people (id),
  created_at timestamptz not null default now(),
  removed_at timestamptz,
  removed_by uuid references public.mass_org_people (id),
  removed_reason text,
  is_demo boolean not null default false
);
create index mass_org_posts_unit_idx on public.mass_org_posts (unit_id, created_at desc);
create index mass_org_posts_created_idx on public.mass_org_posts (created_at desc) where removed_at is null;

create table public.mass_org_post_events (
  post_id uuid not null references public.mass_org_posts (id) on delete cascade,
  person_id uuid not null references public.mass_org_people (id) on delete cascade,
  kind text not null check (kind in ('opened', 'shared')),
  channel text,
  created_at timestamptz not null default now(),
  primary key (post_id, person_id, kind)
);
create index mass_org_post_events_person_idx on public.mass_org_post_events (person_id);

create table public.mass_org_media_admins (
  id uuid primary key default gen_random_uuid(),
  unit_id text not null references public.mass_org_units (id),
  person_id uuid not null references public.mass_org_people (id),
  given_by uuid references public.mass_org_people (id),
  given_at timestamptz not null default now(),
  ended_at timestamptz,
  ended_by uuid references public.mass_org_people (id),
  is_demo boolean not null default false
);
create unique index mass_org_media_admins_one on public.mass_org_media_admins (unit_id, person_id) where ended_at is null;

-- Read only through the functions below.
alter table public.mass_org_posts enable row level security;
alter table public.mass_org_post_events enable row level security;
alter table public.mass_org_media_admins enable row level security;

-- ---------------------------------------------------------------- helpers

-- Committees I post for: where I am secretary or president, or media admin.
create or replace function private.mo_post_unit_ids() returns text[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct x), '{}') from (
    select r.unit_id x from public.mass_org_roles r
     where r.person_id = (select private.mo_my_person_id()) and r.ended_on is null
       and r.role in ('secretary', 'president')
    union
    select a.unit_id from public.mass_org_media_admins a
     where a.person_id = (select private.mo_my_person_id()) and a.ended_at is null
  ) s
$$;

-- Posts I may remove and read reach for: those committees and everything below.
create or replace function private.mo_post_manage_unit_ids() returns text[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(u.id), '{}') from public.mass_org_units u
   where u.ancestors && (select private.mo_post_unit_ids())
$$;

-- Everyone with a current role in a committee's tree.
create or replace function private.mo_tree_people(p_unit text)
returns table (person_id uuid, unit_id text, role text)
language sql stable security definer set search_path = '' as $$
  select distinct on (r.person_id) r.person_id, r.unit_id, r.role::text
    from public.mass_org_roles r join public.mass_org_units u on u.id = r.unit_id
   where r.ended_on is null and u.ancestors @> array[p_unit]
   order by r.person_id, array_length(u.ancestors, 1)
$$;

revoke all on function private.mo_post_unit_ids(), private.mo_post_manage_unit_ids(), private.mo_tree_people(text) from public;

-- ---------------------------------------------------------------- posting

create or replace function public.mo_my_post_units()
returns table (unit_id text, unit_name text, level_key text, org_id text, as_admin boolean, people integer)
language sql stable security definer set search_path = '' as $$
  select u.id, u.name, u.level_key, u.org_id,
         not exists (select 1 from public.mass_org_roles r
                      where r.unit_id = u.id and r.person_id = (select private.mo_my_person_id())
                        and r.ended_on is null and r.role in ('secretary', 'president')),
         (select count(*)::int from private.mo_tree_people(u.id))
    from public.mass_org_units u
   where u.id = any (private.mo_post_unit_ids())
   order by array_length(u.ancestors, 1), u.name
$$;

create or replace function public.mo_post_create(p_unit text, p_kind text, p_caption text,
                                                 p_image_path text default null, p_video_url text default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := private.mo_my_person_id();
  v_unit public.mass_org_units;
  v_id uuid;
  v_caption text := btrim(coalesce(p_caption, ''));
  v_people uuid[];
begin
  if v_me is null or not (p_unit = any (private.mo_post_unit_ids())) then
    raise exception 'Only the secretary, president or a media admin of this committee can post.' using errcode = 'P0001';
  end if;
  select * into v_unit from public.mass_org_units where id = p_unit;
  if p_kind not in ('poster', 'link', 'notice') then
    raise exception 'Unknown kind of post.' using errcode = 'P0001';
  end if;
  if p_kind = 'poster' and (p_image_path is null or split_part(p_image_path, '/', 1) <> p_unit) then
    raise exception 'Add the photo again.' using errcode = 'P0001';
  end if;
  if p_kind = 'link' and coalesce(p_video_url, '') !~* '^https?://\S+$' then
    raise exception 'Paste a full link that starts with https://' using errcode = 'P0001';
  end if;
  if p_kind = 'notice' and v_caption = '' then
    raise exception 'Write something to post.' using errcode = 'P0001';
  end if;
  insert into public.mass_org_posts (org_id, unit_id, kind, caption, image_path, video_url, created_by)
  values (v_unit.org_id, p_unit, p_kind, v_caption,
          case when p_kind = 'poster' then p_image_path end,
          case when p_kind = 'link' then btrim(p_video_url) end, v_me)
  returning id into v_id;

  select array_agg(t.person_id) into v_people from private.mo_tree_people(p_unit) t;
  perform private.mo_push_people(v_people, v_unit.name,
    'New post to share' || case when v_caption <> '' then ': ' || left(v_caption, 90) else '' end,
    jsonb_build_object('type', 'mo_post', 'post_id', v_id, 'org_id', v_unit.org_id));
  return v_id;
end $$;

-- The poster can take it back within 5 minutes; the photo path is returned
-- so the app removes the file too.
create or replace function public.mo_post_undo(p_id uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare v public.mass_org_posts;
begin
  select * into v from public.mass_org_posts where id = p_id;
  if v.id is null or v.created_by is distinct from private.mo_my_person_id() then
    raise exception 'Only the person who posted can undo it.' using errcode = 'P0001';
  end if;
  if v.created_at < now() - interval '5 minutes' then
    raise exception 'More than 5 minutes have passed. Remove the post instead.' using errcode = 'P0001';
  end if;
  delete from public.mass_org_posts where id = p_id;
  return v.image_path;
end $$;

create or replace function public.mo_post_remove(p_id uuid, p_reason text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v public.mass_org_posts;
  v_me uuid := private.mo_my_person_id();
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
  v_mine boolean;
begin
  select * into v from public.mass_org_posts where id = p_id and removed_at is null;
  if v.id is null then raise exception 'This post was already removed.' using errcode = 'P0001'; end if;
  v_mine := v.created_by = v_me;
  if not v_mine and not (v.unit_id = any (private.mo_post_manage_unit_ids())) then
    raise exception 'Only the committee that posted it, or a committee above, can remove it.' using errcode = 'P0001';
  end if;
  if not v_mine and v_reason is null then
    raise exception 'Say why it is removed; the person who posted it is told.' using errcode = 'P0001';
  end if;
  update public.mass_org_posts set removed_at = now(), removed_by = v_me, removed_reason = v_reason where id = p_id;
  if not v_mine and v.created_by is not null then
    perform private.mo_push_people(array[v.created_by], 'Your post was removed',
      coalesce(v_reason, ''), jsonb_build_object('type', 'mo_post_removed', 'org_id', v.org_id));
  end if;
end $$;

-- ---------------------------------------------------------------- reading

create or replace function public.mo_posts(p_days integer default 30)
returns table (id uuid, org_id text, unit_id text, unit_name text, level_key text, kind text, caption text,
               image_path text, video_url text, author_name text, created_at timestamptz,
               is_mine boolean, opened boolean, shared boolean, can_manage boolean)
language sql stable security definer set search_path = '' as $$
  with me as (select private.mo_my_person_id() pid, private.mo_my_upward_unit_ids() up,
                     private.mo_post_manage_unit_ids() man)
  select p.id, p.org_id, p.unit_id, u.name, u.level_key, p.kind, p.caption, p.image_path, p.video_url,
         a.full_name, p.created_at, p.created_by = me.pid,
         exists (select 1 from public.mass_org_post_events e where e.post_id = p.id and e.person_id = me.pid and e.kind = 'opened'),
         exists (select 1 from public.mass_org_post_events e where e.post_id = p.id and e.person_id = me.pid and e.kind = 'shared'),
         p.created_by = me.pid or p.unit_id = any (me.man)
    from public.mass_org_posts p
    join public.mass_org_units u on u.id = p.unit_id
    left join public.mass_org_people a on a.id = p.created_by
    cross join me
   where p.removed_at is null
     and p.created_at > now() - make_interval(days => greatest(1, least(p_days, 120)))
     and p.unit_id = any (me.up)
   order by p.created_at desc
   limit 200
$$;

create or replace function public.mo_post_record(p_ids uuid[], p_kind text, p_channel text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare v_me uuid := private.mo_my_person_id();
begin
  if v_me is null or p_kind not in ('opened', 'shared') then return; end if;
  insert into public.mass_org_post_events (post_id, person_id, kind, channel)
  select p.id, v_me, p_kind, left(p_channel, 20) from public.mass_org_posts p
   where p.id = any (p_ids) and p.removed_at is null and p.unit_id = any (private.mo_my_upward_unit_ids())
  on conflict (post_id, person_id, kind) do update set channel = excluded.channel;
  if p_kind = 'shared' then
    insert into public.mass_org_post_events (post_id, person_id, kind)
    select p.id, v_me, 'opened' from public.mass_org_posts p
     where p.id = any (p_ids) and p.unit_id = any (private.mo_my_upward_unit_ids())
    on conflict do nothing;
  end if;
end $$;

-- Posts by my committees and everything below them, with counts.
create or replace function public.mo_area_posts(p_days integer default 30)
returns table (id uuid, org_id text, unit_id text, unit_name text, level_key text, kind text, caption text,
               image_path text, video_url text, author_name text, created_at timestamptz, is_mine boolean,
               people integer, opened integer, shared integer)
language sql stable security definer set search_path = '' as $$
  with me as (select private.mo_my_person_id() pid, private.mo_post_manage_unit_ids() man)
  select p.id, p.org_id, p.unit_id, u.name, u.level_key, p.kind, p.caption, p.image_path, p.video_url,
         a.full_name, p.created_at, p.created_by = me.pid,
         (select count(*)::int from private.mo_tree_people(p.unit_id)),
         (select count(*)::int from public.mass_org_post_events e where e.post_id = p.id and e.kind = 'opened'),
         (select count(*)::int from public.mass_org_post_events e where e.post_id = p.id and e.kind = 'shared')
    from public.mass_org_posts p
    join public.mass_org_units u on u.id = p.unit_id
    left join public.mass_org_people a on a.id = p.created_by
    cross join me
   where p.removed_at is null
     and p.created_at > now() - make_interval(days => greatest(1, least(p_days, 120)))
     and p.unit_id = any (me.man)
   order by p.created_at desc
   limit 150
$$;

-- Reach of one post, one committee at a time. Office-bearers at or above the
-- posting committee may start at the top of the post's tree; those inside it
-- only from their own committee down. Names only where members' names are
-- allowed (a unit, for its own office-bearers and the committee just above).
create or replace function public.mo_post_reach(p_post uuid, p_unit text default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v public.mass_org_posts;
  v_office text[] := private.mo_my_office_unit_ids();
  v_scope text;
  v_row public.mass_org_units;
  v_top boolean;
  v_out jsonb;
begin
  select * into v from public.mass_org_posts where id = p_post and removed_at is null;
  if v.id is null or cardinality(v_office) = 0 then
    raise exception 'Reach is for office-bearers.' using errcode = 'P0001';
  end if;
  -- At or above the posting committee?
  v_top := exists (select 1 from public.mass_org_units u where u.id = v.unit_id and u.ancestors && v_office);
  if p_unit is null then
    if v_top then v_scope := v.unit_id;
    else
      select u.id into v_scope from public.mass_org_units u
       where u.id = any (v_office) and u.ancestors @> array[v.unit_id]
       order by array_length(u.ancestors, 1) limit 1;
    end if;
  else
    select u.id into v_scope from public.mass_org_units u
     where u.id = p_unit and u.ancestors @> array[v.unit_id] and (v_top or u.ancestors && v_office);
  end if;
  if v_scope is null then
    raise exception 'This post did not go to your committees.' using errcode = 'P0001';
  end if;
  select * into v_row from public.mass_org_units where id = v_scope;

  with ppl as (select t.person_id from private.mo_tree_people(v_scope) t),
       ev as (select e.person_id, bool_or(e.kind = 'opened') o, bool_or(e.kind = 'shared') s
                from public.mass_org_post_events e where e.post_id = v.id group by e.person_id),
       kids as (
         select c.id, c.name, c.level_key,
                (select count(*) from private.mo_tree_people(c.id)) n,
                (select count(*) from private.mo_tree_people(c.id) t join ev on ev.person_id = t.person_id where ev.o) o,
                (select count(*) from private.mo_tree_people(c.id) t join ev on ev.person_id = t.person_id where ev.s) s
           from public.mass_org_units c where c.parent_id = v_scope)
  select jsonb_build_object(
    'unit_id', v_scope, 'unit_name', v_row.name, 'level_key', v_row.level_key,
    'can_go_up', v_scope <> v.unit_id and (v_top or v_row.parent_id = any (v_office) or exists (
       select 1 from public.mass_org_units pu where pu.id = v_row.parent_id and pu.ancestors && v_office)),
    'parent_id', v_row.parent_id,
    'people', (select count(*) from ppl),
    'with_app', (select count(*) from ppl join public.mass_org_people pe on pe.id = ppl.person_id where pe.user_id is not null),
    'opened', (select count(*) from ppl join ev on ev.person_id = ppl.person_id where ev.o),
    'shared', (select count(*) from ppl join ev on ev.person_id = ppl.person_id where ev.s),
    'children', coalesce((select jsonb_agg(jsonb_build_object('unit_id', k.id, 'unit_name', k.name, 'level_key', k.level_key,
                          'people', k.n, 'opened', k.o, 'shared', k.s) order by k.name) from kids k where k.n > 0), '[]'::jsonb))
  into v_out;

  if v_row.level_key = 'unit' and v_scope = any (private.mo_member_unit_ids()) then
    v_out := v_out || jsonb_build_object('names', coalesce((
      select jsonb_agg(jsonb_build_object('name', pe.full_name, 'role', t.role, 'has_app', pe.user_id is not null,
               'status', case when ev.s then 'shared' when ev.o then 'opened' else 'none' end)
             order by case when ev.s then 0 when ev.o then 1 else 2 end, pe.full_name)
        from private.mo_tree_people(v_scope) t
        join public.mass_org_people pe on pe.id = t.person_id
        left join (select e.person_id, bool_or(e.kind = 'opened') o, bool_or(e.kind = 'shared') s
                     from public.mass_org_post_events e where e.post_id = v.id group by e.person_id) ev
          on ev.person_id = t.person_id), '[]'::jsonb));
  end if;
  return v_out;
end $$;

-- Sharing down the tree for the Reports page: how many people shared at
-- least one post in the period, per committee below.
create or replace function public.mo_media_tree(p_unit text, p_days integer default 30) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_row public.mass_org_units;
  v_from timestamptz := now() - make_interval(days => greatest(1, least(p_days, 120)));
  v_out jsonb;
begin
  if not (p_unit = any (private.mo_visible_unit_ids())) then
    raise exception 'Only office-bearers of this committee or above can see this.' using errcode = 'P0001';
  end if;
  select * into v_row from public.mass_org_units where id = p_unit;

  with ev as (
         select e.person_id, bool_or(e.kind = 'opened') o, bool_or(e.kind = 'shared') s,
                count(*) filter (where e.kind = 'shared') shares
           from public.mass_org_post_events e join public.mass_org_posts p on p.id = e.post_id
          where p.created_at >= v_from and p.removed_at is null and p.org_id = v_row.org_id
          group by e.person_id),
       ppl as (select t.person_id, t.unit_id from private.mo_tree_people(p_unit) t),
       kids as (
         select c.id, c.name, c.level_key,
                count(pp.person_id) n,
                count(pe.user_id) app,
                count(*) filter (where ev.o) o,
                count(*) filter (where ev.s) s,
                coalesce(sum(ev.shares), 0) shares,
                (select count(*) from public.mass_org_posts p2 join public.mass_org_units pu on pu.id = p2.unit_id
                  where p2.removed_at is null and p2.created_at >= v_from and pu.ancestors @> array[c.id]) own_posts
           from public.mass_org_units c
           left join (select t.person_id, u2.ancestors from ppl t join public.mass_org_units u2 on u2.id = t.unit_id) pp
             on pp.ancestors @> array[c.id]
           left join public.mass_org_people pe on pe.id = pp.person_id
           left join ev on ev.person_id = pp.person_id
          where c.parent_id = p_unit
          group by c.id, c.name, c.level_key)
  select jsonb_build_object(
    'unit_id', p_unit, 'unit_name', v_row.name,
    'posts_in', (select count(*) from public.mass_org_posts p join public.mass_org_units u on u.id = p.unit_id
                  where p.removed_at is null and p.created_at >= v_from
                    and (u.id = any (v_row.ancestors) or u.ancestors @> array[p_unit])),
    'own_posts', (select count(*) from public.mass_org_posts p join public.mass_org_units u on u.id = p.unit_id
                   where p.removed_at is null and p.created_at >= v_from and u.ancestors @> array[p_unit]),
    'people', (select count(*) from ppl),
    'with_app', (select count(*) from ppl join public.mass_org_people pe on pe.id = ppl.person_id where pe.user_id is not null),
    'opened', (select count(*) from ppl join ev on ev.person_id = ppl.person_id where ev.o),
    'shared', (select count(*) from ppl join ev on ev.person_id = ppl.person_id where ev.s),
    'shares', (select coalesce(sum(ev.shares), 0) from ppl join ev on ev.person_id = ppl.person_id),
    'children', coalesce((select jsonb_agg(jsonb_build_object('unit_id', k.id, 'unit_name', k.name, 'level_key', k.level_key,
                     'people', k.n, 'with_app', k.app, 'opened', k.o, 'shared', k.s, 'shares', k.shares,
                     'own_posts', k.own_posts) order by k.name) from kids k), '[]'::jsonb))
  into v_out;
  return v_out;
end $$;

-- ---------------------------------------------------------------- media admins

create or replace function public.mo_media_admins(p_unit text)
returns table (id uuid, person_id uuid, full_name text, unit_role text, given_at timestamptz, given_by_name text)
language sql stable security definer set search_path = '' as $$
  select a.id, a.person_id, pe.full_name,
         (select r.role::text from public.mass_org_roles r where r.person_id = a.person_id and r.ended_on is null
           order by case r.role when 'secretary' then 0 when 'president' then 1 when 'reporter' then 2 else 3 end limit 1),
         a.given_at, g.full_name
    from public.mass_org_media_admins a
    join public.mass_org_people pe on pe.id = a.person_id
    left join public.mass_org_people g on g.id = a.given_by
   where a.unit_id = p_unit and a.ended_at is null and p_unit = any (private.mo_visible_unit_ids())
   order by a.given_at
$$;

-- The committee's secretary or president, or those of the committee directly
-- above, name a media admin from people in the committee or below it.
create or replace function public.mo_set_media_admin(p_unit text, p_person uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := private.mo_my_person_id();
  v_unit public.mass_org_units;
  v_id uuid;
begin
  select * into v_unit from public.mass_org_units where id = p_unit;
  if v_unit.id is null or not exists (
       select 1 from public.mass_org_roles r
        where r.person_id = v_me and r.ended_on is null and r.role in ('secretary', 'president')
          and r.unit_id in (v_unit.id, v_unit.parent_id)) then
    raise exception 'Only the secretary or president of this committee, or of the committee above, can name a media admin.' using errcode = 'P0001';
  end if;
  if not exists (select 1 from private.mo_tree_people(p_unit) t where t.person_id = p_person) then
    raise exception 'A media admin must be in this committee or a unit below it.' using errcode = 'P0001';
  end if;
  if (select count(*) from public.mass_org_media_admins where unit_id = p_unit and ended_at is null) >= 3 then
    raise exception 'A committee can have at most 3 media admins.' using errcode = 'P0001';
  end if;
  insert into public.mass_org_media_admins (unit_id, person_id, given_by)
  values (p_unit, p_person, v_me)
  on conflict (unit_id, person_id) where ended_at is null do nothing
  returning id into v_id;
  if v_id is not null then
    perform private.mo_push_people(array[p_person], 'You are a media admin',
      'You can now post for ' || v_unit.name || '.', jsonb_build_object('type', 'mo_post', 'org_id', v_unit.org_id));
  end if;
  return v_id;
end $$;

create or replace function public.mo_end_media_admin(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v public.mass_org_media_admins;
  v_unit public.mass_org_units;
  v_me uuid := private.mo_my_person_id();
begin
  select * into v from public.mass_org_media_admins where id = p_id and ended_at is null;
  if v.id is null then return; end if;
  select * into v_unit from public.mass_org_units where id = v.unit_id;
  if v.person_id <> v_me and not exists (
       select 1 from public.mass_org_roles r
        where r.person_id = v_me and r.ended_on is null and r.role in ('secretary', 'president')
          and r.unit_id in (v_unit.id, v_unit.parent_id)) then
    raise exception 'Only the secretary or president can remove a media admin.' using errcode = 'P0001';
  end if;
  update public.mass_org_media_admins set ended_at = now(), ended_by = v_me where id = p_id;
end $$;

revoke all on function public.mo_my_post_units(), public.mo_post_create(text, text, text, text, text),
  public.mo_post_undo(uuid), public.mo_post_remove(uuid, text), public.mo_posts(integer),
  public.mo_post_record(uuid[], text, text), public.mo_area_posts(integer), public.mo_post_reach(uuid, text),
  public.mo_media_tree(text, integer), public.mo_media_admins(text), public.mo_set_media_admin(text, uuid),
  public.mo_end_media_admin(uuid) from public, anon;
grant execute on function public.mo_my_post_units(), public.mo_post_create(text, text, text, text, text),
  public.mo_post_undo(uuid), public.mo_post_remove(uuid, text), public.mo_posts(integer),
  public.mo_post_record(uuid[], text, text), public.mo_area_posts(integer), public.mo_post_reach(uuid, text),
  public.mo_media_tree(text, integer), public.mo_media_admins(text), public.mo_set_media_admin(text, uuid),
  public.mo_end_media_admin(uuid) to authenticated;

-- ---------------------------------------------------------------- photos

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('mass-org-media', 'mass-org-media', true, 10485760, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

-- Path: <unit id>/<file>. Upload only for a committee you post for.
create policy "DYFI / SFI media: upload for my committees" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'mass-org-media' and (storage.foldername(name))[1] = any (private.mo_post_unit_ids()));
create policy "DYFI / SFI media: remove my committees' files" on storage.objects
  for delete to authenticated
  using (bucket_id = 'mass-org-media' and (storage.foldername(name))[1] = any (private.mo_post_unit_ids()));

grant execute on function private.mo_post_unit_ids() to authenticated;
