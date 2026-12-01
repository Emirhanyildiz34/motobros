-- Yardımcı fonksiyonlar, RLS, Realtime, depolama, coğrafi RPC.

create or replace function public.is_ride_member(p_ride_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.ride_participants rp
    where rp.ride_id = p_ride_id
      and rp.user_id = auth.uid()
      and rp.left_at is null
  );
$$;

create or replace function public.is_conversation_member(p_conversation_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.conversation_members cm
    where cm.conversation_id = p_conversation_id
      and cm.user_id = auth.uid()
      and cm.left_at is null
  );
$$;

-- Anlık konum (istemci sıkıştırılmış ping; adaptif örnekleme uygulama katmanında)
create or replace function public.upsert_rider_presence(
  lng double precision,
  lat double precision,
  heading double precision default null,
  speed_mps double precision default null,
  accuracy_m double precision default null,
  p_ride_id uuid default null,
  p_is_visible boolean default false
)
returns void
language plpgsql
security invoker
set search_path = public
as $$
begin
  insert into public.rider_presence (
    user_id, point, heading, speed_mps, accuracy_m, ride_id, is_visible, updated_at
  )
  values (
    auth.uid(),
    st_setsrid(st_makepoint(lng, lat), 4326)::geography,
    heading,
    speed_mps,
    accuracy_m,
    p_ride_id,
    p_is_visible,
    now()
  )
  on conflict (user_id) do update set
    point = excluded.point,
    heading = excluded.heading,
    speed_mps = excluded.speed_mps,
    accuracy_m = excluded.accuracy_m,
    ride_id = excluded.ride_id,
    is_visible = excluded.is_visible,
    updated_at = now();

  if p_ride_id is not null then
    insert into public.ride_track_points (ride_id, user_id, point)
    values (
      p_ride_id,
      auth.uid(),
      st_setsrid(st_makepoint(lng, lat), 4326)::geography
    );
  end if;
end;
$$;

create or replace function public.nearby_live_riders(
  lng double precision,
  lat double precision,
  radius_m double precision default 25000
)
returns table (
  user_id uuid,
  username text,
  display_name text,
  heading double precision,
  speed_mps double precision,
  ride_id uuid,
  accepts_wingman boolean,
  distance_m double precision,
  lng_out double precision,
  lat_out double precision
)
language sql
stable
security invoker
set search_path = public
as $$
  select
    p.user_id,
    pr.username,
    pr.display_name,
    p.heading,
    p.speed_mps,
    p.ride_id,
    coalesce(r.accepts_wingman, pr.accepts_wingman) as accepts_wingman,
    st_distance(p.point, st_setsrid(st_makepoint(lng, lat), 4326)::geography) as distance_m,
    st_x(p.point::geometry) as lng_out,
    st_y(p.point::geometry) as lat_out
  from public.rider_presence p
  join public.profiles pr on pr.id = p.user_id
  left join public.rides r on r.id = p.ride_id
  where p.is_visible
    and p.user_id <> auth.uid()
    and st_dwithin(
      p.point,
      st_setsrid(st_makepoint(lng, lat), 4326)::geography,
      radius_m
    )
  order by distance_m
  limit 80;
$$;

create or replace function public.nearby_listings(
  lng double precision,
  lat double precision,
  radius_m double precision default 50000
)
returns table (
  id uuid,
  title text,
  price_amount numeric,
  currency char(3),
  city_label text,
  distance_m double precision
)
language sql
stable
security invoker
set search_path = public
as $$
  select
    l.id,
    l.title,
    l.price_amount,
    l.currency,
    l.city_label,
    st_distance(l.location, st_setsrid(st_makepoint(lng, lat), 4326)::geography) as distance_m
  from public.listings l
  where l.status = 'active'
    and l.deleted_at is null
    and l.location is not null
    and st_dwithin(
      l.location,
      st_setsrid(st_makepoint(lng, lat), 4326)::geography,
      radius_m
    )
  order by distance_m
  limit 50;
$$;

