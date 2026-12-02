-- =====================================================================
-- Malawi News App: PostgreSQL / Supabase schema (3NF)
--
-- Flow:  feeds -> collector -> ingest_article() -> articles
--        Flutter -> get_articles() (source / type / category / day / search)
--
-- Run the whole file once in the Supabase SQL editor. Sections 1-4 and 6
-- create tables and policies (one-time). Sections 5 (functions) and 7 (seed
-- data) are safe to re-run later.
-- The collector (Edge Function) must use the service_role key. That key must
-- never be put in the Flutter app: Flutter uses only the anon key.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Lookup tables
-- ---------------------------------------------------------------------

create type feed_format as enum ('rss', 'json');

create table source_types (
                              id    smallint generated always as identity primary key,
                              code  text not null unique,            -- 'broadcaster', 'newspaper', 'online'
                              name  text not null
);

create table categories (
                            id         smallint generated always as identity primary key,
                            slug       text not null unique,       -- 'sports'
                            name       text not null,              -- 'Sports'
                            sort_order smallint not null default 0
);

-- Publisher category labels -> our category ("sport", "football" => sports).
-- Do NOT add junk labels such as 'featured' or 'root'.
create table category_aliases (
                                  id          int generated always as identity primary key,
                                  category_id smallint not null references categories(id) on delete cascade,
                                  alias       text not null unique check (alias = lower(alias))
);

-- Keyword fallback when a feed has no useful category. Matched as whole words.
create table category_keywords (
                                   id          int generated always as identity primary key,
                                   category_id smallint not null references categories(id) on delete cascade,
                                   keyword     text not null check (keyword = lower(keyword)),
                                   weight      smallint not null default 1,
                                   unique (category_id, keyword)
);

-- ---------------------------------------------------------------------
-- 2. Publishers and their feeds
-- ---------------------------------------------------------------------

create table sources (
                         id             int generated always as identity primary key,
                         slug           text not null unique,   -- 'mbc'
                         name           text not null,          -- 'MBC'
                         source_type_id smallint not null references source_types(id),
                         website_url    text,
                         logo_url       text,
                         country_code   char(2) not null default 'MW',
                         is_active      boolean not null default true,
                         created_at     timestamptz not null default now()
);

-- One source can have many feeds (main feed, sports feed, JSON API ...).
create table feeds (
                       id                     int generated always as identity primary key,
                       source_id              int not null references sources(id) on delete cascade,
                       url                    text not null unique,
                       format                 feed_format not null default 'rss',
                       default_category_id    smallint references categories(id), -- set for category feeds
                       fetch_interval_minutes smallint not null default 30 check (fetch_interval_minutes >= 5),
                       etag                   text,           -- for conditional GET (saves data)
                       last_modified          text,
                       last_fetched_at        timestamptz,
                       last_success_at        timestamptz,
                       consecutive_failures   int not null default 0,
                       is_active              boolean not null default true
);
create index idx_feeds_source on feeds(source_id);

-- One row per fetch attempt (debugging dead feeds).
create table fetch_logs (
                            id          bigint generated always as identity primary key,
                            feed_id     int not null references feeds(id) on delete cascade,
                            started_at  timestamptz not null default now(),
                            finished_at timestamptz,
                            http_status int,
                            items_found int,
                            items_new   int,
                            error       text
);
create index idx_fetch_logs_feed on fetch_logs(feed_id, started_at desc);

-- ---------------------------------------------------------------------
-- 3. Articles and what hangs off them
-- ---------------------------------------------------------------------

create table authors (
                         id        bigint generated always as identity primary key,
                         source_id int not null references sources(id) on delete cascade,
                         name      text not null,
                         unique (source_id, name)
);

create table tags (
                      id   bigint generated always as identity primary key,
                      slug text not null unique,             -- lowercase form
                      name text not null                     -- as the publisher wrote it
);

create table articles (
                          id           bigint generated always as identity primary key,
                          source_id    int      not null references sources(id)    on delete cascade,
                          category_id  smallint not null references categories(id),
                          author_id    bigint   references authors(id) on delete set null,
                          url          text     not null check (url ~* '^https?://[^/[:space:]]+'), -- normalised link
  url_hash     text     not null unique, -- md5(url): the dedupe key
  title        text     not null,
  summary      text,
  image_url    text,
  published_at timestamptz not null,     -- always UTC
  published_at_estimated boolean not null default false, -- true: feed gave no date, collection time used
  first_seen_at timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  search_vector tsvector generated always as (
    to_tsvector('simple', coalesce(title, '') || ' ' || coalesce(summary, ''))
  ) stored
);

