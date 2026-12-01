-- İlişkisel çekirdek. Coğrafi kolonlar geography(4326).

-- ---------------------------------------------------------------------------
-- Kimlik ve güven
-- ---------------------------------------------------------------------------

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  username text not null,
  display_name text not null default 'Sürücü',
  bio text,
  avatar_path text,
  home_city text,
  home_point geography (point, 4326),
  experience_level public.experience_level not null default 'beginner',
  role public.app_role not null default 'rider',
  status public.account_status not null default 'active',
  accepts_wingman boolean not null default false,
  location_share_mode public.location_share_mode not null default 'ride_only',
  profile_visibility public.visibility not null default 'public',
  reputation_score numeric(6, 2) not null default 0,
  ride_count integer not null default 0,
  follower_count integer not null default 0,
  following_count integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  constraint profiles_username_len check (char_length(username) between 3 and 30),
  constraint profiles_username_format check (username ~ '^[a-z0-9_]+$')
);

create unique index profiles_username_lower_uidx on public.profiles (lower(username));
create index profiles_home_point_gix on public.profiles using gist (home_point);

create table public.follows (
  follower_id uuid not null references public.profiles (id) on delete cascade,
  followee_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (follower_id, followee_id),
  constraint follows_no_self check (follower_id <> followee_id)
);

create index follows_followee_idx on public.follows (followee_id);

create table public.badges (
  id uuid primary key default gen_random_uuid(),
  slug text unique not null,
  name text not null,
  description text not null,
  criteria text
);

create table public.user_badges (
  user_id uuid not null references public.profiles (id) on delete cascade,
  badge_id uuid not null references public.badges (id) on delete cascade,
  awarded_at timestamptz not null default now(),
  primary key (user_id, badge_id)
);

create table public.user_ratings (
  id uuid primary key default gen_random_uuid(),
  rater_id uuid not null references public.profiles (id) on delete cascade,
  subject_id uuid not null references public.profiles (id) on delete cascade,
  context_type public.rating_context not null,
  context_id uuid not null,
  score smallint not null check (score between 1 and 5),
  comment text,
  created_at timestamptz not null default now(),
  constraint ratings_no_self check (rater_id <> subject_id),
  unique (rater_id, subject_id, context_type, context_id)
);

create table public.devices (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  platform public.device_platform not null,
  push_token text not null,
  last_seen_at timestamptz not null default now(),
  unique (push_token)
);

create index devices_user_idx on public.devices (user_id);

-- ---------------------------------------------------------------------------
-- Garaj
-- ---------------------------------------------------------------------------

create table public.motorcycle_brands (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  slug text not null unique,
  country text
);

create table public.motorcycle_models (
  id uuid primary key default gen_random_uuid(),
  brand_id uuid not null references public.motorcycle_brands (id) on delete cascade,
  name text not null,
  slug text not null,
  category public.bike_category not null default 'other',
  displacement_cc integer,
  year_from smallint,
  year_to smallint,
  unique (brand_id, slug)
);

create table public.garage_bikes (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  model_id uuid references public.motorcycle_models (id) on delete set null,
  custom_name text,
  year smallint,
  color text,
  odometer_km integer check (odometer_km is null or odometer_km >= 0),
  is_primary boolean not null default false,
  visibility public.visibility not null default 'public',
  cover_path text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create index garage_bikes_owner_idx on public.garage_bikes (owner_id) where deleted_at is null;

create table public.bike_modifications (
  id uuid primary key default gen_random_uuid(),
  bike_id uuid not null references public.garage_bikes (id) on delete cascade,
  category text not null,
  title text not null,
  notes text,
  installed_at date
);

-- ---------------------------------------------------------------------------
-- Medya ve RideFeed
-- ---------------------------------------------------------------------------

create table public.media_assets (
  id uuid primary key default gen_random_uuid(),
  uploader_id uuid not null references public.profiles (id) on delete cascade,
  kind public.media_kind not null,
  storage_key text not null unique,
  mime_type text,
  byte_size integer,
  width integer,
  height integer,
  duration_ms integer,
  blurhash text,
  status public.media_status not null default 'pending',
  created_at timestamptz not null default now()
);

create table public.posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles (id) on delete cascade,
  body text,
  visibility public.visibility not null default 'public',
  bike_id uuid references public.garage_bikes (id) on delete set null,
  route_id uuid,
  poi_id uuid,
  capture_point geography (point, 4326),
  place_label text,
  like_count integer not null default 0,
  comment_count integer not null default 0,
  save_count integer not null default 0,
  published_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  deleted_at timestamptz
);

