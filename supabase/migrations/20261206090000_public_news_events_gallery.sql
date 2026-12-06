-- Public content for visitors: news, programmes open to the public, and
-- the photo gallery. Anyone (logged in or not) can read what is published;
-- the secretary of a committee posts, edits and removes their committee's
-- items. Malayalam versions are optional: the app falls back to English.
--
-- image_path is either a path in the public "public-media" bucket
-- ('<unit id>/<file>') or, for the demo rows, a photo bundled with the app
-- ('assets/images/...').

create type public.news_category as enum ('kerala', 'national', 'statement');

-- ------------------------------------------------------------------- news

create table public.news_posts (
  id uuid primary key default gen_random_uuid(),
  -- The committee that posted it. Null only for links to national updates.
  unit_id text references public.units (id) on delete restrict,
  category public.news_category not null default 'kerala',
  tag text not null default 'Party News',
  title text not null check (length(trim(title)) > 0),
  title_ml text not null default '',
  body text not null default '',
  body_ml text not null default '',
  image_path text,
  -- Set for stories that live on another site (cpim.org): the app opens it.
  link_url text check (link_url is null or link_url ~ '^https://'),
  published_at timestamptz not null default now(),
  is_published boolean not null default true,
  created_by uuid references public.members (id) on delete set null,
  is_demo boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index news_posts_feed_idx on public.news_posts (published_at desc) where is_published;
create index news_posts_unit_id_idx on public.news_posts (unit_id);
create index news_posts_created_by_idx on public.news_posts (created_by);

-- ------------------------------------------------------------ programmes

create table public.public_events (
  id uuid primary key default gen_random_uuid(),
  unit_id text not null references public.units (id) on delete restrict,
  title text not null check (length(trim(title)) > 0),
  title_ml text not null default '',
  about text not null default '',
  about_ml text not null default '',
  venue text not null default '',
  venue_ml text not null default '',
  starts_at timestamptz not null,
  ends_at timestamptz check (ends_at is null or ends_at >= starts_at),
  image_path text,
  is_published boolean not null default true,
  created_by uuid references public.members (id) on delete set null,
  is_demo boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index public_events_upcoming_idx on public.public_events (starts_at) where is_published;
create index public_events_unit_id_idx on public.public_events (unit_id);
create index public_events_created_by_idx on public.public_events (created_by);

-- --------------------------------------------------------------- gallery

create table public.gallery_photos (
  id uuid primary key default gen_random_uuid(),
  unit_id text references public.units (id) on delete restrict,
  image_path text not null,
  caption text not null default '',
  caption_ml text not null default '',
  published_at timestamptz not null default now(),
  is_published boolean not null default true,
  created_by uuid references public.members (id) on delete set null,
  is_demo boolean not null default false,
  created_at timestamptz not null default now()
);
create index gallery_photos_feed_idx on public.gallery_photos (published_at desc) where is_published;
create index gallery_photos_unit_id_idx on public.gallery_photos (unit_id);
create index gallery_photos_created_by_idx on public.gallery_photos (created_by);

create trigger news_posts_touch
  before update on public.news_posts
  for each row execute function private.touch_updated_at();
create trigger public_events_touch
  before update on public.public_events
  for each row execute function private.touch_updated_at();

-- --------------------------------------------------- row level security

alter table public.news_posts enable row level security;
alter table public.public_events enable row level security;
alter table public.gallery_photos enable row level security;

-- Reading: published items for everyone; a secretary also sees their own
-- committee's hidden items.
create policy "Anyone reads published news" on public.news_posts
  for select to anon, authenticated
  using (is_published or unit_id = any ((select private.my_secretary_unit_ids())::text[]));
create policy "Anyone reads published programmes" on public.public_events
  for select to anon, authenticated
  using (is_published or unit_id = any ((select private.my_secretary_unit_ids())::text[]));
create policy "Anyone reads published photos" on public.gallery_photos
  for select to anon, authenticated
  using (is_published or unit_id = any ((select private.my_secretary_unit_ids())::text[]));

-- Writing: the secretary of the committee the item belongs to.
create policy "Secretaries post news" on public.news_posts
  for insert to authenticated
  with check (unit_id = any ((select private.my_secretary_unit_ids())::text[]) and not is_demo);
create policy "Secretaries edit their news" on public.news_posts
  for update to authenticated
  using (unit_id = any ((select private.my_secretary_unit_ids())::text[]))
  with check (unit_id = any ((select private.my_secretary_unit_ids())::text[]));
create policy "Secretaries remove their news" on public.news_posts
  for delete to authenticated
  using (unit_id = any ((select private.my_secretary_unit_ids())::text[]));

create policy "Secretaries add programmes" on public.public_events
  for insert to authenticated
  with check (unit_id = any ((select private.my_secretary_unit_ids())::text[]) and not is_demo);
create policy "Secretaries edit their programmes" on public.public_events
  for update to authenticated
  using (unit_id = any ((select private.my_secretary_unit_ids())::text[]))
  with check (unit_id = any ((select private.my_secretary_unit_ids())::text[]));
create policy "Secretaries remove their programmes" on public.public_events
  for delete to authenticated
  using (unit_id = any ((select private.my_secretary_unit_ids())::text[]));

create policy "Secretaries add photos" on public.gallery_photos
  for insert to authenticated
  with check (unit_id = any ((select private.my_secretary_unit_ids())::text[]) and not is_demo);
create policy "Secretaries edit their photos" on public.gallery_photos
  for update to authenticated
  using (unit_id = any ((select private.my_secretary_unit_ids())::text[]))
  with check (unit_id = any ((select private.my_secretary_unit_ids())::text[]));
create policy "Secretaries remove their photos" on public.gallery_photos
  for delete to authenticated
  using (unit_id = any ((select private.my_secretary_unit_ids())::text[]));

grant usage on type public.news_category to anon, authenticated;
grant select on public.news_posts, public.public_events, public.gallery_photos to anon;
grant select, insert, update, delete
  on public.news_posts, public.public_events, public.gallery_photos to authenticated;

-- ---------------------------------------------------------------- photos
-- Public bucket: photos load by URL with no login. No select policy, so
-- nobody can list the bucket; secretaries upload under their unit's folder.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('public-media', 'public-media', true, 5242880,
        array['image/jpeg', 'image/png', 'image/webp', 'image/heic'])
on conflict (id) do nothing;

create policy "Secretaries upload public photos" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'public-media'
    and (storage.foldername(name))[1] = any ((select private.my_secretary_unit_ids())::text[])
  );
