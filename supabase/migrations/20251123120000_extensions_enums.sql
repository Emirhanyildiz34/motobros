-- MotoBros çekirdek: uzantılar ve enum'lar.
-- Kimlik auth.users üzerindedir; public.profiles sürücü kartıdır.

create extension if not exists postgis with schema extensions;
create extension if not exists pg_trgm with schema extensions;

create type public.account_status as enum ('active', 'suspended', 'deleted');
create type public.app_role as enum ('rider', 'moderator', 'admin');
create type public.experience_level as enum (
  'beginner',
  'intermediate',
  'advanced',
  'expert',
  'instructor'
);
create type public.location_share_mode as enum ('off', 'ride_only', 'always');
create type public.visibility as enum ('public', 'followers', 'private');
create type public.ride_visibility as enum ('public', 'followers', 'invite');
create type public.bike_category as enum (
  'naked',
  'sport',
  'adventure',
  'touring',
  'cruiser',
  'scooter',
  'other'
);
create type public.media_kind as enum ('image', 'video');
create type public.media_status as enum ('pending', 'ready', 'failed');
create type public.route_source as enum ('planned', 'recorded');
create type public.difficulty as enum ('easy', 'moderate', 'hard');
create type public.ride_status as enum ('planned', 'live', 'completed', 'cancelled');
create type public.join_status as enum ('pending', 'accepted', 'rejected', 'cancelled');
create type public.participant_role as enum ('lead', 'wingman');
create type public.conversation_kind as enum ('direct', 'ride', 'listing');
create type public.message_kind as enum ('text', 'image', 'location', 'system');
create type public.listing_status as enum (
  'draft',
  'active',
  'reserved',
  'sold',
  'archived'
);
create type public.item_condition as enum ('new', 'like_new', 'used', 'for_parts');
create type public.poi_status as enum ('pending', 'published', 'rejected');
create type public.rating_context as enum ('ride', 'listing');
create type public.device_platform as enum ('ios', 'android');
create type public.notification_type as enum (
  'follow',
  'like',
  'comment',
  'ride_request',
  'ride_accepted',
  'message',
  'listing'
);

create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;
