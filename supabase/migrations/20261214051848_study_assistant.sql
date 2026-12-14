-- Study assistant (concept note flow 8): library passages with embeddings for
-- meaning search, a log of questions and answers, and material requests.

create extension if not exists vector with schema extensions;

-- 1. Passages of approved library material, with a Gemini embedding each.
alter table public.study_items add column if not exists ai_indexed_at timestamptz;

create table if not exists public.study_chunks (
  id bigint generated always as identity primary key,
  item_id uuid not null references public.study_items(id) on delete cascade,
  page int not null default 0,          -- 0 = the item's own details; otherwise the PDF page
  chunk_no int not null default 0,
  body text not null,
  embedding extensions.vector(768),
  created_at timestamptz not null default now(),
  unique (item_id, page, chunk_no)
);
create index if not exists study_chunks_item on public.study_chunks (item_id, page);
create index if not exists study_chunks_embedding on public.study_chunks
  using hnsw (embedding extensions.vector_cosine_ops);
alter table public.study_chunks enable row level security;   -- no policies: server only

create or replace function private.study_ai_reset()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_table_name = 'study_pages' then
    update public.study_items set ai_indexed_at = null where id = new.item_id and ai_indexed_at is not null;
    return new;
  end if;
  if new.title is distinct from old.title or new.description is distinct from old.description
     or new.body is distinct from old.body or new.source is distinct from old.source
     or new.author is distinct from old.author or new.file_path is distinct from old.file_path
     or new.status is distinct from old.status or new.is_published is distinct from old.is_published
     or new.meta is distinct from old.meta then
    new.ai_indexed_at := null;
    delete from public.study_chunks where item_id = new.id;
  end if;
  return new;
end $$;

drop trigger if exists study_items_ai_reset on public.study_items;
create trigger study_items_ai_reset before update on public.study_items
  for each row execute function private.study_ai_reset();
drop trigger if exists study_pages_ai_reset on public.study_pages;
create trigger study_pages_ai_reset after insert on public.study_pages
  for each row execute function private.study_ai_reset();

create or replace function public.study_ai_todo(p_limit int default 10)
returns setof public.study_items
language sql stable security definer set search_path = '' as $$
  select * from public.study_items
  where status = 'approved' and is_published and ai_indexed_at is null
  order by created_at
  limit p_limit
$$;

create or replace function public.study_match_chunks(p_embedding extensions.vector(768), p_count int default 12)
returns table(chunk_id bigint, item_id uuid, page int, body text, similarity float)
language sql stable security definer set search_path = '' as $$
  select c.id, c.item_id, c.page, c.body, 1 - (c.embedding operator(extensions.<=>) p_embedding)
  from public.study_chunks c
  join public.study_items i on i.id = c.item_id
  where i.status = 'approved' and i.is_published and c.embedding is not null
  order by c.embedding operator(extensions.<=>) p_embedding
  limit p_count
$$;

revoke all on function public.study_ai_todo(int) from public, anon, authenticated;
revoke all on function public.study_match_chunks(extensions.vector, int) from public, anon, authenticated;
grant execute on function public.study_ai_todo(int) to service_role;
grant execute on function public.study_match_chunks(extensions.vector, int) to service_role;
grant all on public.study_chunks to service_role;

-- 2. Every question and answer, so study admins can check quality.
create table if not exists public.study_questions (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references public.members(id) on delete cascade,
  question text not null check (length(question) between 2 and 1000),
  mode text not null check (mode in ('library', 'web', 'not_found', 'error')),
  answer text not null default '',
  sources jsonb not null default '[]',
  search_queries text[] not null default '{}',
  feedback smallint check (feedback in (-1, 1)),
  feedback_note text,
  model text,
  tokens_in int,
  tokens_out int,
  searches int,
  created_at timestamptz not null default now()
);
create index if not exists study_questions_member on public.study_questions (member_id, created_at desc);
alter table public.study_questions enable row level security;

create policy study_questions_read on public.study_questions for select to authenticated
  using (member_id = (select private.my_member_id())
         or (select private.is_state_office())
         or 'state' = any (private.my_study_admin_unit_ids()));
grant select on public.study_questions to authenticated;
grant all on public.study_questions to service_role;

