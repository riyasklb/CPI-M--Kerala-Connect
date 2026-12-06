-- Chat: one group per committee and branch (its seat holders), plus
-- one-to-one chats between members. Text and photos.

-- ------------------------------------------------------------------ tables

create table public.chat_threads (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('unit', 'direct')),
  -- Committee or branch group: the unit whose members are in it.
  unit_id text unique references public.units(id) on delete cascade,
  -- One-to-one chat: '<smaller member id>:<larger member id>', so the same
  -- two people always share one chat.
  direct_key text unique,
  created_at timestamptz not null default now(),
  last_message_at timestamptz,
  check ((kind = 'unit') = (unit_id is not null)),
  check ((kind = 'direct') = (direct_key is not null))
);

-- The two people in a one-to-one chat. (Group members come from seats.)
create table public.chat_participants (
  thread_id uuid not null references public.chat_threads(id) on delete cascade,
  member_id uuid not null references public.members(id) on delete cascade,
  primary key (thread_id, member_id)
);
create index chat_participants_member_idx on public.chat_participants (member_id);

create table public.chat_messages (
  id uuid primary key default gen_random_uuid(),
  thread_id uuid not null references public.chat_threads(id) on delete cascade,
  sender_id uuid not null references public.members(id) on delete cascade,
  body text not null default '' check (length(body) <= 4000),
  -- Path in the private chat-images bucket: '<thread id>/<file>'.
  image_path text,
  reply_to uuid references public.chat_messages(id) on delete set null,
  created_at timestamptz not null default now(),
  -- Set when the sender deletes the message ("This message was deleted").
  deleted_at timestamptz,
  check (deleted_at is not null or length(trim(body)) > 0 or image_path is not null)
);
create index chat_messages_thread_time_idx on public.chat_messages (thread_id, created_at desc);
create index chat_messages_sender_idx on public.chat_messages (sender_id);
create index chat_messages_reply_idx on public.chat_messages (reply_to);

-- How far each person has read in each chat (unread counts and ticks).
create table public.chat_reads (
  thread_id uuid not null references public.chat_threads(id) on delete cascade,
  member_id uuid not null references public.members(id) on delete cascade,
  last_read_at timestamptz not null default now(),
  primary key (thread_id, member_id)
);
create index chat_reads_member_idx on public.chat_reads (member_id);

alter table public.chat_threads enable row level security;
alter table public.chat_participants enable row level security;
alter table public.chat_messages enable row level security;
alter table public.chat_reads enable row level security;

-- ----------------------------------------------------------------- helpers

-- Chats the signed-in member is in: the groups of the units where they hold
-- a seat, and their one-to-one chats.
create or replace function private.my_thread_ids()
returns uuid[]
language sql stable security definer
set search_path = ''
as $$
  select coalesce(array_agg(t.id), '{}')
  from public.chat_threads t
  where (t.kind = 'unit' and t.unit_id = any (private.my_seat_unit_ids()))
     or (t.kind = 'direct' and exists (
           select 1 from public.chat_participants p
           where p.thread_id = t.id and p.member_id = private.my_member_id()))
$$;

-- Storage paths are '<thread id>/<file>': allowed only for your own chats.
create or replace function private.can_use_chat_path(path text)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select split_part(path, '/', 1) = any (
    select t::text from unnest(private.my_thread_ids()) as t)
$$;

revoke all on function private.my_thread_ids() from public;
revoke all on function private.can_use_chat_path(text) from public;
grant execute on function private.my_thread_ids() to authenticated;
grant execute on function private.can_use_chat_path(text) to authenticated;

-- Keeps chat_threads.last_message_at current (members cannot edit threads).
create or replace function private.touch_chat_thread()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  update public.chat_threads set last_message_at = new.created_at where id = new.thread_id;
  return new;
end
$$;
revoke all on function private.touch_chat_thread() from public;
create trigger chat_messages_touch_thread
  after insert on public.chat_messages
  for each row execute function private.touch_chat_thread();

-- Every committee and branch gets its group, now and when added later.
create or replace function private.create_unit_chat()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  insert into public.chat_threads (kind, unit_id) values ('unit', new.id)
  on conflict (unit_id) do nothing;
  return new;
end
$$;
revoke all on function private.create_unit_chat() from public;
create trigger units_create_chat
  after insert on public.units
  for each row execute function private.create_unit_chat();

insert into public.chat_threads (kind, unit_id)
select 'unit', id from public.units
on conflict (unit_id) do nothing;

-- ---------------------------------------------------------------- policies

create policy "Members see their chats" on public.chat_threads
  for select to authenticated
  using (id = any ((select private.my_thread_ids())::uuid[]));

create policy "Members see who is in their chats" on public.chat_participants
  for select to authenticated
  using (thread_id = any ((select private.my_thread_ids())::uuid[]));

create policy "Members read their chats" on public.chat_messages
  for select to authenticated
  using (thread_id = any ((select private.my_thread_ids())::uuid[]));

create policy "Members write in their chats" on public.chat_messages
  for insert to authenticated
  with check (
    thread_id = any ((select private.my_thread_ids())::uuid[])
    and sender_id = (select private.my_member_id())
    and deleted_at is null
    and (image_path is null or split_part(image_path, '/', 1) = thread_id::text)
  );

