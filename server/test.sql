-- Checks the rules in schema.sql against a throwaway database. Run by server/test.sh.
\set ON_ERROR_STOP on
create or replace function pg_temp.as_user(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-' || lpad(n::text, 12, '0'), 'role', 'authenticated')::text, false) $$;
create or replace function pg_temp.say(n int, price numeric, station text default 's1', fuel int default 1, lat float8 default 14.65, lon float8 default 121.02) returns text language plpgsql as $$
  declare r json; begin perform pg_temp.as_user(n); r := public.report_price(station, fuel, price, lat, lon);
  return concat_ws(' ', r->>'outcome', r->>'price', r->>'drivers', r->>'waiting_price'); exception when raise_exception then return sqlerrm; end $$;
create or replace function pg_temp.want(what text, got text, expected text) returns void language plpgsql as $$
  begin if got is distinct from expected then raise exception 'FAIL %: got "%", wanted "%"', what, got, expected; end if; raise notice 'ok  %', what; end $$;
insert into public.stations values ('s1', 'Shell', 'Test Road', 14.65, 121.02), ('s2', 'Petron', '', 14.66, 121.02);

select pg_temp.want('first report shows at once', pg_temp.say(1, 65.50), 'first 65.50 1');
select pg_temp.want('same driver is not counted twice', pg_temp.say(1, 65.50), 'backed 65.50 1');
select pg_temp.want('second driver adds one', pg_temp.say(2, 65.50), 'backed 65.50 2');
select pg_temp.want('a lone new price waits', pg_temp.say(3, 64.90), 'waiting 65.50 2 64.90');
select pg_temp.want('the same driver cannot confirm it', pg_temp.say(3, 64.90), 'waiting 65.50 2 64.90');
select pg_temp.want('a second driver makes it the price', pg_temp.say(4, 64.90), 'replaced 64.90 2');
select pg_temp.want('the old price goes to history', (select string_agg(price || ' ' || drivers, ',') from price_history), '65.50 2');
select pg_temp.want('one old report cannot bring it back', pg_temp.say(5, 65.50), 'waiting 64.90 2 65.50');
select pg_temp.want('a driver can fix their own typo', pg_temp.say(9, 68.15, fuel => 2) || ', ' || pg_temp.say(9, 63.10, fuel => 2), 'first 68.15 1, corrected 63.10 1');
select pg_temp.want('the typo leaves no history', (select count(*)::text from price_history where fuel = 2), '0');
select pg_temp.want('the typo no longer counts for its price', pg_temp.say(10, 68.15, fuel => 2), 'waiting 63.10 1 68.15');
select pg_temp.want('nobody else can fix it alone', pg_temp.say(11, 62.00, fuel => 2), 'waiting 63.10 1 62.00');
select pg_temp.want('a fix keeps what others saw', pg_temp.say(9, 63.20, fuel => 2) || ', ' || pg_temp.say(12, 62.00, fuel => 2), 'corrected 63.20 1 62.00, replaced 62.00 2');
select pg_temp.want('no fixing once another driver agreed', pg_temp.say(11, 61.00, fuel => 2), 'waiting 62.00 2 61.00');
select pg_temp.want('far away is refused', pg_temp.say(6, 64.90, lat => 14.70), 'too_far');
select pg_temp.want('no place is refused', pg_temp.say(6, 64.90, lat => null), 'too_far');
select pg_temp.want('silly price is refused', pg_temp.say(6, 6.49), 'bad_price');
select pg_temp.want('unknown fuel is refused', pg_temp.say(6, 64.90, fuel => 9), 'bad_price');
select pg_temp.want('unknown station is refused', pg_temp.say(6, 64.90, 'nope'), 'unknown_station');
select pg_temp.want('refused reports leave no trace', (select count(*)::text from reports where user_id::text like '%000006'), '0');

update current_prices set last_at = last_price_change(now()) - interval '1 hour', since = last_price_change(now()) - interval '9 hours' where station_id = 's1';
select pg_temp.want('an outdated price is replaced by one report', pg_temp.say(7, 66.10), 'first 66.10 1');
select pg_temp.want('outdated price kept in history', (select count(*)::text from price_history where fuel = 1), '2');

do $$ begin for i in 1..30 loop perform pg_temp.say(8, 60 + i, 's2'); end loop; end $$;
select pg_temp.want('hourly limit', pg_temp.say(8, 60, 's2'), 'slow_down');

select pg_temp.want('Friday belongs to that week''s Tuesday', last_price_change('2026-12-25 16:40+08')::timestamptz::text, ('2026-12-22 06:00+08'::timestamptz)::text);
select pg_temp.want('Tuesday 5:59 is still last week', last_price_change('2026-12-22 05:59+08')::text, ('2026-12-15 06:00+08'::timestamptz)::text);
select pg_temp.want('Tuesday 6:00 is the new week', last_price_change('2026-12-22 06:00+08')::text, ('2026-12-22 06:00+08'::timestamptz)::text);
select pg_temp.want('Monday is still last week', last_price_change('2026-12-28 23:00+08')::text, ('2026-12-22 06:00+08'::timestamptz)::text);

-- What strangers can and cannot do
create or replace function pg_temp.try(who text, q text) returns text language plpgsql as $$
  begin execute format('set local role %I', who); execute q; reset role; return 'allowed'; exception when insufficient_privilege then return 'refused'; end $$;
select pg_temp.want('anyone reads prices', pg_temp.try('anon', 'select * from public.current_prices'), 'allowed');
select pg_temp.want('nobody reads who reported', pg_temp.try('authenticated', 'select * from public.reports'), 'refused');
select pg_temp.want('nobody writes prices directly', pg_temp.try('authenticated', 'update public.current_prices set price = 1'), 'refused');
select pg_temp.want('nobody adds reports directly', pg_temp.try('authenticated', $q$insert into public.reports (station_id, fuel, price, user_id) values ('s1', 1, 50, gen_random_uuid())$q$), 'refused');
select pg_temp.want('no reporting without signing in', pg_temp.try('anon', $q$select public.report_price('s1', 1, 60, 14.65, 121.02)$q$), 'refused');
