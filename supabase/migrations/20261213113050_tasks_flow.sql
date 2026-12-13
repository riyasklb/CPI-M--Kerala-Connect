-- Party work (tasks): the server records who gave the task; the person
-- doing it may change only its status and progress note; they are told
-- when work is given, and whoever gave it is told when it is done.

create or replace function private.task_before_write()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := private.my_member_id();
begin
  if tg_op = 'INSERT' then
    -- Who gave it is whoever is signed in (server jobs keep what they set).
    if v_me is not null then
      new.created_by := v_me;
    end if;
    return new;
  end if;

  -- Server jobs (reminders) and the committee's secretaries change anything.
  if (select auth.uid()) is null or old.unit_id = any (private.my_secretary_unit_ids()) then
    return new;
  end if;
  -- Everyone else (the person doing it): status and progress only.
  if new.title is distinct from old.title
     or new.due is distinct from old.due
     or new.assignee_id is distinct from old.assignee_id
     or new.unit_id is distinct from old.unit_id
     or new.kind is distinct from old.kind
     or new.details is distinct from old.details
     or new.meeting_id is distinct from old.meeting_id
     or new.agenda_index is distinct from old.agenda_index
     or new.group_id is distinct from old.group_id
     or new.created_by is distinct from old.created_by then
    raise exception 'Only the committee secretary can change this task. You can update its status and progress.'
      using errcode = 'P0001';
  end if;
  return new;
end $$;

drop trigger if exists action_items_guard on public.action_items;
create trigger action_items_guard before insert or update on public.action_items
  for each row execute function private.task_before_write();

-- Tell people: new work to the person doing it; "done" to whoever gave it.
create or replace function private.task_notice()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := private.my_member_id();
  v_unit text;
  v_who text;
  v_to uuid[];
begin
  select name into v_unit from public.units where id = new.unit_id;
  if tg_op = 'INSERT' then
    if new.assignee_id is null or new.assignee_id is not distinct from v_me then
      return new;
    end if;
    perform private.notify_push(jsonb_build_object(
      'type', 'direct', 'member_ids', jsonb_build_array(new.assignee_id),
      'title', case when new.meeting_id is not null then 'Decision for you · ' else 'New task · ' end || v_unit,
      'body', new.title || ' · due ' || to_char(new.due, 'DD Mon'),
      'data', jsonb_build_object('type', 'task', 'task_id', new.id)));
    return new;
  end if;

  if new.status::text = 'done' and old.status::text <> 'done' then
    -- To whoever gave it; if unknown, the committee's secretaries.
    v_to := case when new.created_by is not null then array[new.created_by]
                 else array(select s.member_id from public.seats s
                            where s.unit_id = new.unit_id and s.role = 'secretary') end;
    v_to := array(select x from unnest(v_to) x where v_me is null or x <> v_me);
    if cardinality(v_to) > 0 then
      select full_name into v_who from public.members where id = new.assignee_id;
      perform private.notify_push(jsonb_build_object(
        'type', 'direct', 'member_ids', to_jsonb(v_to),
        'title', 'Task done · ' || coalesce(v_who, v_unit),
        'body', new.title || case when coalesce(new.progress_note, '') <> '' then ' — ' || new.progress_note else '' end,
        'data', jsonb_build_object('type', 'task', 'task_id', new.id)));
    end if;
  end if;
  return new;
end $$;

drop trigger if exists action_items_notice_ins on public.action_items;
create trigger action_items_notice_ins after insert on public.action_items
  for each row execute function private.task_notice();
drop trigger if exists action_items_notice_upd on public.action_items;
create trigger action_items_notice_upd after update of status on public.action_items
  for each row execute function private.task_notice();