create policy "Secretaries remove public photos" on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'public-media'
    and (storage.foldername(name))[1] = any ((select private.my_secretary_unit_ids())::text[])
  );

-- ------------------------------------------------------------- demo data
-- What the app showed as samples, now in the database.

insert into public.news_posts
  (unit_id, category, tag, title, title_ml, body, body_ml, image_path, link_url, published_at, is_demo)
values
  ('state', 'kerala', 'Party News',
   'People’s welfare remains our commitment: CPI(M)',
   'ജനക്ഷേമം തന്നെയാണ് ഞങ്ങളുടെ പ്രതിബദ്ധത: സി.പി.ഐ(എം)',
   E'The State Committee reaffirmed that welfare pensions, public health and public education will remain at the centre of its work.\n\nBranches across Kerala will hold house visits over the coming weeks to hear from people directly and take up local problems.',
   E'ക്ഷേമ പെൻഷനുകളും പൊതുജനാരോഗ്യവും പൊതുവിദ്യാഭ്യാസവും പ്രവർത്തനങ്ങളുടെ കേന്ദ്രത്തിൽ തുടരുമെന്ന് സംസ്ഥാന കമ്മിറ്റി ആവർത്തിച്ചു.\n\nജനങ്ങളിൽ നിന്ന് നേരിട്ട് കേൾക്കാനും പ്രാദേശിക പ്രശ്നങ്ങൾ ഏറ്റെടുക്കാനും വരും ആഴ്ചകളിൽ കേരളമാകെ ബ്രാഞ്ചുകൾ ഗൃഹസന്ദർശനം നടത്തും.',
   'assets/images/news_cm_speaker.jpg', null, now() - interval '1 day', true),
  ('state', 'kerala', 'State Committee',
   'Public outreach campaign expands across all 14 districts',
   'ജനസമ്പർക്ക പ്രചാരണം 14 ജില്ലകളിലേക്കും വ്യാപിക്കുന്നു',
   E'The public outreach campaign that began in three districts now covers all 14.\n\nDistrict committees will hold open meetings, and volunteers can sign up through the Join tab in this app.',
   E'മൂന്ന് ജില്ലകളിൽ തുടങ്ങിയ ജനസമ്പർക്ക പ്രചാരണം ഇപ്പോൾ 14 ജില്ലകളിലും നടക്കുന്നു.\n\nജില്ലാ കമ്മിറ്റികൾ തുറന്ന യോഗങ്ങൾ നടത്തും. സന്നദ്ധപ്രവർത്തകർക്ക് ഈ ആപ്പിലെ ചേരുക ടാബിലൂടെ പേര് നൽകാം.',
   'assets/images/leaders_rally.jpg', null, now() - interval '3 days', true),
  ('state', 'statement', 'Statement',
   'Strengthening local self-governance and cooperative sector',
   'തദ്ദേശ സ്വയംഭരണവും സഹകരണ മേഖലയും ശക്തിപ്പെടുത്തുന്നു',
   E'The party called for more resources and powers for local bodies and for protecting the cooperative sector, which serves millions of families in Kerala.',
   E'തദ്ദേശ സ്ഥാപനങ്ങൾക്ക് കൂടുതൽ വിഭവങ്ങളും അധികാരവും നൽകണമെന്നും കേരളത്തിലെ ലക്ഷക്കണക്കിന് കുടുംബങ്ങൾക്ക് സേവനം നൽകുന്ന സഹകരണ മേഖലയെ സംരക്ഷിക്കണമെന്നും പാർട്ടി ആവശ്യപ്പെട്ടു.',
   'assets/images/grassroots_flag.jpg', null, now() - interval '5 days', true),
  (null, 'national', 'Central Committee',
   'Central Committee Meeting 16 – 18 Jan 2026',
   'കേന്ദ്ര കമ്മിറ്റി യോഗം, 2026 ജനുവരി 16 – 18', '', '', null,
   'https://cpim.org/central-committee-meeting-16-18-jan-2026/', now() - interval '6 days', true),
  (null, 'national', 'National',
   'CPI(M) begins massive 50,000-strong march from Charoti to Palghar in Maharashtra',
   'മഹാരാഷ്ട്രയിൽ ചാരോട്ടി മുതൽ പാൽഘർ വരെ 50,000 പേരുടെ ബഹുജന മാർച്ചിന് സി.പി.ഐ(എം) തുടക്കമിട്ടു', '', '', null,
   'https://cpim.org/cpim-begins-massive-50000-strong-march-from-charoti-to-palghar-in-maharashtra/', now() - interval '7 days', true),
  (null, 'statement', 'Solidarity',
   'Left parties observe June 17 as National Day of Solidarity with Palestine',
   'ജൂൺ 17 പലസ്തീൻ ഐക്യദാർഢ്യ ദേശീയ ദിനമായി ഇടതുപാർട്ടികൾ ആചരിച്ചു', '', '', null,
   'https://cpim.org/left-parties-observe-june-17-as-national-day-of-solidarity-with-palestine/', now() - interval '8 days', true),
  ('d-kollam', 'kerala', 'Kollam',
   'Thousands voice opposition to the implementation of the Citizenship Amendment Act in Kollam',
   'പൗരത്വ ഭേദഗതി നിയമം നടപ്പാക്കുന്നതിനെതിരെ കൊല്ലത്ത് ആയിരങ്ങളുടെ പ്രതിഷേധം', '', '', null,
   'https://cpim.org/thousands-voice-opposition-to-the-implementation-of-the-draconian-citizenship-amendment-act-in-kollam/', now() - interval '9 days', true);