create policy "Senders delete their own messages" on public.chat_messages
  for update to authenticated
  using (sender_id = (select private.my_member_id()))
  with check (sender_id = (select private.my_member_id()));

create policy "Members see read status in their chats" on public.chat_reads
  for select to authenticated
  using (thread_id = any ((select private.my_thread_ids())::uuid[]));

create policy "Members record their own reading" on public.chat_reads
  for insert to authenticated
  with check (
    member_id = (select private.my_member_id())
    and thread_id = any ((select private.my_thread_ids())::uuid[])
  );

create policy "Members update their own reading" on public.chat_reads
  for update to authenticated
  using (member_id = (select private.my_member_id()))
  with check (member_id = (select private.my_member_id()));

-- Only signed-in members; visitors get nothing.
revoke all on public.chat_threads, public.chat_participants, public.chat_messages,
  public.chat_reads from anon, authenticated;
grant select on public.chat_threads, public.chat_participants to authenticated;
grant select, insert on public.chat_messages to authenticated;
-- Deleting a message only blanks it: no editing other columns.
grant update (body, image_path, deleted_at) on public.chat_messages to authenticated;
grant select, insert, update on public.chat_reads to authenticated;

-- ------------------------------------------------------- RPC functions

-- Opens (or creates) the one-to-one chat with another member. Only with
-- someone you can see in the organisation.
create or replace function public.start_direct_chat(other_member uuid)
returns uuid
language plpgsql security definer
set search_path = ''
as $$
declare
  me uuid := private.my_member_id();
  chat_key text;
  chat_id uuid;
begin
  if me is null then
    raise exception 'Only party members can chat' using errcode = '42501';
  end if;
  if other_member = me then
    raise exception 'You cannot start a chat with yourself' using errcode = '22023';
  end if;
  if not exists (
       select 1 from public.seats s
       where s.member_id = other_member and s.unit_id = any (private.visible_unit_ids()))
     and not exists (
       select 1 from public.members m
       where m.id = other_member and m.home_branch_id = any (private.visible_unit_ids())) then
    raise exception 'Member not found' using errcode = '42501';
  end if;

  chat_key := least(me::text, other_member::text) || ':' || greatest(me::text, other_member::text);
  insert into public.chat_threads (kind, direct_key) values ('direct', chat_key)
  on conflict (direct_key) do nothing
  returning id into chat_id;

  if chat_id is null then
    select id into chat_id from public.chat_threads where direct_key = chat_key;
  else
    insert into public.chat_participants (thread_id, member_id)
    values (chat_id, me), (chat_id, other_member);
  end if;
  return chat_id;
end
$$;
revoke all on function public.start_direct_chat(uuid) from public, anon;
grant execute on function public.start_direct_chat(uuid) to authenticated;

-- The chat list: each of my chats with its last message, unread count and,
-- for one-to-one chats, the other person's name (even if they sit higher up
-- and would otherwise be hidden from me).
create or replace function public.my_chats()
returns table (
  thread_id uuid,
  kind text,
  unit_id text,
  other_member_id uuid,
  other_name text,
  last_body text,
  last_has_image boolean,
  last_deleted boolean,
  last_sender_id uuid,
  last_at timestamptz,
  unread integer
)
language sql stable security definer
set search_path = ''
as $$
  with me as (select private.my_member_id() as id),
  mine as (
    select t.* from public.chat_threads t
    where t.id = any (private.my_thread_ids())
  )
  select
    t.id,
    t.kind,
    t.unit_id,
    other.id,
    other.full_name,
    last.body,
    last.image_path is not null,
    last.deleted_at is not null,
    last.sender_id,
    coalesce(last.created_at, t.last_message_at),
    (select count(*)::int from public.chat_messages m
      where m.thread_id = t.id
        and m.sender_id <> (select id from me)
        and m.deleted_at is null
        and m.created_at > coalesce(
          (select r.last_read_at from public.chat_reads r
            where r.thread_id = t.id and r.member_id = (select id from me)),
          '-infinity'::timestamptz))
  from mine t
  left join lateral (
    select m.body, m.image_path, m.deleted_at, m.sender_id, m.created_at
    from public.chat_messages m
    where m.thread_id = t.id
    order by m.created_at desc
    limit 1
  ) last on true
  left join lateral (
    select mb.id, mb.full_name
    from public.chat_participants p
    join public.members mb on mb.id = p.member_id
    where t.kind = 'direct' and p.thread_id = t.id and p.member_id <> (select id from me)
    limit 1
  ) other on true
$$;
revoke all on function public.my_chats() from public, anon;
grant execute on function public.my_chats() to authenticated;

-- ----------------------------------------------------------------- photos

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('chat-images', 'chat-images', false, 5242880,
        array['image/jpeg', 'image/png', 'image/webp', 'image/heic'])
on conflict (id) do nothing;

create policy "Chat members see chat photos" on storage.objects
  for select to authenticated
  using (bucket_id = 'chat-images' and private.can_use_chat_path(name));

create policy "Chat members add chat photos" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'chat-images' and private.can_use_chat_path(name));

-- ------------------------------------------------------------- live updates

alter publication supabase_realtime add table public.chat_messages, public.chat_reads;