create index idx_articles_pub        on articles (published_at desc, id desc);
create index idx_articles_src_pub    on articles (source_id,   published_at desc, id desc);
create index idx_articles_cat_pub    on articles (category_id, published_at desc, id desc);
create index idx_articles_search     on articles using gin (search_vector);

-- Which feeds surfaced which article (many-to-many).
create table article_feeds (
                               article_id    bigint not null references articles(id) on delete cascade,
                               feed_id       int    not null references feeds(id)    on delete cascade,
                               first_seen_at timestamptz not null default now(),
                               primary key (article_id, feed_id)
);
create index idx_article_feeds_feed on article_feeds(feed_id);

create table article_tags (
                              article_id bigint not null references articles(id) on delete cascade,
                              tag_id     bigint not null references tags(id)     on delete cascade,
                              primary key (article_id, tag_id)
);
create index idx_article_tags_tag on article_tags(tag_id);

-- ---------------------------------------------------------------------
-- 4. App users (Supabase auth)
-- ---------------------------------------------------------------------

create table user_followed_sources (
                                       user_id    uuid not null references auth.users(id) on delete cascade,
                                       source_id  int  not null references sources(id)    on delete cascade,
                                       created_at timestamptz not null default now(),
                                       primary key (user_id, source_id)
);

create table bookmarks (
                           user_id    uuid   not null references auth.users(id) on delete cascade,
                           article_id bigint not null references articles(id)   on delete cascade,
                           created_at timestamptz not null default now(),
                           primary key (user_id, article_id)
);
create index idx_bookmarks_user on bookmarks(user_id, created_at desc);

-- ---------------------------------------------------------------------
-- 5. Functions
-- ---------------------------------------------------------------------

-- Strip fragment, tracking params and trailing slash so one story = one URL.
create or replace function normalize_url(u text) returns text
language sql immutable as $$
select regexp_replace(
               regexp_replace(
                       regexp_replace(
                               regexp_replace(
                                       regexp_replace(trim(u), '#.*$', ''),
                                       '([?&])(utm_[A-Za-z_]+|fbclid|gclid)=[^&]*', '\1', 'g'),
                               '&{2,}', '&', 'g'),
                       '\?&', '?'),
               '[?&/]+$', '')
           $$;

-- Collector calls this once per feed item. Handles author, category,
-- tags, feed link and dedupe in one transaction.
-- p_published_at may be null: the article is then stored with the current
-- time and flagged published_at_estimated (corrected if a later fetch has a date).
-- Invalid URLs or titles raise an exception. The collector should validate
-- first and skip bad items; this is the backstop.
create or replace function ingest_article(
  p_feed_id      int,
  p_url          text,
  p_title        text,
  p_summary      text,
  p_image_url    text,
  p_published_at timestamptz,
  p_author       text   default null,
  p_tags         text[] default '{}'
) returns table (out_article_id bigint, out_is_new boolean)
language plpgsql as $$
declare
v_source_id   int;
  v_default_cat smallint;
  v_cat         smallint;
  v_author      bigint;
  v_url         text := normalize_url(p_url);
  v_hash        text := md5(normalize_url(p_url));
  v_id          bigint;
  v_new         boolean := false;
  v_tags        text[] := coalesce(p_tags, '{}');
  v_pub         timestamptz := coalesce(p_published_at, now());
  v_est         boolean := p_published_at is null;
begin
select f.source_id, f.default_category_id
into v_source_id, v_default_cat
from feeds f where f.id = p_feed_id;
if not found then
    raise exception 'unknown feed %', p_feed_id;
end if;

  if p_url is null or v_url !~* '^https?://[^/[:space:]]+' then
    raise exception 'invalid article url: %', coalesce(p_url, '<null>');
end if;
  if nullif(trim(p_title), '') is null then
    raise exception 'empty title for %', v_url;
end if;

  -- author (per source)
  if nullif(trim(p_author), '') is not null then
    insert into authors (source_id, name)
    values (v_source_id, trim(p_author))
    on conflict (source_id, name) do update set name = excluded.name
                                              returning id into v_author;
end if;

  -- category: feed default -> publisher tag alias -> keyword score -> uncategorised
  v_cat := v_default_cat;

  if v_cat is null then
select ca.category_id into v_cat
from category_aliases ca
where ca.alias in (select lower(trim(t)) from unnest(v_tags) t)
order by ca.id
    limit 1;
end if;

  if v_cat is null then
select ck.category_id into v_cat
from category_keywords ck
where lower(coalesce(p_title, '') || ' ' || coalesce(p_summary, ''))
    ~ ('\m' || ck.keyword || '\M')