create or replace function public.nearby_pois(
  lng double precision,
  lat double precision,
  radius_m double precision default 40000
)
returns table (
  id uuid,
  name text,
  category_slug text,
  avg_rating numeric,
  rider_friendly boolean,
  distance_m double precision
)
language sql
stable
security invoker
set search_path = public
as $$
  select
    p.id,
    p.name,
    c.slug,
    p.avg_rating,
    p.rider_friendly,
    st_distance(p.location, st_setsrid(st_makepoint(lng, lat), 4326)::geography) as distance_m
  from public.pois p
  join public.poi_categories c on c.id = p.category_id
  where p.status = 'published'
    and p.deleted_at is null
    and st_dwithin(
      p.location,
      st_setsrid(st_makepoint(lng, lat), 4326)::geography,
      radius_m
    )
  order by distance_m
  limit 80;
$$;

-- RLS
alter table public.profiles enable row level security;
alter table public.follows enable row level security;
alter table public.badges enable row level security;
alter table public.user_badges enable row level security;
alter table public.user_ratings enable row level security;
alter table public.devices enable row level security;
alter table public.motorcycle_brands enable row level security;
alter table public.motorcycle_models enable row level security;
alter table public.garage_bikes enable row level security;
alter table public.bike_modifications enable row level security;
alter table public.media_assets enable row level security;
alter table public.posts enable row level security;
alter table public.post_media enable row level security;
alter table public.post_equipment_tags enable row level security;
alter table public.post_likes enable row level security;
alter table public.post_saves enable row level security;
alter table public.post_comments enable row level security;
alter table public.routes enable row level security;
alter table public.route_waypoints enable row level security;
alter table public.rides enable row level security;
alter table public.ride_join_requests enable row level security;
alter table public.ride_participants enable row level security;
alter table public.rider_presence enable row level security;
alter table public.ride_track_points enable row level security;
alter table public.conversations enable row level security;
alter table public.conversation_members enable row level security;
alter table public.messages enable row level security;
alter table public.listing_categories enable row level security;
alter table public.listings enable row level security;
alter table public.listing_media enable row level security;
alter table public.poi_categories enable row level security;
alter table public.pois enable row level security;
alter table public.poi_reviews enable row level security;
alter table public.poi_media enable row level security;
alter table public.poi_review_media enable row level security;
alter table public.notifications enable row level security;

create policy "katalog okunur" on public.badges for select to authenticated using (true);
create policy "katalog okunur" on public.motorcycle_brands for select to anon, authenticated using (true);
create policy "katalog okunur" on public.motorcycle_models for select to anon, authenticated using (true);
create policy "katalog okunur" on public.listing_categories for select to anon, authenticated using (true);
create policy "katalog okunur" on public.poi_categories for select to anon, authenticated using (true);

create policy "profiller okunur" on public.profiles
  for select to authenticated
  using (deleted_at is null and status = 'active');

create policy "kendi profilini gunceller" on public.profiles
  for update to authenticated
  using (id = auth.uid())
  with check (id = auth.uid());

create policy "takip okunur" on public.follows for select to authenticated using (true);
create policy "kendin takip edersin" on public.follows
  for insert to authenticated with check (follower_id = auth.uid());
create policy "takibi birakirsin" on public.follows
  for delete to authenticated using (follower_id = auth.uid());

create policy "rozetler gorunur" on public.user_badges for select to authenticated using (true);
create policy "puanlar gorunur" on public.user_ratings for select to authenticated using (true);
create policy "puan yazarsin" on public.user_ratings
  for insert to authenticated with check (rater_id = auth.uid());

create policy "kendi cihazlarin" on public.devices
  for all to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

create policy "garaj okunur" on public.garage_bikes
  for select to authenticated
  using (
    deleted_at is null
    and (visibility = 'public' or owner_id = auth.uid())
  );
create policy "garaj yazilir" on public.garage_bikes
  for insert to authenticated with check (owner_id = auth.uid());
create policy "garaj guncellenir" on public.garage_bikes
  for update to authenticated
  using (owner_id = auth.uid())
  with check (owner_id = auth.uid());

create policy "modif okunur" on public.bike_modifications
  for select to authenticated
  using (
    exists (
      select 1 from public.garage_bikes b
      where b.id = bike_id and b.deleted_at is null
        and (b.visibility = 'public' or b.owner_id = auth.uid())
    )
  );
create policy "modif yazilir" on public.bike_modifications
  for all to authenticated
  using (
    exists (select 1 from public.garage_bikes b where b.id = bike_id and b.owner_id = auth.uid())
  )
  with check (
    exists (select 1 from public.garage_bikes b where b.id = bike_id and b.owner_id = auth.uid())
  );

