// A tiny stand-in for Supabase, for testing on this computer only. It signs
// anonymous users in and passes everything else to PostgREST, which is what
// Supabase itself uses. Started by server/dev.sh.
import http from 'node:http';
import { createHmac, randomUUID } from 'node:crypto';

const secret = 'karga-local-testing-secret-0123456789', refresh = new Map();
const b64 = (v) => Buffer.from(JSON.stringify(v)).toString('base64url');
const jwt = (claims) => {
  const head = `${b64({ alg: 'HS256', typ: 'JWT' })}.${b64(claims)}`;
  return `${head}.${createHmac('sha256', secret).update(head).digest('base64url')}`;
};
const anon = jwt({ role: 'anon' });
if (process.argv[2] === 'key') { console.log(anon); process.exit(); }

http.createServer((req, res) => {
  const chunks = [];
  req.on('data', (c) => chunks.push(c)).on('end', () => {
    const body = Buffer.concat(chunks), url = new URL(req.url, 'http://x');
    if (url.pathname.startsWith('/auth/v1/')) {
      let user = randomUUID();
      if (url.pathname.endsWith('/token')) {
        user = refresh.get(JSON.parse(body).refresh_token);
        if (!user) return res.writeHead(400).end('{}');
      }
      const next = randomUUID(); refresh.set(next, user);
      const token = jwt({ sub: user, role: 'authenticated', exp: Math.floor(Date.now() / 1000) + 3600 });
      return res.writeHead(200, { 'content-type': 'application/json' }).end(JSON.stringify({ access_token: token, refresh_token: next, expires_in: 3600 }));
    }
    const up = http.request({ host: '127.0.0.1', port: 54330, method: req.method, path: req.url.replace('/rest/v1', ''), headers: { ...req.headers, host: 'x' } },
      (r) => { res.writeHead(r.statusCode, r.headers); r.pipe(res); });
    up.on('error', () => res.writeHead(502).end('{}')); up.end(body);
  });
}).listen(54321, '127.0.0.1', () => console.log('Karga test server on http://127.0.0.1:54321'));
