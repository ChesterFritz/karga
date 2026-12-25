-- Karga: shared gas prices. Run this once in the Supabase SQL editor, then
-- import stations.csv into the stations table. Safe to run again.
--
-- The rules here match applyReport() in lib/data/prices.dart. Keep them in step.

create table if not exists public.stations (
  id text primary key,
  brand text not null,
  place text not null default '',
  lat double precision not null,
  lon double precision not null
);

create table if not exists public.reports (
  id bigint generated always as identity primary key,
  station_id text not null references public.stations (id),
  fuel smallint not null,
  price numeric(5, 2) not null,
  user_id uuid not null,
  created_at timestamptz not null default now(),
  withdrawn boolean not null default false -- a typo its own driver has since corrected
);
create index if not exists reports_by_price on public.reports (station_id, fuel, price, created_at);
create index if not exists reports_by_user on public.reports (user_id, created_at);

-- One row per station and fuel: what the app shows.
create table if not exists public.current_prices (
  station_id text not null references public.stations (id),
  fuel smallint not null,
  price numeric(5, 2) not null,
  drivers int not null,
  since timestamptz not null,
  last_at timestamptz not null,
  waiting_price numeric(5, 2),
  waiting_drivers int,
  waiting_at timestamptz,
  lat double precision not null,
  lon double precision not null,
  primary key (station_id, fuel)
);
create index if not exists current_prices_by_place on public.current_prices (fuel, lat, lon);

create table if not exists public.price_history (
  station_id text not null references public.stations (id),
  fuel smallint not null,
  price numeric(5, 2) not null,
  drivers int not null,
  since timestamptz not null,
  last_at timestamptz not null
);
create index if not exists price_history_by_station on public.price_history (station_id, fuel, last_at desc);

-- Anyone may read prices. Nobody may write directly, and who reported what is
-- never readable: the only way in is report_price() below.
alter table public.stations enable row level security;
alter table public.reports enable row level security;
alter table public.current_prices enable row level security;
alter table public.price_history enable row level security;

drop policy if exists "read stations" on public.stations;
create policy "read stations" on public.stations for select using (true);
drop policy if exists "read prices" on public.current_prices;
create policy "read prices" on public.current_prices for select using (true);
drop policy if exists "read history" on public.price_history;
create policy "read history" on public.price_history for select using (true);

revoke all on public.stations, public.reports, public.current_prices, public.price_history from anon, authenticated;
grant select on public.stations, public.current_prices, public.price_history to anon, authenticated;

-- Pump prices change on Tuesday mornings, Manila time.
create or replace function public.last_price_change(at timestamptz default now())
returns timestamptz language sql immutable set search_path = '' as $$
  select (date_trunc('week', (at at time zone 'Asia/Manila') - interval '1 day 6 hours') + interval '1 day 6 hours') at time zone 'Asia/Manila'
$$;

create or replace function public.report_price(p_station text, p_fuel int, p_price numeric, p_lat double precision, p_lon double precision)
returns json language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  st public.stations;
  cur public.current_prices;
  asked numeric(5, 2);
  week timestamptz := public.last_price_change(now());
  n int;
  result text;
begin
  if me is null then raise exception 'sign_in'; end if;
  if p_price is null or p_price not between 20 and 200 or p_fuel is null or p_fuel not between 0 and 4 then raise exception 'bad_price'; end if;
  asked := round(p_price, 2);

  select * into st from public.stations where id = p_station;
  if not found then raise exception 'unknown_station'; end if;

  -- The place is only checked, never stored.
  if p_lat is null or p_lon is null
     or sqrt(power((p_lat - st.lat) * 111320, 2) + power((p_lon - st.lon) * 111320 * cos(radians(st.lat)), 2)) > 2000
  then raise exception 'too_far'; end if;

  -- One report at a time per phone, so the hourly limit cannot be raced.
  perform pg_advisory_xact_lock(hashtextextended(me::text, 0));
  if (select count(*) from public.reports where user_id = me and created_at > now() - interval '1 hour') >= 30
  then raise exception 'slow_down'; end if;

  -- One report at a time per station and fuel, even before its first price exists.
  perform pg_advisory_xact_lock(hashtextextended(p_station || '|' || p_fuel, 1));
  select * into cur from public.current_prices where station_id = p_station and fuel = p_fuel;

  insert into public.reports (station_id, fuel, price, user_id) values (p_station, p_fuel, asked, me);

  if cur.station_id is null or cur.last_at < week then
    if cur.station_id is not null then
      insert into public.price_history values (p_station, p_fuel, cur.price, cur.drivers, cur.since, cur.last_at);
    end if;
    insert into public.current_prices values (p_station, p_fuel, asked, 1, now(), now(), null, null, null, st.lat, st.lon)
    on conflict (station_id, fuel) do update set price = excluded.price, drivers = 1, since = now(), last_at = now(),
      waiting_price = null, waiting_drivers = null, waiting_at = null;
    result := 'first';

  elsif cur.price = asked then
    select count(distinct user_id) into n from public.reports
      where station_id = p_station and fuel = p_fuel and price = asked and not withdrawn and created_at >= cur.since;
    update public.current_prices set drivers = n, last_at = now() where station_id = p_station and fuel = p_fuel;
    result := 'backed';

  else
    -- Someone saw a different price. Two drivers must agree before it shows.
    select count(distinct user_id) into n from public.reports
      where station_id = p_station and fuel = p_fuel and price = asked and not withdrawn and created_at >= greatest(cur.since, week);
    if n >= 2 then
      insert into public.price_history values (p_station, p_fuel, cur.price, cur.drivers, cur.since, cur.last_at);
      update public.current_prices set price = asked, drivers = n, last_at = now(),
        since = (select min(created_at) from public.reports
                 where station_id = p_station and fuel = p_fuel and price = asked and not withdrawn and created_at >= greatest(cur.since, week)),
        waiting_price = null, waiting_drivers = null, waiting_at = null
      where station_id = p_station and fuel = p_fuel;
      result := 'replaced';
    elsif cur.drivers = 1 and exists (select 1 from public.reports
      where station_id = p_station and fuel = p_fuel and price = cur.price and user_id = me and not withdrawn and created_at >= cur.since) then
      -- Only this driver reported the shown price, so they are fixing their own mistake.
      update public.reports set withdrawn = true
      where station_id = p_station and fuel = p_fuel and user_id = me and price <> asked and created_at >= cur.since;
      update public.current_prices set price = asked, last_at = now()
      where station_id = p_station and fuel = p_fuel;
      result := 'corrected';
    else
      update public.current_prices set waiting_price = asked, waiting_drivers = n, waiting_at = now()
      where station_id = p_station and fuel = p_fuel;
      result := 'waiting';
    end if;
  end if;

  return (select row_to_json(c)::jsonb || jsonb_build_object('outcome', result)
          from public.current_prices c where c.station_id = p_station and c.fuel = p_fuel);
end $$;

revoke all on function public.report_price(text, int, numeric, double precision, double precision) from public, anon;
grant execute on function public.report_price(text, int, numeric, double precision, double precision) to authenticated;
