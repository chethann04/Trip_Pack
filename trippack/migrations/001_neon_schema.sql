-- TripPack schema for Lakebase Postgres on Neon
-- Run via direct/unpooled connection (DATABASE_URL_UNPOOLED): npm run migrate

create extension if not exists "pgcrypto";

create table if not exists public.trips (
  id uuid primary key,
  title text not null check (char_length(title) between 1 and 120),
  start_date text not null,
  end_date text not null,
  owner_id text not null default 'local',
  invite_code text unique not null check (char_length(invite_code) >= 8),
  invite_revoked boolean not null default false,
  plan_version integer not null default 1,
  day_start_time text not null default '09:00',
  finalised boolean not null default false,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.members (
  trip_id uuid not null references public.trips(id) on delete cascade,
  user_id text not null,
  display_name text not null default 'Traveller',
  role text not null default 'member' check (role in ('owner', 'member')),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  primary key (trip_id, user_id)
);

create table if not exists public.stops (
  id uuid primary key,
  trip_id uuid not null references public.trips(id) on delete cascade,
  day_index integer not null check (day_index >= 0),
  position double precision not null,
  name text not null check (char_length(name) between 1 and 200),
  lat double precision not null check (lat between -90 and 90),
  lng double precision not null check (lng between -180 and 180),
  category text not null default 'place',
  visit_minutes integer not null default 45 check (visit_minutes between 0 and 1440),
  note text not null default '',
  visited_at timestamptz,
  skipped boolean not null default false,
  osm_id text,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create index if not exists idx_stops_trip_updated on public.stops (trip_id, updated_at);
create index if not exists idx_stops_trip_day on public.stops (trip_id, day_index, position);

create table if not exists public.routes (
  trip_id uuid not null references public.trips(id) on delete cascade,
  day_index integer not null check (day_index >= 0),
  plan_version integer not null,
  polyline text not null,
  legs_json jsonb not null default '[]'::jsonb,
  distance_m double precision not null default 0,
  duration_s double precision not null default 0,
  fetched_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  primary key (trip_id, day_index)
);

create table if not exists public.weather (
  stop_id uuid not null references public.stops(id) on delete cascade,
  date text not null,
  forecast_json jsonb not null,
  fetched_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  primary key (stop_id, date)
);

create table if not exists public.api_cache (
  cache_key text primary key,
  provider text not null,
  payload jsonb not null,
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);

create table if not exists public.rate_limits (
  user_id text not null,
  bucket text not null,
  window_start timestamptz not null,
  count integer not null default 1,
  primary key (user_id, bucket, window_start)
);

create or replace function public.set_server_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_trips_updated_at on public.trips;
create trigger trg_trips_updated_at before update on public.trips
  for each row execute function public.set_server_updated_at();

drop trigger if exists trg_members_updated_at on public.members;
create trigger trg_members_updated_at before update on public.members
  for each row execute function public.set_server_updated_at();

drop trigger if exists trg_stops_updated_at on public.stops;
create trigger trg_stops_updated_at before update on public.stops
  for each row execute function public.set_server_updated_at();

drop trigger if exists trg_routes_updated_at on public.routes;
create trigger trg_routes_updated_at before update on public.routes
  for each row execute function public.set_server_updated_at();

drop trigger if exists trg_weather_updated_at on public.weather;
create trigger trg_weather_updated_at before update on public.weather
  for each row execute function public.set_server_updated_at();