create index posts_author_published_idx on public.posts (author_id, published_at desc)
  where deleted_at is null;
create index posts_capture_gix on public.posts using gist (capture_point)
  where deleted_at is null;

create table public.post_media (
  post_id uuid not null references public.posts (id) on delete cascade,
  media_id uuid not null references public.media_assets (id) on delete cascade,
  sort_order smallint not null default 0,
  primary key (post_id, media_id)
);

create table public.post_equipment_tags (
  post_id uuid not null references public.posts (id) on delete cascade,
  tag text not null,
  primary key (post_id, tag)
);

create table public.post_likes (
  user_id uuid not null references public.profiles (id) on delete cascade,
  post_id uuid not null references public.posts (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, post_id)
);

create table public.post_saves (
  user_id uuid not null references public.profiles (id) on delete cascade,
  post_id uuid not null references public.posts (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, post_id)
);

create table public.post_comments (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts (id) on delete cascade,
  author_id uuid not null references public.profiles (id) on delete cascade,
  parent_id uuid references public.post_comments (id) on delete cascade,
  body text not null,
  created_at timestamptz not null default now(),
  deleted_at timestamptz
);

create index post_comments_post_idx on public.post_comments (post_id, created_at);

-- ---------------------------------------------------------------------------
-- Rota, radar, artçı
-- ---------------------------------------------------------------------------

