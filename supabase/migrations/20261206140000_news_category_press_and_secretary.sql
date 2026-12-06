-- Two more news sections, matching cpimkerala.org: the State Committee's
-- press releases and the State Secretary's page.
alter type public.news_category add value if not exists 'press_release';
alter type public.news_category add value if not exists 'secretary';
