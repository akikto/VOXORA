// Runs the real function with a pretend Supabase.
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

let serve: (request: Request) => Promise<Response>;
const env: Record<string, string> = {
  SUPABASE_URL: 'https://db.test',
  SUPABASE_ANON_KEY: 'anon',
  SUPABASE_SERVICE_ROLE_KEY: 'service-secret',
};
// deno-lint-ignore no-explicit-any
(globalThis as any).Deno = {
  env: { get: (name: string) => env[name] },
  serve: (handler: typeof serve) => (serve = handler),
};
const { cleanCode } = await import('./index.ts');

const owner = '11111111-2222-4333-8444-555555555555';
let sent: { url: string; method: string; headers: Headers; body: string }[] = [];
let answers: Record<string, () => Response>;

globalThis.fetch = (async (url: string, init?: RequestInit) => {
  sent.push({ url, method: init?.method ?? 'GET', headers: new Headers(init?.headers), body: String(init?.body) });
  const key = Object.keys(answers).find((k) => url.includes(k));
  return key ? answers[key]() : new Response('{}', { status: 500 });
}) as typeof fetch;

const ask = (body: unknown = { code: 'vox-7k3m q9pd-2xrt' }, headers: Record<string, string> = { Authorization: 'Bearer newphone' }) =>
  serve(new Request('https://f.test/', { method: 'POST', headers, body: JSON.stringify(body) }));

beforeEach(() => {
  sent = [];
  answers = {
    '/auth/v1/user': () => Response.json({ id: '99999999-2222-4333-8444-555555555555' }),
    '/rpc/claim_recovery': () => Response.json(owner),
    '/admin/users/': () => Response.json({ id: owner }),
    'grant_type=password': () => Response.json({ access_token: 'new-access', refresh_token: 'new-refresh' }),
    '/logout': () => new Response(null, { status: 204 }),
  };
});

test('a code is tidied but its letters are kept', () => {
  assert.equal(cleanCode('vox-7k3m q9pd-2xrt'), 'VOX-7K3MQ9PD2XRT');
  assert.equal(cleanCode('7K3MQ9PD2XRT'), 'VOX-7K3MQ9PD2XRT');
  assert.equal(cleanCode('VOX-0000-1111-IIII'), null);
  assert.equal(cleanCode('VOX-7K3M'), null);
  assert.equal(cleanCode(42), null);
});

test('the right code gives the new phone the account and signs the others out', async () => {
  const reply = await ask();
  assert.equal(reply.status, 200);
  const text = await reply.text();
  assert.deepEqual(JSON.parse(text), { refresh_token: 'new-refresh' });
  assert.ok(!text.includes('service-secret'));
  const claim = sent.find((s) => s.url.endsWith('/rpc/claim_recovery'))!;
  assert.equal(claim.headers.get('authorization'), 'Bearer service-secret');
  assert.deepEqual(JSON.parse(claim.body), { p_code: 'VOX-7K3MQ9PD2XRT', p_asker: '99999999-2222-4333-8444-555555555555' });
  const logout = sent.find((s) => s.url.includes('/logout'))!;
  assert.ok(logout.url.endsWith('scope=others'));
  assert.equal(logout.headers.get('authorization'), 'Bearer new-access');
});

test('the account is changed once, before the sign-in, never after it', async () => {
  await ask();
  const changes = sent.filter((s) => s.url.includes('/admin/users/'));
  assert.equal(changes.length, 1, 'a later password change would end the new sign-in');
  const first = JSON.parse(changes[0].body);
  assert.equal(first.email, `${owner}@users.voxora.invalid`);
  assert.equal(first.email_confirm, true);
  assert.match(first.password, /^[0-9a-f]{64}$/);
  const signIn = sent.findIndex((s) => s.url.includes('grant_type=password'));
  assert.ok(sent.indexOf(changes[0]) < signIn);
  assert.equal(JSON.parse(sent[signIn].body).password, first.password);
});

test('the sign-in uses the service key, so CAPTCHA protection lets it through', async () => {
  await ask();
  const signIn = sent.find((s) => s.url.includes('grant_type=password'))!;
  assert.equal(signIn.headers.get('authorization'), 'Bearer service-secret');
  assert.equal(signIn.headers.get('apikey'), 'service-secret');
});

test('a refused extra sign-out still gives the new phone its account', async () => {
  answers['/logout'] = () => Response.json({ error: 'session_not_found' }, { status: 403 });
  const reply = await ask();
  assert.equal(reply.status, 200);
  assert.deepEqual(await reply.json(), { refresh_token: 'new-refresh' });
});

test('a wrong code changes no account', async () => {
  answers['/rpc/claim_recovery'] = () => Response.json(null);
  const reply = await ask();
  assert.equal(reply.status, 404);
  assert.ok(!sent.some((s) => s.url.includes('/admin/')));
});

test('too many tries is passed on, and no account is touched', async () => {
  answers['/rpc/claim_recovery'] = () => Response.json({ message: 'too many tries, please wait an hour' }, { status: 400 });
  const reply = await ask();
  assert.equal(reply.status, 429);
  assert.deepEqual(await reply.json(), { error: 'too many tries, please wait an hour' });
  assert.ok(!sent.some((s) => s.url.includes('/admin/')));
});

test('no sign-in or a badly shaped code: the database is not asked', async () => {
  assert.equal((await ask(undefined, {})).status, 401);
  assert.equal((await ask({ code: 'hello' })).status, 400);
  answers['/auth/v1/user'] = () => new Response('{}', { status: 401 });
  assert.equal((await ask()).status, 401);
  assert.ok(!sent.some((s) => s.url.includes('claim_recovery')));
});

test('a failed sign-in is an error, not a silent success', async () => {
  answers['grant_type=password'] = () => Response.json({ error: 'email provider disabled' }, { status: 400 });
  const reply = await ask();
  assert.equal(reply.status, 502);
  assert.ok(!sent.some((s) => s.url.includes('/logout')));
});