create table public.routes (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  title text not null,
  description text,
  source public.route_source not null default 'planned',
  path geography (linestring, 4326),
  start_point geography (point, 4326),
  end_point geography (point, 4326),
  distance_m integer,
  elevation_gain_m integer,
  estimated_duration_s integer,
  difficulty public.difficulty not null default 'moderate',
  visibility public.visibility not null default 'public',
  save_count integer not null default 0,
  ride_count integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create index routes_path_gix on public.routes using gist (path) where deleted_at is null;
create index routes_owner_idx on public.routes (owner_id);

alter table public.posts
  add constraint posts_route_fk foreign key (route_id) references public.routes (id) on delete set null;

create table public.route_waypoints (
  id uuid primary key default gen_random_uuid(),
  route_id uuid not null references public.routes (id) on delete cascade,
  seq integer not null,
  point geography (point, 4326) not null,
  label text,
  poi_id uuid,
  unique (route_id, seq)
);

create table public.rides (
  id uuid primary key default gen_random_uuid(),
  lead_id uuid not null references public.profiles (id) on delete cascade,
  route_id uuid references public.routes (id) on delete set null,
  title text,
  status public.ride_status not null default 'planned',
  accepts_wingman boolean not null default false,
  max_participants smallint not null default 8 check (max_participants between 1 and 40),
  planned_start_at timestamptz,
  started_at timestamptz,
  ended_at timestamptz,
  meetup_point geography (point, 4326),
  meetup_label text,
  visibility public.ride_visibility not null default 'public',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index rides_status_idx on public.rides (status, planned_start_at);
create index rides_meetup_gix on public.rides using gist (meetup_point);

create table public.ride_join_requests (
  id uuid primary key default gen_random_uuid(),
  ride_id uuid not null references public.rides (id) on delete cascade,
  requester_id uuid not null references public.profiles (id) on delete cascade,
  message text,
  status public.join_status not null default 'pending',
  created_at timestamptz not null default now(),
  responded_at timestamptz
);

create unique index ride_join_pending_uidx
  on public.ride_join_requests (ride_id, requester_id)
  where status = 'pending';

create table public.ride_participants (
  ride_id uuid not null references public.rides (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  role public.participant_role not null default 'wingman',
  joined_at timestamptz not null default now(),
  left_at timestamptz,
  primary key (ride_id, user_id)
);

create index ride_participants_user_idx on public.ride_participants (user_id)
  where left_at is null;

create table public.rider_presence (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  point geography (point, 4326) not null,
  heading double precision,
  speed_mps double precision,
  accuracy_m double precision,
  ride_id uuid references public.rides (id) on delete set null,
  is_visible boolean not null default false,
  updated_at timestamptz not null default now()
);

create index rider_presence_visible_gix
  on public.rider_presence using gist (point)
  where is_visible;

create table public.ride_track_points (
  id bigint generated always as identity primary key,
  ride_id uuid not null references public.rides (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  point geography (point, 4326) not null,
  recorded_at timestamptz not null default now(),
  seq integer
);

create index ride_track_ride_time_idx
  on public.ride_track_points (ride_id, recorded_at);

comment on table public.ride_track_points is
  'Ham GPS izi. MVP: sürüş bitince 90 gün saklanır; replay için kullanılır.';

-- ---------------------------------------------------------------------------
-- Sohbet
-- ---------------------------------------------------------------------------

create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  kind public.conversation_kind not null,
  ride_id uuid references public.rides (id) on delete cascade,
  listing_id uuid,
  created_by uuid not null references public.profiles (id),
  direct_key text,
  last_message_at timestamptz,
  created_at timestamptz not null default now()
);

create unique index conversations_direct_key_uidx
  on public.conversations (direct_key)
  where kind = 'direct';

create unique index conversations_ride_uidx
  on public.conversations (ride_id)
  where kind = 'ride';

create table public.conversation_members (
  conversation_id uuid not null references public.conversations (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  last_read_at timestamptz,
  muted boolean not null default false,
  joined_at timestamptz not null default now(),
  left_at timestamptz,
  primary key (conversation_id, user_id)
);

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations (id) on delete cascade,
  sender_id uuid references public.profiles (id) on delete set null,
  kind public.message_kind not null default 'text',
  body text,
  media_id uuid references public.media_assets (id) on delete set null,
  location geography (point, 4326),
  created_at timestamptz not null default now(),
  deleted_at timestamptz
);

create index messages_thread_idx on public.messages (conversation_id, created_at);

-- ---------------------------------------------------------------------------
-- Pazar
-- ---------------------------------------------------------------------------

create table public.listing_categories (
  id uuid primary key default gen_random_uuid(),
  parent_id uuid references public.listing_categories (id) on delete cascade,
  slug text not null unique,
  name text not null
);

create table public.listings (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.profiles (id) on delete cascade,
  category_id uuid not null references public.listing_categories (id),
  title text not null,
  body text,
  price_amount numeric(12, 2) not null check (price_amount > 0),
  currency char(3) not null default 'TRY',
  status public.listing_status not null default 'draft',
  condition public.item_condition not null default 'used',
  brand_id uuid references public.motorcycle_brands (id) on delete set null,
  model_id uuid references public.motorcycle_models (id) on delete set null,
  year smallint,
  odometer_km integer,
  location geography (point, 4326),
  city_label text,
  attributes jsonb not null default '{}'::jsonb,
  published_at timestamptz,
  sold_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create index listings_active_location_gix
  on public.listings using gist (location)
  where status = 'active' and deleted_at is null;
create index listings_filter_idx
  on public.listings (category_id, price_amount)
  where status = 'active';
create index listings_title_trgm
  on public.listings using gin (title gin_trgm_ops);

alter table public.conversations
  add constraint conversations_listing_fk
  foreign key (listing_id) references public.listings (id) on delete cascade;

create table public.listing_media (
  listing_id uuid not null references public.listings (id) on delete cascade,
  media_id uuid not null references public.media_assets (id) on delete cascade,
  sort_order smallint not null default 0,
  primary key (listing_id, media_id)
);

-- ---------------------------------------------------------------------------
-- POI
-- ---------------------------------------------------------------------------

create table public.poi_categories (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  name text not null,
  icon_key text
);

create table public.pois (
  id uuid primary key default gen_random_uuid(),
  created_by uuid not null references public.profiles (id),
  category_id uuid not null references public.poi_categories (id),
  name text not null,
  description text,
  location geography (point, 4326) not null,
  address_label text,
  rider_friendly boolean not null default true,
  status public.poi_status not null default 'pending',
  avg_rating numeric(3, 2) not null default 0,
  rating_count integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create index pois_published_gix
  on public.pois using gist (location)
  where status = 'published' and deleted_at is null;

alter table public.posts
  add constraint posts_poi_fk foreign key (poi_id) references public.pois (id) on delete set null;
alter table public.route_waypoints
  add constraint waypoints_poi_fk foreign key (poi_id) references public.pois (id) on delete set null;

create table public.poi_reviews (
  id uuid primary key default gen_random_uuid(),
  poi_id uuid not null references public.pois (id) on delete cascade,
  author_id uuid not null references public.profiles (id) on delete cascade,
  score smallint not null check (score between 1 and 5),
  body text,
  visited_at date,
  created_at timestamptz not null default now(),
  unique (poi_id, author_id)
);

create table public.poi_media (
  poi_id uuid not null references public.pois (id) on delete cascade,
  media_id uuid not null references public.media_assets (id) on delete cascade,
  sort_order smallint not null default 0,
  primary key (poi_id, media_id)
);

create table public.poi_review_media (
  review_id uuid not null references public.poi_reviews (id) on delete cascade,
  media_id uuid not null references public.media_assets (id) on delete cascade,
  sort_order smallint not null default 0,
  primary key (review_id, media_id)
);

-- ---------------------------------------------------------------------------
-- Bildirim
-- ---------------------------------------------------------------------------

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  type public.notification_type not null,
  actor_id uuid references public.profiles (id) on delete set null,
  entity_type text,
  entity_id uuid,
  payload jsonb not null default '{}'::jsonb,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create index notifications_inbox_idx
  on public.notifications (user_id, created_at desc);

-- ---------------------------------------------------------------------------
-- Tetikleyiciler
-- ---------------------------------------------------------------------------

create trigger profiles_updated_at
  before update on public.profiles
  for each row execute function public.set_updated_at();

create trigger garage_bikes_updated_at
  before update on public.garage_bikes
  for each row execute function public.set_updated_at();

create trigger routes_updated_at
  before update on public.routes
  for each row execute function public.set_updated_at();

create trigger rides_updated_at
  before update on public.rides
  for each row execute function public.set_updated_at();

create trigger listings_updated_at
  before update on public.listings
  for each row execute function public.set_updated_at();

create trigger pois_updated_at
  before update on public.pois
  for each row execute function public.set_updated_at();

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  base_name text;
  final_name text;
begin
  base_name := lower(coalesce(new.raw_user_meta_data ->> 'username', 'rider_' || substr(replace(new.id::text, '-', ''), 1, 8)));
  base_name := regexp_replace(base_name, '[^a-z0-9_]', '', 'g');
  if char_length(base_name) < 3 then
    base_name := 'rider_' || substr(replace(new.id::text, '-', ''), 1, 8);
  end if;
  final_name := base_name;
  if exists (select 1 from public.profiles where lower(username) = final_name) then
    final_name := base_name || '_' || substr(replace(new.id::text, '-', ''), 1, 4);
  end if;

  insert into public.profiles (id, username, display_name)
  values (
    new.id,
    final_name,
    coalesce(nullif(new.raw_user_meta_data ->> 'display_name', ''), 'Sürücü')
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.handle_ride_created()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  conv_id uuid;
begin
  insert into public.ride_participants (ride_id, user_id, role)
  values (new.id, new.lead_id, 'lead');

  insert into public.conversations (kind, ride_id, created_by)
  values ('ride', new.id, new.lead_id)
  returning id into conv_id;

  insert into public.conversation_members (conversation_id, user_id)
  values (conv_id, new.lead_id);

  return new;
end;
$$;

create trigger on_ride_created
  after insert on public.rides
  for each row execute function public.handle_ride_created();

create or replace function public.handle_join_accepted()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  conv_id uuid;
begin
  if new.status = 'accepted' and (old.status is distinct from 'accepted') then
    insert into public.ride_participants (ride_id, user_id, role)
    values (new.ride_id, new.requester_id, 'wingman')
    on conflict (ride_id, user_id) do update
      set left_at = null, role = 'wingman', joined_at = now();

    select id into conv_id from public.conversations
    where ride_id = new.ride_id and kind = 'ride';

    if conv_id is not null then
      insert into public.conversation_members (conversation_id, user_id)
      values (conv_id, new.requester_id)
      on conflict (conversation_id, user_id) do update
        set left_at = null, joined_at = now();
    end if;
  end if;
  return new;
end;
$$;

create trigger on_join_status
  after update of status on public.ride_join_requests
  for each row execute function public.handle_join_accepted();
