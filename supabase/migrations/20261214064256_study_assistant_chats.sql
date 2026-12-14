-- 14 Dec 2026: the study assistant becomes a chat, like ChatGPT. Questions
-- belong to a chat; members see their chats, start new ones, rename and
-- delete them, and choose the answer language (as the question, Malayalam or
-- English). A deleted chat disappears for the member; its questions stay in
-- the State study team's question log (and in the daily limit), hidden from
-- the member.

create table public.study_chats (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references public.members(id) on delete cascade,
  title text not null default '',
  answer_language text not null default 'auto',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  constraint study_chats_language_ok check (answer_language in ('auto', 'ml', 'en')),
  constraint study_chats_title_len check (char_length(title) <= 120)
);
create index study_chats_member_recent on public.study_chats (member_id, updated_at desc) where deleted_at is null;

alter table public.study_chats enable row level security;
create policy study_chats_read on public.study_chats for select to authenticated
  using (member_id = (select private.my_member_id()) and deleted_at is null);
grant select on public.study_chats to authenticated;

alter table public.study_questions
  add column chat_id uuid references public.study_chats(id) on delete set null,
  add column answer_language text,
  add column hidden boolean not null default false;
create index study_questions_chat on public.study_questions (chat_id, created_at);

drop policy study_questions_read on public.study_questions;
create policy study_questions_read on public.study_questions for select to authenticated
  using (
    (member_id = (select private.my_member_id()) and not hidden)
    or (select private.is_state_office())
    or ('state' = any (private.my_study_admin_unit_ids()))
  );

-- Earlier questions (before chats): one chat per member.
with firsts as (
  select distinct on (member_id) member_id, question, created_at
    from public.study_questions order by member_id, created_at
), made as (
  insert into public.study_chats (member_id, title, created_at, updated_at)
  select f.member_id, left(f.question, 60), f.created_at,
         (select max(created_at) from public.study_questions q where q.member_id = f.member_id)
    from firsts f
  returning id, member_id
)
update public.study_questions q set chat_id = m.id from made m where q.member_id = m.member_id;

create function public.rename_study_chat(p_id uuid, p_title text)
returns void language plpgsql security definer set search_path = '' as $$
declare t text := left(trim(coalesce(p_title, '')), 120);
begin
  if t = '' then raise exception 'Write a name for the chat.'; end if;
  update public.study_chats set title = t
   where id = p_id and member_id = private.my_member_id() and deleted_at is null;
  if not found then raise exception 'Chat not found.'; end if;
end $$;

create function public.delete_study_chat(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.study_chats set deleted_at = now()
   where id = p_id and member_id = private.my_member_id() and deleted_at is null;
  if not found then raise exception 'Chat not found.'; end if;
  update public.study_questions set hidden = true where chat_id = p_id;
end $$;

create function public.delete_all_study_chats()
returns integer language plpgsql security definer set search_path = '' as $$
declare me uuid := private.my_member_id(); n integer;
begin
  if me is null then raise exception 'Only party members can do this.'; end if;
  update public.study_chats set deleted_at = now() where member_id = me and deleted_at is null;
  get diagnostics n = row_count;
  update public.study_questions set hidden = true where member_id = me;
  return n;
end $$;

revoke all on function public.rename_study_chat(uuid, text), public.delete_study_chat(uuid), public.delete_all_study_chats() from public, anon;
grant execute on function public.rename_study_chat(uuid, text), public.delete_study_chat(uuid), public.delete_all_study_chats() to authenticated;
