-- Party YouTube channels shown in the app's Videos section. The app reads
-- this list and loads each channel's latest videos from YouTube's public
-- feed. Everyone (signed in or not) can read active channels; rows are
-- added by migration for now.

create table public.youtube_channels (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  name_ml text not null default '',
  -- YouTube channel id, e.g. UC0r6rOR7ZjSY8ATlwrnaETw
  channel_id text not null unique
    check (channel_id ~ '^UC[A-Za-z0-9_-]{22}$'),
  -- Handle without the @, used for the "Open channel" link.
  handle text not null default '',
  sort_order int not null default 100,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

alter table public.youtube_channels enable row level security;

create policy "Anyone sees active channels" on public.youtube_channels
  for select to anon, authenticated using (is_active);

grant select on public.youtube_channels to anon, authenticated;

insert into public.youtube_channels (name, name_ml, channel_id, handle, sort_order)
values ('CPIM Keralam', 'സി.പി.ഐ(എം) കേരളം', 'UC0r6rOR7ZjSY8ATlwrnaETw', 'CPIMKeralam', 10);
