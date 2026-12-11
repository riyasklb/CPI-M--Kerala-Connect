-- Circulars are only sent now: nothing records who opened or replied (2026-12-11).
drop function if exists public.mark_circular_read(uuid);
drop function if exists public.respond_circular(uuid, text, public.reply_status, text);
drop policy if exists "Secretaries reply for their committee" on public.circular_targets;
delete from public.circular_events where kind in ('read', 'acknowledged', 'acted_on', 'reopened');
alter table public.circular_targets
  drop column if exists status,
  drop column if exists note,
  drop column if exists responded_at,
  drop column if exists read_at,
  drop column if exists responded_by;
drop type if exists public.reply_status;