create policy "medya okunur" on public.media_assets for select to authenticated using (true);
create policy "medya yuklenir" on public.media_assets
  for insert to authenticated with check (uploader_id = auth.uid());

create policy "akis okunur" on public.posts
  for select to authenticated
  using (deleted_at is null and (visibility = 'public' or author_id = auth.uid()));
create policy "akis yazilir" on public.posts
  for insert to authenticated with check (author_id = auth.uid());
create policy "akis guncellenir" on public.posts
  for update to authenticated
  using (author_id = auth.uid())
  with check (author_id = auth.uid());

create policy "post medya okunur" on public.post_media for select to authenticated using (true);
create policy "post medya yazilir" on public.post_media
  for insert to authenticated
  with check (
    exists (select 1 from public.posts p where p.id = post_id and p.author_id = auth.uid())
  );

create policy "etiket okunur" on public.post_equipment_tags for select to authenticated using (true);
create policy "etiket yazilir" on public.post_equipment_tags
  for all to authenticated
  using (exists (select 1 from public.posts p where p.id = post_id and p.author_id = auth.uid()))
  with check (exists (select 1 from public.posts p where p.id = post_id and p.author_id = auth.uid()));

create policy "begeni okunur" on public.post_likes for select to authenticated using (true);
create policy "begeni yazilir" on public.post_likes
  for insert to authenticated with check (user_id = auth.uid());
create policy "begeni silinir" on public.post_likes
  for delete to authenticated using (user_id = auth.uid());

create policy "kayitlar kendine" on public.post_saves
  for all to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

create policy "yorum okunur" on public.post_comments
  for select to authenticated using (true);
create policy "yorum yazilir" on public.post_comments
  for insert to authenticated with check (author_id = auth.uid());
create policy "yorum guncellenir" on public.post_comments
  for update to authenticated
  using (author_id = auth.uid())
  with check (author_id = auth.uid());

create policy "rota okunur" on public.routes
  for select to authenticated
  using (deleted_at is null and (visibility = 'public' or owner_id = auth.uid()));
create policy "rota yazilir" on public.routes
  for insert to authenticated with check (owner_id = auth.uid());
create policy "rota guncellenir" on public.routes
  for update to authenticated
  using (owner_id = auth.uid())
  with check (owner_id = auth.uid());

create policy "waypoint okunur" on public.route_waypoints for select to authenticated using (true);
create policy "waypoint yazilir" on public.route_waypoints
  for all to authenticated
  using (exists (select 1 from public.routes r where r.id = route_id and r.owner_id = auth.uid()))
  with check (exists (select 1 from public.routes r where r.id = route_id and r.owner_id = auth.uid()));

create policy "surus okunur" on public.rides
  for select to authenticated
  using (
    visibility = 'public'
    or lead_id = auth.uid()
    or public.is_ride_member(id)
  );
create policy "surus acilir" on public.rides
  for insert to authenticated with check (lead_id = auth.uid());
create policy "surus guncellenir" on public.rides
  for update to authenticated
  using (lead_id = auth.uid())
  with check (lead_id = auth.uid());

create policy "istek okunur" on public.ride_join_requests
  for select to authenticated
  using (
    requester_id = auth.uid()
    or exists (select 1 from public.rides r where r.id = ride_id and r.lead_id = auth.uid())
  );
create policy "istek atilir" on public.ride_join_requests
  for insert to authenticated with check (requester_id = auth.uid());
create policy "istek yanitlanir" on public.ride_join_requests
  for update to authenticated
  using (
    requester_id = auth.uid()
    or exists (select 1 from public.rides r where r.id = ride_id and r.lead_id = auth.uid())
  );

create policy "katilimci okunur" on public.ride_participants
  for select to authenticated
  using (
    user_id = auth.uid()
    or public.is_ride_member(ride_id)
    or exists (select 1 from public.rides r where r.id = ride_id and r.visibility = 'public')
  );

create policy "varlik kendi" on public.rider_presence
  for select to authenticated
  using (user_id = auth.uid() or is_visible);
create policy "varlik yazilir" on public.rider_presence
  for insert to authenticated with check (user_id = auth.uid());
create policy "varlik guncellenir" on public.rider_presence
  for update to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

create policy "iz uye" on public.ride_track_points
  for select to authenticated
  using (public.is_ride_member(ride_id));
create policy "iz yazilir" on public.ride_track_points
  for insert to authenticated
  with check (user_id = auth.uid() and public.is_ride_member(ride_id));