group by ck.category_id
order by sum(ck.weight) desc
    limit 1;
end if;

  if v_cat is null then
select c.id into v_cat from categories c where c.slug = 'uncategorised';
end if;

  -- article (dedupe on url_hash; keeps first category and published_at)
insert into articles (source_id, category_id, author_id, url, url_hash,
                      title, summary, image_url, published_at,
                      published_at_estimated)
values (v_source_id, v_cat, v_author, v_url, v_hash,
        trim(p_title), nullif(trim(p_summary), ''), p_image_url, v_pub, v_est)
    on conflict (url_hash) do update
                                  set title      = excluded.title,
                                  summary    = coalesce(excluded.summary, articles.summary),
                                  image_url  = coalesce(excluded.image_url, articles.image_url),
                                  published_at = case when articles.published_at_estimated
                                  and not excluded.published_at_estimated
                                  then excluded.published_at
                                  else articles.published_at end,
         published_at_estimated = articles.published_at_estimated
                                  and excluded.published_at_estimated,
         updated_at = now()
   where articles.title     is distinct from excluded.title
      or articles.summary   is distinct from coalesce(excluded.summary, articles.summary)
      or articles.image_url is distinct from coalesce(excluded.image_url, articles.image_url)
      or (articles.published_at_estimated and not excluded.published_at_estimated)
  returning id, (xmax = 0) into v_id, v_new;

  if v_id is null then   -- row existed and nothing changed
select a.id into v_id from articles a where a.url_hash = v_hash;
v_new := false;
end if;

insert into article_feeds (article_id, feed_id)
values (v_id, p_feed_id)
    on conflict do nothing;

-- tags
insert into tags (slug, name)
select distinct on (lower(trim(x))) lower(trim(x)), trim(x)
from unnest(v_tags) x
where nullif(trim(x), '') is not null
order by lower(trim(x))
on conflict (slug) do nothing;

insert into article_tags (article_id, tag_id)
select v_id, t.id
from tags t
where t.slug in (select lower(trim(x)) from unnest(v_tags) x)
    on conflict do nothing;

return query select v_id, v_new;
end;
$$;

-- The one query the Flutter app needs. Every argument is optional.
--   source        : p_source_ids = {1}           (only MBC)
--   source type   : p_source_type = 'broadcaster'
--   category      : p_category = 'sports'
--   specific date : p_day = '2026-11-21'         (Malawi local day, UTC+2)
--   search        : p_query = 'fuel pri'   (every word is a prefix match; all words must match)
--   next page     : p_before_published + p_before_id from the last row SHOWN
--                   (both are required together; the function raises if only one is given)
-- Tip: ask for page size + 1 rows. If the extra row comes back there is another
-- page: show only the first page-size rows and use the last shown row as the cursor.
-- Results are capped at 50 rows per call, far below Supabase's 1000-row API limit.
drop function if exists get_articles(int[], text, text, date, text, timestamptz, bigint, int);
create or replace function get_articles(
  p_source_ids       int[]       default null,
  p_source_type      text        default null,
  p_category         text        default null,
  p_day              date        default null,
  p_query            text        default null,
  p_before_published timestamptz default null,
  p_before_id        bigint      default null,
  p_limit            int         default 20
) returns table (
  article_id   bigint,
  source_id    int,
  source_slug  text,
  source_name  text,
  source_type  text,
  category     text,
  title        text,
  summary      text,
  image_url    text,
  url          text,
  author       text,
  published_at timestamptz,
  published_at_estimated boolean
)
language plpgsql stable
set plan_cache_mode = force_custom_plan   -- keeps index use with the optional filters
as $$
declare
v_tsq tsquery;
begin
  if (p_before_published is null) <> (p_before_id is null) then
    raise exception 'p_before_published and p_before_id must be supplied together';
end if;

  -- Search: each typed word is a prefix match ("parliam" finds Parliament) and
  -- all words must match. Non-alphanumerics are stripped, so user input can
  -- never break the tsquery syntax. Served by the GIN index.
  if nullif(trim(p_query), '') is not null then
select to_tsquery('simple', string_agg(w || ':*', ' & '))
into v_tsq
from regexp_split_to_table(
             regexp_replace(lower(trim(p_query)), '[^[:alnum:]]+', ' ', 'g'), ' ') w
where w <> '';
end if;

return query
select a.id, s.id, s.slug, s.name, st.code, c.slug,
       a.title, a.summary, a.image_url, a.url, au.name, a.published_at,
       a.published_at_estimated
