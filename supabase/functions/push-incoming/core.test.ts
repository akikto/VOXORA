// Run with:  node --experimental-strip-types --test supabase/functions/push-incoming/core.test.ts
import assert from 'node:assert/strict';
import { generateKeyPairSync, verify } from 'node:crypto';
import { test } from 'node:test';

import { buildMessage, type PushJob, sendJobs, signedAssertion } from './core.ts';

const keys = generateKeyPairSync('rsa', {
  modulusLength: 2048,
  publicKeyEncoding: { type: 'spki', format: 'pem' },
  privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
});
const account = {
  project_id: 'voxora-test', client_email: 'push@voxora-test.example', private_key: keys.privateKey,
};
const job: PushJob = {
  request_id: 'r1', app_language: 'bn', seconds_left: 31.7, tokens: ['phone-1', 'phone-2'],
};

test('the message says nothing about who calls or why', () => {
  const { message } = buildMessage(job, 'phone-1');
  assert.deepEqual(message.data, { type: 'incoming', request_id: 'r1' });
  assert.equal(message.android.ttl, '31s');
  assert.equal(message.android.notification.channel_id, 'incoming_calls');
  assert.match(message.android.notification.body, /কল/);
  assert.match(buildMessage({ ...job, app_language: 'xx' }, 'p').message.android.notification.body, /call/);
  assert.equal(buildMessage({ ...job, seconds_left: 0 }, 'p').message.android.ttl, '1s');
});

test('the Google sign-in statement has a valid signature', async () => {
  const jwt = await signedAssertion(account, 1000);
  const [header, claims, signature] = jwt.split('.');
  assert.ok(verify('RSA-SHA256', Buffer.from(`${header}.${claims}`), keys.publicKey,
    Buffer.from(signature, 'base64url')));
  const body = JSON.parse(Buffer.from(claims, 'base64url').toString());
  assert.equal(body.iss, account.client_email);
  assert.equal(body.exp - body.iat, 3600);
});

function fakeFetch(answer: (token: string) => Response | Error) {
  const calls: string[] = [];
  const fetcher = ((url: string, init: RequestInit) => {
    calls.push(String(url));
    if (String(url).includes('oauth2')) return Promise.resolve(Response.json({ access_token: 'abc' }));
    assert.equal((init.headers as Record<string, string>).Authorization, 'Bearer abc');
    const reply = answer(JSON.parse(String(init.body)).message.token);
    return reply instanceof Error ? Promise.reject(reply) : Promise.resolve(reply);
  }) as unknown as typeof fetch;
  return { calls, fetcher };
}

test('every phone gets one message, and phones without the app are reported', async () => {
  const { calls, fetcher } = fakeFetch((token) => token === 'phone-1'
    ? Response.json({ name: 'ok' })
    : Response.json({ error: { details: [{ errorCode: 'UNREGISTERED' }] } }, { status: 404 }));
  assert.deepEqual(await sendJobs([job], account, fetcher),
    { sent: 1, failed: 1, deadTokens: ['phone-2'] });
  assert.equal(calls.length, 3);
  assert.equal(calls[1], 'https://fcm.googleapis.com/v1/projects/voxora-test/messages:send');
});

test('a busy server or no network does not drop anybody', async () => {
  const { fetcher } = fakeFetch((token) => token === 'phone-1'
    ? new Response('QUOTA_EXCEEDED', { status: 429 }) : new Error('no network'));
  assert.deepEqual(await sendJobs([job], account, fetcher), { sent: 0, failed: 2, deadTokens: [] });
});

test('nothing waiting means Google is not contacted', async () => {
  const { calls, fetcher } = fakeFetch(() => new Response());
  await sendJobs([], account, fetcher);
  assert.equal(calls.length, 0);
});