create policy "sohbet uye" on public.conversations
  for select to authenticated
  using (public.is_conversation_member(id));
create policy "sohbet acilir" on public.conversations
  for insert to authenticated with check (created_by = auth.uid());

create policy "uye listesi" on public.conversation_members
  for select to authenticated
  using (public.is_conversation_member(conversation_id) or user_id = auth.uid());
create policy "uye eklenir" on public.conversation_members
  for insert to authenticated with check (
    user_id = auth.uid()
    or exists (
      select 1 from public.conversations c
      where c.id = conversation_id and c.created_by = auth.uid()
    )
  );

create policy "mesaj uye" on public.messages
  for select to authenticated
  using (public.is_conversation_member(conversation_id));
create policy "mesaj yazilir" on public.messages
  for insert to authenticated
  with check (sender_id = auth.uid() and public.is_conversation_member(conversation_id));

create policy "ilan okunur" on public.listings
  for select to authenticated
  using (deleted_at is null and (status in ('active', 'reserved', 'sold') or seller_id = auth.uid()));
create policy "ilan yazilir" on public.listings
  for insert to authenticated with check (seller_id = auth.uid());
create policy "ilan guncellenir" on public.listings
  for update to authenticated
  using (seller_id = auth.uid())
  with check (seller_id = auth.uid());

create policy "ilan medya okunur" on public.listing_media for select to authenticated using (true);
create policy "ilan medya yazilir" on public.listing_media
  for all to authenticated
  using (exists (select 1 from public.listings l where l.id = listing_id and l.seller_id = auth.uid()))
  with check (exists (select 1 from public.listings l where l.id = listing_id and l.seller_id = auth.uid()));

create policy "poi yayin okunur" on public.pois
  for select to authenticated
  using (deleted_at is null and (status = 'published' or created_by = auth.uid()));
create policy "poi eklenir" on public.pois
  for insert to authenticated with check (created_by = auth.uid());
create policy "poi guncellenir" on public.pois
  for update to authenticated
  using (created_by = auth.uid())
  with check (created_by = auth.uid());

create policy "poi yorum okunur" on public.poi_reviews for select to authenticated using (true);
create policy "poi yorum yazilir" on public.poi_reviews
  for insert to authenticated with check (author_id = auth.uid());
create policy "poi yorum guncellenir" on public.poi_reviews
  for update to authenticated
  using (author_id = auth.uid())
  with check (author_id = auth.uid());

create policy "poi medya okunur" on public.poi_media for select to authenticated using (true);
create policy "poi medya yazilir" on public.poi_media
  for insert to authenticated
  with check (exists (select 1 from public.pois p where p.id = poi_id and p.created_by = auth.uid()));

create policy "yorum medya okunur" on public.poi_review_media for select to authenticated using (true);
create policy "yorum medya yazilir" on public.poi_review_media
  for insert to authenticated
  with check (exists (select 1 from public.poi_reviews r where r.id = review_id and r.author_id = auth.uid()));

create policy "bildirim kutusu" on public.notifications
  for select to authenticated using (user_id = auth.uid());
create policy "bildirim okundu" on public.notifications
  for update to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- Realtime
alter table public.rider_presence replica identity full;
alter table public.messages replica identity full;
alter table public.ride_join_requests replica identity full;
alter table public.notifications replica identity full;
alter table public.rides replica identity full;

alter publication supabase_realtime add table public.rider_presence;
alter publication supabase_realtime add table public.messages;
alter publication supabase_realtime add table public.ride_join_requests;
alter publication supabase_realtime add table public.notifications;
alter publication supabase_realtime add table public.rides;

-- Depolama: MVP'de Supabase Storage (R2 sonra takılır). İstemci WebP sıkıştırır.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'media',
  'media',
  true,
  20971520,
  array['image/webp', 'image/jpeg', 'image/png', 'image/heic', 'video/mp4']
)
on conflict (id) do nothing;

create policy "medya herkese okunur"
on storage.objects for select
using (bucket_id = 'media');

create policy "kendi klasorune yukler"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'media'
  and split_part(name, '/', 1) = auth.uid()::text
);

create policy "kendi medyasini siler"
on storage.objects for delete to authenticated
using (
  bucket_id = 'media'
  and split_part(name, '/', 1) = auth.uid()::text
);