from articles a
         join sources s       on s.id  = a.source_id
         join source_types st on st.id = s.source_type_id
         join categories c    on c.id  = a.category_id
         left join authors au on au.id = a.author_id
where s.is_active
  and (p_source_ids  is null or a.source_id = any (p_source_ids))
  and (p_source_type is null or st.code = p_source_type)
  and (p_category    is null or c.slug = p_category)
  and (p_day is null or (
    a.published_at >= (p_day::timestamp       at time zone 'Africa/Blantyre')
        and a.published_at <  ((p_day + 1)::timestamp at time zone 'Africa/Blantyre')))
     and (nullif(trim(p_query), '') is null
          or (v_tsq is not null and a.search_vector @@ v_tsq))
     and (p_before_published is null
          or (a.published_at, a.id) <
             (p_before_published, p_before_id))
order by a.published_at desc, a.id desc
    limit least(greatest(coalesce(p_limit, 20), 1), 50);
end;
$$;

-- The oldest and newest stored dates (to limit the date picker).
create or replace function article_date_range()
returns table (oldest timestamptz, newest timestamptz)
language sql stable as $$
select min(published_at), max(published_at) from articles;
$$;

-- Only the collector (service_role) may write articles.
revoke execute on function ingest_article(int, text, text, text, text, timestamptz, text, text[])
    from public, anon, authenticated;
grant execute on function ingest_article(int, text, text, text, text, timestamptz, text, text[])
  to service_role;

-- The app (anon key) may only read.
grant execute on function get_articles(int[], text, text, date, text, timestamptz, bigint, int)
  to anon, authenticated;
grant execute on function article_date_range() to anon, authenticated;

-- ---------------------------------------------------------------------
-- 6. Row level security
-- ---------------------------------------------------------------------
-- Public read for content. Feeds, logs, aliases, keywords and article_feeds
-- have RLS on and no policy, so only service_role can touch them.

alter table source_types          enable row level security;
alter table categories            enable row level security;
alter table sources               enable row level security;
alter table authors               enable row level security;
alter table tags                  enable row level security;
alter table articles              enable row level security;
alter table article_tags          enable row level security;
alter table feeds                 enable row level security;
alter table fetch_logs            enable row level security;
alter table category_aliases      enable row level security;
alter table category_keywords     enable row level security;
alter table article_feeds         enable row level security;
alter table user_followed_sources enable row level security;
alter table bookmarks             enable row level security;

create policy "public read" on source_types for select using (true);
create policy "public read" on categories   for select using (true);
create policy "public read" on sources      for select using (true);
create policy "public read" on authors      for select using (true);
create policy "public read" on tags         for select using (true);
create policy "public read" on articles     for select using (true);
create policy "public read" on article_tags for select using (true);

create policy "own rows" on user_followed_sources
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own rows" on bookmarks
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ---------------------------------------------------------------------
-- 7. Seed data
-- ---------------------------------------------------------------------

-- ---------------------------------------------------------------------
-- 7. Seed data (all 6 verified working feeds + Culture category)
-- ---------------------------------------------------------------------

insert into source_types (code, name) values
  ('broadcaster', 'Broadcaster'),
  ('newspaper',   'Newspaper'),
  ('online',      'Online news')
on conflict (code) do nothing;

insert into categories (slug, name, sort_order) values
  ('national',      'National',      1),
  ('politics',      'Politics',      2),
  ('business',      'Business',      3),
  ('sports',        'Sports',        4),
  ('entertainment', 'Entertainment', 5),
  ('culture',       'Culture',       6),
  ('technology',    'Technology',    7),
  ('international', 'International', 8),
  ('uncategorised', 'Uncategorised', 9)
on conflict (slug) do update
set name       = excluded.name,
    sort_order = excluded.sort_order;

insert into category_aliases (category_id, alias)
select c.id, a.alias
from (values
  ('national','national'), ('national','local'),
  ('politics','politics'), ('politics','political'),
  ('business','business'), ('business','economy'), ('business','finance'),
  ('sports','sport'), ('sports','sports'), ('sports','football'),
  ('entertainment','entertainment'), ('entertainment','showbiz'), ('entertainment','music'),
  ('culture','culture'), ('culture','cultural'), ('culture','arts'),
  ('culture','tradition'), ('culture','heritage'), ('culture','lifestyle'),
  ('technology','technology'), ('technology','tech'),
  ('international','world'), ('international','international'), ('international','africa')
) as a(slug, alias)
join categories c on c.slug = a.slug
on conflict (alias) do nothing;

