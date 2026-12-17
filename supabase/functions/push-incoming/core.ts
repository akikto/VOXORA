// Sending the "someone is calling" message. Only web APIs are used, so the
// same file runs on Supabase (Deno) and in the tests (Node).

/** One row from claim_push_jobs(). */
export interface PushJob {
  request_id: string;
  app_language: string;
  seconds_left: number;
  tokens: string[];
}

/** The parts of the Firebase service account file that are needed. */
export interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

// No name and no mood: a locked screen can be read by anyone nearby.
const TEXT: Record<string, string> = {
  bn: 'একটা কল আসছে। ধরতে চাইলে খুলুন।',
  hi: 'एक कॉल आ रही है। उठाने के लिए खोलें।',
  en: 'A call is coming in. Open to answer.',
};

/** The message for one phone, in the format of the FCM HTTP v1 API. */
export function buildMessage(job: PushJob, token: string) {
  return {
    message: {
      token,
      data: { type: 'incoming', request_id: job.request_id },
      android: {
        priority: 'HIGH',
        // After the ring is over the message is worthless, so it expires.
        ttl: `${Math.max(1, Math.floor(job.seconds_left))}s`,
        notification: {
          title: 'VOXORA',
          body: TEXT[job.app_language] ?? TEXT.en,
          // MainActivity.kt creates this channel with the ringtone.
          channel_id: 'incoming_calls',
          tag: 'incoming',
          notification_priority: 'PRIORITY_MAX',
        },
      },
    },
  };
}

function base64Url(data: Uint8Array | string): string {
  const bytes = typeof data === 'string' ? new TextEncoder().encode(data) : data;
  let binary = '';
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
}

/** The signed statement that Google exchanges for an access token. */
export async function signedAssertion(account: ServiceAccount, nowSeconds: number) {
  const header = base64Url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claims = base64Url(JSON.stringify({
    iss: account.client_email,
    scope: 'https://www.googleapis.com/auth/firebase.messaging',
    aud: 'https://oauth2.googleapis.com/token',
    iat: nowSeconds,
    exp: nowSeconds + 3600,
  }));
  const pem = account.private_key.replace(/-----[^-]+-----/g, '').replace(/\s/g, '');
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    'pkcs8', der, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign'],
  );
  const signature = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(`${header}.${claims}`),
  );
  return `${header}.${claims}.${base64Url(new Uint8Array(signature))}`;
}

async function accessToken(account: ServiceAccount, fetcher: typeof fetch) {
  const reply = await fetcher('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: await signedAssertion(account, Math.floor(Date.now() / 1000)),
    }).toString(),
  });
  if (!reply.ok) throw new Error(`Google sign-in failed: ${reply.status}`);
  return (await reply.json()).access_token as string;
}

/** Sends every job. Returns how many went out and which phones are gone. */
export async function sendJobs(
  jobs: PushJob[], account: ServiceAccount, fetcher: typeof fetch = fetch,
): Promise<{ sent: number; failed: number; deadTokens: string[] }> {
  const result = { sent: 0, failed: 0, deadTokens: [] as string[] };
  if (jobs.length === 0) return result;
  const bearer = await accessToken(account, fetcher);
  const url = `https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`;
  await Promise.all(jobs.flatMap((job) => job.tokens.map(async (token) => {
    try {
      const reply = await fetcher(url, {
        method: 'POST',
        headers: { Authorization: `Bearer ${bearer}`, 'Content-Type': 'application/json' },
        body: JSON.stringify(buildMessage(job, token)),
      });
      if (reply.ok) {
        result.sent++;
        return;
      }
      result.failed++;
      // "Unregistered" is the only answer that means the app is really gone.
      const text = await reply.text();
      if (text.includes('UNREGISTERED')) result.deadTokens.push(token);
    } catch {
      result.failed++;
    }
  })));
  return result;
}
