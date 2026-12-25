// Pretend phones talking to the local test server (start server/dev.sh first).
// With KARGA_URL and KARGA_KEY set they talk to that server instead. They leave
// made-up prices behind there, so only do that before anyone uses it.
import { execFileSync } from 'node:child_process';
import assert from 'node:assert/strict';
const url = process.env.KARGA_URL ?? 'http://127.0.0.1:54321';
const key = process.env.KARGA_KEY ?? execFileSync('node', [new URL('dev.mjs', import.meta.url).pathname, 'key']).toString().trim();
const call = async (path, token = key, body) => {
  const r = await fetch(url + path, { method: body ? 'POST' : 'GET', headers: { apikey: key, ...(token !== key && { Authorization: `Bearer ${token}` }), 'Content-Type': 'application/json' }, body: body && JSON.stringify(body) });
  return [r.status, await r.json()];
};
const phone = async () => (await call('/auth/v1/signup', key, {}))[1].access_token;
const [s] = (await call('/rest/v1/stations?lat=gte.14.64&lat=lte.14.65&lon=gte.121.02&lon=lte.121.03&limit=1'))[1];
const say = (t, price, lat = s.lat) => call('/rest/v1/rpc/report_price', t, { p_station: s.id, p_fuel: 1, p_price: price, p_lat: lat, p_lon: s.lon });
const [a, b, c] = [await phone(), await phone(), await phone()];
const price = 60 + Math.floor(Math.random() * 900) / 100;
let r = (await say(a, price))[1]; console.log(s.brand, s.place, r.outcome, r.price, r.drivers);
r = (await say(b, r.price))[1]; assert.equal(r.outcome, 'backed'); assert.ok(r.drivers >= 1);
r = (await say(a, r.price - 1))[1]; assert.equal(r.outcome, 'waiting');
r = (await say(c, r.price - 1))[1]; assert.equal(r.outcome, 'replaced'); assert.equal(r.drivers, 2);
assert.deepEqual((await say(c, 60, 15.5))[1].message, 'too_far');
assert.notEqual((await say(key, 60))[0], 200);
assert.notEqual((await call('/rest/v1/reports', a))[0], 200);
const seen = (await call(`/rest/v1/current_prices?station_id=eq.${s.id}`))[1]; assert.equal(seen[0].price, r.price);
// Twenty phones agreeing at the same moment are twenty drivers.
const crowd = await Promise.all(Array.from({ length: 20 }, phone));
await Promise.all(crowd.map((t) => say(t, r.price)));
assert.equal((await call(`/rest/v1/current_prices?station_id=eq.${s.id}`))[1][0].drivers, 22);
console.log('phones test passed');