create or replace function public.study_question_feedback(p_id uuid, p_value smallint, p_note text default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.study_questions
     set feedback = case when p_value in (-1, 1) then p_value end,
         feedback_note = nullif(trim(coalesce(p_note, '')), '')
   where id = p_id and member_id = private.my_member_id();
  if not found then raise exception 'Question not found.'; end if;
end $$;
revoke all on function public.study_question_feedback(uuid, smallint, text) from public, anon;
grant execute on function public.study_question_feedback(uuid, smallint, text) to authenticated;

-- 3. "Request material": the topic goes to the member's committee secretaries
-- and the study admins over their branch, so the library can grow.
create table if not exists public.study_requests (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references public.members(id) on delete cascade,
  unit_id text not null references public.units(id),
  question_id uuid references public.study_questions(id) on delete set null,
  topic text not null check (length(topic) between 2 and 1000),
  status text not null default 'open' check (status in ('open', 'done', 'closed')),
  note text,
  handled_by uuid references public.members(id),
  handled_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists study_requests_unit on public.study_requests (unit_id, status);
alter table public.study_requests enable row level security;

create policy study_requests_read on public.study_requests for select to authenticated
  using (member_id = (select private.my_member_id())
         or unit_id = any (private.managed_unit_ids())
         or unit_id = any (private.my_secretary_unit_ids())
         or private.study_admin_covers(unit_id)
         or (select private.is_state_office()));
grant select on public.study_requests to authenticated;

create or replace function public.request_study_material(p_topic text, p_question uuid default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := private.my_member_id();
  v_branch text;
  v_unit public.units;
  v_id uuid;
  v_to uuid[];
  v_who text;
begin
  if v_me is null then raise exception 'Sign in first.'; end if;
  if length(trim(coalesce(p_topic, ''))) < 2 then raise exception 'Write what you need.'; end if;
  select home_branch_id, full_name into v_branch, v_who from public.members where id = v_me;
  if v_branch is null then raise exception 'Your branch is not set in your profile.'; end if;
  select * into v_unit from public.units where id = v_branch;
  if (select count(*) from public.study_requests
       where member_id = v_me and created_at > now() - interval '1 day') >= 10 then
    raise exception 'You have sent 10 requests today. Try again tomorrow.';
  end if;
  insert into public.study_requests (member_id, unit_id, question_id, topic)
  values (v_me, v_branch, p_question, left(trim(p_topic), 1000))
  returning id into v_id;

  v_to := array(
    select distinct x from (
      select s.member_id x from public.seats s
      where s.role = 'secretary' and s.unit_id in (v_unit.id, v_unit.parent_id)
      union
      select a.member_id from public.study_admins a
      where a.revoked_at is null and (a.unit_id = any (v_unit.ancestors) or a.unit_id = v_unit.id)
    ) t where x <> v_me);
  if cardinality(v_to) > 0 then
    perform private.notify_push(jsonb_build_object(
      'type', 'direct', 'member_ids', to_jsonb(v_to),
      'title', 'Study material requested · ' || coalesce(v_who, v_unit.name),
      'body', left(trim(p_topic), 140),
      'data', jsonb_build_object('type', 'study_request', 'request_id', v_id)));
  end if;
  return v_id;
end $$;
revoke all on function public.request_study_material(text, uuid) from public, anon;
grant execute on function public.request_study_material(text, uuid) to authenticated;

create or replace function public.close_study_request(p_id uuid, p_done boolean, p_note text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare r public.study_requests;
begin
  select * into r from public.study_requests where id = p_id;
  if r.id is null then raise exception 'Request not found.'; end if;
  if not (r.unit_id = any (private.managed_unit_ids()) or r.unit_id = any (private.my_secretary_unit_ids())
          or private.study_admin_covers(r.unit_id) or private.is_state_office()) then
    raise exception 'Only the secretary or a study admin can close this request.';
  end if;
  update public.study_requests
     set status = case when p_done then 'done' else 'closed' end,
         note = nullif(trim(coalesce(p_note, '')), ''),
         handled_by = private.my_member_id(), handled_at = now()
   where id = p_id;
  perform private.notify_push(jsonb_build_object(
    'type', 'direct', 'member_ids', jsonb_build_array(r.member_id),
    'title', case when p_done then 'Your study request was answered' else 'Your study request was closed' end,
    'body', left(r.topic, 100) || case when coalesce(trim(p_note), '') <> '' then ' — ' || trim(p_note) else '' end,
    'data', jsonb_build_object('type', 'study_request', 'request_id', r.id)));
end $$;
revoke all on function public.close_study_request(uuid, boolean, text) from public, anon;
grant execute on function public.close_study_request(uuid, boolean, text) to authenticated;

-- 4. The indexer runs every 10 minutes when there is something to index.
create or replace function private.run_study_embed()
returns void language plpgsql security definer set search_path = '' as $$
declare v_url text; v_secret text;
begin
  if not exists (select 1 from public.study_items
                 where status = 'approved' and is_published and ai_indexed_at is null)
     and not exists (select 1 from public.study_chunks where embedding is null) then
    return;
  end if;
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'push_function_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'push_webhook_secret';
  if v_url is null or v_secret is null then return; end if;
  perform net.http_post(
    url := replace(v_url, '/send-push', '/study-embed'),
    body := '{}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', v_secret),
    timeout_milliseconds := 150000);
end $$;

select cron.unschedule(jobid) from cron.job where jobname = 'study-embed';
select cron.schedule('study-embed', '*/10 * * * *', $$select private.run_study_embed()$$);
