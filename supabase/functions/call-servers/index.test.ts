// Runs the real function with a pretend Supabase and a pretend Cloudflare.
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

let env: Record<string, string> = {};
let serve: (request: Request) => Promise<Response>;
// deno-lint-ignore no-explicit-any
(globalThis as any).Deno = {
  env: { get: (name: string) => env[name] },
  serve: (handler: typeof serve) => (serve = handler),
};
const { usable } = await import('./index.ts');

const metered = 'https://voxora.metered.live/api/v1/turn/credentials?apiKey=abc123';
const call = '11111111-2222-4333-8444-555555555555';
const relay = {
  iceServers: [
    { urls: ['stun:stun.cloudflare.com:3478', 'stun:stun.cloudflare.com:53'] },
    {
      urls: [
        'turn:turn.cloudflare.com:3478?transport=udp',
        'turn:turn.cloudflare.com:53?transport=udp',
        'turns:turn.cloudflare.com:5349?transport=tcp',
      ],
      username: 'u',
      credential: 'c',
    },
  ],
};
let sent: { url: string; headers: Headers; body: string }[] = [];
let ticket: () => Response;
let cloudflare: () => Response;

globalThis.fetch = (async (url: string, init?: RequestInit) => {
  sent.push({ url, headers: new Headers(init?.headers), body: String(init?.body) });
  return url.startsWith('https://db.test/') ? ticket() : cloudflare();
}) as typeof fetch;

const ask = (body: unknown = { call }, headers: Record<string, string> = { Authorization: 'Bearer person', apikey: 'anon' }) =>
  serve(new Request('https://f.test/', { method: 'POST', headers, body: JSON.stringify(body) }));

beforeEach(() => {
  env = { SUPABASE_URL: 'https://db.test', TURN_KEY_ID: 'key', TURN_KEY_API_TOKEN: 'top-secret' };
  sent = [];
  ticket = () => Response.json({ ttl: 21600, relay_only: true });
  cloudflare = () => Response.json(relay, { status: 201 });
});

test('a person in the call gets the relay, and nothing but the relay', async () => {
  const reply = await ask();
  assert.equal(reply.status, 200);
  const text = await reply.text();
  assert.deepEqual(JSON.parse(text), {
    relay_only: true,
    servers: [{
      urls: ['turn:turn.cloudflare.com:3478?transport=udp', 'turns:turn.cloudflare.com:5349?transport=tcp'],
      username: 'u',
      credential: 'c',
    }],
  });
  assert.ok(!text.includes('top-secret'));
});

test('the database is asked as the person, Cloudflare with the secret', async () => {
  await ask();
  assert.equal(sent[0].url, 'https://db.test/rest/v1/rpc/relay_ticket');
  assert.equal(sent[0].headers.get('authorization'), 'Bearer person');
  assert.equal(sent[0].body, JSON.stringify({ call }));
  assert.equal(sent[1].url, 'https://rtc.live.cloudflare.com/v1/turn/keys/key/credentials/generate-ice-servers');
  assert.equal(sent[1].headers.get('authorization'), 'Bearer top-secret');
  assert.equal(sent[1].body, '{"ttl":21600}');
});

test('Cloudflare is not asked when the database says no', async () => {
  ticket = () => Response.json({ message: 'no such call' }, { status: 403 });
  const reply = await ask();
  assert.equal(reply.status, 403);
  assert.deepEqual(await reply.json(), { error: 'no such call' });
  assert.equal(sent.length, 1);
});

test('no sign-in, no call or no secrets: nobody is asked', async () => {
  assert.equal((await ask({ call }, {})).status, 401);
  assert.equal((await ask({ call: '../x' })).status, 400);
  env = { SUPABASE_URL: 'https://db.test' };
  assert.equal((await ask()).status, 503);
  assert.equal(sent.length, 0);
});

test('a wrong token or an empty answer is an error, not a silent call', async () => {
  cloudflare = () => new Response('', { status: 401 });
  assert.equal((await ask()).status, 502);
  cloudflare = () => Response.json({ iceServers: [{ urls: ['stun:a:3478'] }] });
  assert.equal((await ask()).status, 502);
  cloudflare = () => { throw new Error('no network'); };
  assert.equal((await ask()).status, 502);
});

test('opened in a browser it only says whether the secrets are set', async () => {
  const look = async () => (await serve(new Request('https://f.test/'))).json();
  assert.deepEqual(await look(), { secrets_set: true, relay: 'cloudflare' });
  env = {};
  assert.deepEqual(await look(), { secrets_set: false, relay: null });
  env = { METERED_URL: metered };
  assert.deepEqual(await look(), { secrets_set: true, relay: 'metered' });
  env = { METERED_URL: 'https://example.com/?apiKey=abc' };
  assert.deepEqual(await look(), { secrets_set: false, relay: null });
});

test('Metered is asked when only its address is set, also with quotes around it', async () => {
  cloudflare = () => Response.json([
    { urls: 'stun:stun.relay.metered.ca:80' },
    { urls: 'turn:standard.relay.metered.ca:80', username: 'u', credential: 'c' },
    { urls: 'turns:standard.relay.metered.ca:443?transport=tcp', username: 'u', credential: 'c' },
  ]);
  for (const address of [metered, `"${metered}";`]) {
    sent = [];
    env = { SUPABASE_URL: 'https://db.test', METERED_URL: address };
    const reply = await ask();
    assert.equal(reply.status, 200);
    const text = await reply.text();
    assert.deepEqual(JSON.parse(text).servers.map((s: { urls: string[] }) => s.urls), [
      ['turn:standard.relay.metered.ca:80'],
      ['turns:standard.relay.metered.ca:443?transport=tcp'],
    ]);
    assert.ok(!text.includes('abc123'));
    assert.equal(sent[1].url, metered);
  }
  ticket = () => Response.json({ message: 'no such call' }, { status: 403 });
  sent = [];
  assert.equal((await ask()).status, 403);
  assert.equal(sent.length, 1);
});

test('the older answer with one server is understood, STUN stays when it may', () => {
  const one = { iceServers: { urls: 'turn:a:3478', username: 'u', credential: 'c' } };
  assert.deepEqual(usable(one, true), [{ urls: ['turn:a:3478'], username: 'u', credential: 'c' }]);
  assert.deepEqual(usable(relay, false)[0], { urls: ['stun:stun.cloudflare.com:3478'] });
  assert.deepEqual(usable(null, true), []);
});