insert into category_keywords (category_id, keyword, weight)
select c.id, k.keyword, k.weight
from (values
  ('business','kwacha',2), ('business','mse',2), ('business','inflation',2),
  ('business','forex',2), ('business','budget',1),
  ('sports','flames',2), ('sports','fam',2), ('sports','match',1),
  ('sports','goal',1), ('sports','coach',1),
  ('politics','parliament',2), ('politics','mcp',2), ('politics','dpp',2),
  ('politics','minister',1), ('politics','president',1), ('politics','mec',2),
  ('entertainment','album',2), ('entertainment','artist',1), ('entertainment','movie',2),
  ('culture','culture',2), ('culture','tradition',2), ('culture','heritage',2),
  ('culture','festival',2), ('culture','chieftaincy',2), ('culture','museum',2),
  ('technology','app',1), ('technology','internet',1), ('technology','software',2)
) as k(slug, keyword, weight)
join categories c on c.slug = k.slug
on conflict (category_id, keyword) do nothing;

-- All 6 verified sources
insert into sources (slug, name, source_type_id, website_url)
select s.slug, s.name, st.id, s.url
from (values
  ('zodiak',       'Zodiak',       'broadcaster', 'https://zodiakmalawi.com'),
  ('nation',       'The Nation',   'newspaper',   'https://mwnation.com'),
  ('times-360',    'Times 360',    'newspaper',   'https://times.mw'),
  ('nyasa-times',  'Nyasa Times',  'online',      'https://www.nyasatimes.com'),
  ('malawi-voice', 'Malawi Voice', 'online',      'https://www.malawivoice.com'),
  ('malawi24',     'Malawi24',     'online',      'https://malawi24.com')
) as s(slug, name, type_code, url)
join source_types st on st.code = s.type_code
on conflict (slug) do nothing;

-- All 6 verified working RSS feeds
insert into feeds (source_id, url, format)
select s.id, f.url, 'rss'::feed_format
from (values
  ('zodiak',       'https://zodiakmalawi.com/index.php?option=com_content&view=featured&format=feed&type=rss'),
  ('nyasa-times',  'https://www.nyasatimes.com/feed/'),
  ('nation',       'https://mwnation.com/feed/'),
  ('times-360',    'https://times.mw/feed/'),
  ('malawi-voice', 'https://www.malawivoice.com/feed/'),
  ('malawi24',     'https://malawi24.com/feed/')
) as f(slug, url)
join sources s on s.slug = f.slug
on conflict (url) do nothing;

-- ------------------------------------------------------------
-- 0. User profile table (optional public data for each auth user)
-- ------------------------------------------------------------

create table user_profiles (
                               user_id      uuid    primary key references auth.users(id) on delete cascade,
                               display_name text,                         -- e.g. "John Doe"
                               avatar_url   text,                         -- URL of avatar image
                               created_at   timestamptz not null default now(),
                               updated_at   timestamptz not null default now()
);

-- ------------------------------------------------------------
-- 0a. Helper trigger function to keep `updated_at` in sync
-- ------------------------------------------------------------
create or replace function set_user_profile_updated_at()
returns trigger
language plpgsql
as $$
begin
    NEW.updated_at := now();
return NEW;
end;
$$;

-- ------------------------------------------------------------
-- 0b. Trigger that fires before every UPDATE
-- ------------------------------------------------------------
create trigger trg_user_profile_updated_at
    before update on user_profiles
    for each row
    execute function set_user_profile_updated_at();

-- ------------------------------------------------------------
-- 1. Enable Row‑Level Security and expose the table to the app
-- ------------------------------------------------------------
alter table user_profiles enable row level security;

-- Public read – any signed‑in user may read any public profile
create policy "public read"
    on user_profiles
    for select
                   using (true);

-- Users may insert / update / delete *their own* profile only
create policy "own rows"
    on user_profiles
    for all
    using (auth.uid() = user_id)
    with check (auth.uid() = user_id);

grant select, insert, update, delete on user_profiles to anon, authenticated;

-- ------------------------------------------------------------
-- 2. (Optional) make profile data available in existing queries
-- ------------------------------------------------------------
/*
-- Example: extend `get_articles` to also return the bookmark‑owner’s display name
-- Uncomment & adapt if you want the UI to show that name next to a bookmark.

alter function get_articles(...)
  returns table (..., bookmark_by text)
as $$
    ...
    left join user_profiles up on up.user_id = auth.uid()
    ...
    select ..., up.display_name as bookmark_by
$$ language plpgsql stable;
*/

-- ------------------------------------------------------------
-- 3. No changes required for existing `bookmarks` & `user_followed_sources`
-- ------------------------------------------------------------
-- Their RLS policies already restrict rows to `user_id = auth.uid()`,
-- so they continue to work unchanged.