insert into public.public_events
  (unit_id, title, title_ml, about, about_ml, venue, venue_ml, starts_at, is_demo)
values
  ('d-ernakulam', 'Public meeting on local development', 'പ്രാദേശിക വികസനത്തെക്കുറിച്ച് പൊതുയോഗം',
   'An open meeting on local body development plans. Everyone is welcome to attend and raise questions.',
   'തദ്ദേശ സ്ഥാപനങ്ങളുടെ വികസന പദ്ധതികളെക്കുറിച്ചുള്ള തുറന്ന യോഗം. എല്ലാവർക്കും പങ്കെടുക്കാം, ചോദ്യങ്ങൾ ഉന്നയിക്കാം.',
   'Town Hall, Ernakulam', 'ടൗൺ ഹാൾ, എറണാകുളം',
   (date_trunc('day', now() at time zone 'Asia/Kolkata') + interval '2 days 17 hours') at time zone 'Asia/Kolkata', true),
  ('d-ernakulam-kochi-fort-kochi', 'Blood donation camp', 'രക്തദാന ക്യാമ്പ്',
   'Voluntary blood donation camp with the district blood bank. Donors should be 18 or older and in good health.',
   'ജില്ലാ ബ്ലഡ് ബാങ്കുമായി ചേർന്ന് സന്നദ്ധ രക്തദാന ക്യാമ്പ്. ദാതാക്കൾക്ക് 18 വയസ്സ് പൂർത്തിയായിരിക്കണം, നല്ല ആരോഗ്യവും വേണം.',
   'Community hall, Fort Kochi', 'കമ്മ്യൂണിറ്റി ഹാൾ, ഫോർട്ട് കൊച്ചി',
   (date_trunc('day', now() at time zone 'Asia/Kolkata') + interval '6 days 9 hours 30 minutes') at time zone 'Asia/Kolkata', true),
  ('d-ernakulam-kochi', 'Study class: The Constitution of India', 'പഠന ക്ലാസ്: ഇന്ത്യൻ ഭരണഘടന',
   'An introductory study class on the Constitution of India, open to students and the public.',
   'ഇന്ത്യൻ ഭരണഘടനയെക്കുറിച്ചുള്ള ആമുഖ പഠന ക്ലാസ്. വിദ്യാർത്ഥികൾക്കും പൊതുജനങ്ങൾക്കും പങ്കെടുക്കാം.',
   'Kochi Area Committee office', 'കൊച്ചി ഏരിയ കമ്മിറ്റി ഓഫീസ്',
   (date_trunc('day', now() at time zone 'Asia/Kolkata') + interval '11 days 16 hours') at time zone 'Asia/Kolkata', true);

insert into public.gallery_photos (unit_id, image_path, caption, caption_ml, published_at, is_demo)
values
  ('state', 'assets/images/Gemini_Generated_Image_vnrhwevnrhwevnrh.png', '', '', now() - interval '1 day', true),
  ('state', 'assets/images/grassroots_flag.jpg', '', '', now() - interval '2 days', true),
  ('state', 'assets/images/leaders_rally.jpg', '', '', now() - interval '3 days', true),
  ('state', 'assets/images/cm_press_meet.jpg', '', '', now() - interval '4 days', true),
  ('state', 'assets/images/cm_portrait.jpg', '', '', now() - interval '5 days', true);
