// Supabase Edge Function. A database webhook on public.push_outbox (INSERT)
// calls it. It takes the waiting messages and sends them through Firebase.
//
// It ignores what the caller sends and only empties the queue, so calling it
// by hand does nothing that would not have happened anyway.
//
// Secret to set:  FCM_SERVICE_ACCOUNT  (the whole service account JSON file)
// SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are provided by Supabase.

import { type PushJob, sendJobs, type ServiceAccount } from './core.ts';

const url = Deno.env.get('SUPABASE_URL')!;
const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;

async function rpc(name: string, args: unknown): Promise<unknown> {
  const reply = await fetch(`${url}/rest/v1/rpc/${name}`, {
    method: 'POST',
    headers: {
      apikey: serviceKey,
      Authorization: `Bearer ${serviceKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(args),
  });
  if (!reply.ok) throw new Error(`${name} failed: ${reply.status}`);
  const text = await reply.text();
  return text ? JSON.parse(text) : null;
}

Deno.serve(async () => {
  const secret = Deno.env.get('FCM_SERVICE_ACCOUNT');
  if (!secret) return new Response('FCM_SERVICE_ACCOUNT is not set', { status: 500 });
  try {
    const jobs = (await rpc('claim_push_jobs', { max_rows: 20 })) as PushJob[];
    const result = await sendJobs(jobs, JSON.parse(secret) as ServiceAccount);
    if (result.deadTokens.length > 0) {
      await rpc('drop_push_tokens', { p_tokens: result.deadTokens });
    }
    // Counts only. Phone tokens never go into the logs.
    return Response.json({ sent: result.sent, failed: result.failed });
  } catch (error) {
    console.error(String(error));
    return new Response('push failed', { status: 500 });
  }
});
