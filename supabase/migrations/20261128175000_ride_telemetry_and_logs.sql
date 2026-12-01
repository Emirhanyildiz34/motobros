-- Sürüş telemetrisi ve sürüş raporları (maks hız, ortalama hız, mesafe, süre, nereden-nereye)

alter table public.ride_track_points
  add column if not exists speed_mps double precision,
  add column if not exists altitude_m double precision,
  add column if not exists heading double precision;

create table if not exists public.ride_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  ride_id uuid references public.rides (id) on delete set null,
  route_id uuid references public.routes (id) on delete set null,
  bike_id uuid references public.garage_bikes (id) on delete set null,
  title text not null,
  start_label text,
  end_label text,
  start_point geography (point, 4326),
  end_point geography (point, 4326),
  path geography (linestring, 4326),
  distance_m integer not null default 0 check (distance_m >= 0),
  duration_s integer not null default 0 check (duration_s >= 0),
  max_speed_kmh numeric(6, 2) not null default 0 check (max_speed_kmh >= 0),
  avg_speed_kmh numeric(6, 2) not null default 0 check (avg_speed_kmh >= 0),
  elevation_gain_m integer not null default 0 check (elevation_gain_m >= 0),
  started_at timestamptz not null,
  ended_at timestamptz not null,
  visibility public.visibility not null default 'public',
  created_at timestamptz not null default now(),
  deleted_at timestamptz
);

create index if not exists ride_logs_user_idx
  on public.ride_logs (user_id, started_at desc)
  where deleted_at is null;

alter table public.ride_logs enable row level security;

create policy "surus kaydi okunur" on public.ride_logs
  for select to authenticated
  using (deleted_at is null and (visibility = 'public' or user_id = auth.uid()));

create policy "surus kaydi eklenir" on public.ride_logs
  for insert to authenticated
  with check (user_id = auth.uid());

create policy "surus kaydi guncellenir" on public.ride_logs
  for update to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

create policy "surus kaydi silinir" on public.ride_logs
  for delete to authenticated
  using (user_id = auth.uid());

-- Profil sürüş sayacını ve bildirimleri otomatik güncelleyen tetikleyiciler
create or replace function public.handle_ride_log_created()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.profiles
  set ride_count = ride_count + 1
  where id = new.user_id;
  return new;
end;
$$;

drop trigger if exists on_ride_log_created on public.ride_logs;
create trigger on_ride_log_created
  after insert on public.ride_logs
  for each row execute function public.handle_ride_log_created();

-- Grup sürüşü katılma isteği ve onay bildirimleri
create or replace function public.notify_ride_join_request()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_lead_id uuid;
  v_title text;
begin
  select lead_id, coalesce(title, 'Grup Sürüşü')
  into v_lead_id, v_title
  from public.rides
  where id = new.ride_id;

  if v_lead_id is not null and v_lead_id <> new.requester_id then
    insert into public.notifications (user_id, type, actor_id, entity_type, entity_id, payload)
    values (
      v_lead_id,
      'ride_request',
      new.requester_id,
      'ride',
      new.ride_id,
      jsonb_build_object('ride_title', v_title)
    );
  end if;
  return new;
end;
$$;

drop trigger if exists on_ride_join_request_notify on public.ride_join_requests;
create trigger on_ride_join_request_notify
  after insert on public.ride_join_requests
  for each row execute function public.notify_ride_join_request();

create or replace function public.notify_ride_join_accepted()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_lead_id uuid;
  v_title text;
begin
  if new.status = 'accepted' and (old.status is distinct from 'accepted') then
    select lead_id, coalesce(title, 'Grup Sürüşü')
    into v_lead_id, v_title
    from public.rides
    where id = new.ride_id;

    insert into public.notifications (user_id, type, actor_id, entity_type, entity_id, payload)
    values (
      new.requester_id,
      'ride_accepted',
      v_lead_id,
      'ride',
      new.ride_id,
      jsonb_build_object('ride_title', v_title)
    );
  end if;
  return new;
end;
$$;

drop trigger if exists on_ride_join_accepted_notify on public.ride_join_requests;
create trigger on_ride_join_accepted_notify
  after update of status on public.ride_join_requests
  for each row execute function public.notify_ride_join_accepted();
