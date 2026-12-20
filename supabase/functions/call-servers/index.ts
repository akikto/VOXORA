// Supabase Edge Function. Gives a phone in a call a short-lived password for
// Cloudflare's TURN relay. The app calls it when ice_servers() says "managed".
//
// Secrets to set:
//   TURN_KEY_ID         the Turn Token ID of the TURN key in Cloudflare
//   TURN_KEY_API_TOKEN  its API Token
// SUPABASE_URL and SUPABASE_ANON_KEY are provided by Supabase.
//
// Turn "Verify JWT with legacy secret" OFF for this function. The database
// checks who is asking, in relay_ticket(): nobody gets a password without
// being signed in and being one of the two people in a call that is going on.
//
// Opened in a browser it only says whether both secrets are there.

type IceServer = { urls: string[]; username?: string; credential?: string };

const json = (body: unknown, status = 200): Response =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
  });

const uuid = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;

/// Keeps what a phone can use. With relay only a STUN address has no use, and
/// port 53 is blocked on many networks, where trying it only costs time.
export function usable(reply: unknown, relayOnly: boolean): IceServer[] {
  const raw = (reply as { iceServers?: unknown } | null)?.iceServers;
  const rows = Array.isArray(raw) ? raw : raw ? [raw] : [];
  const servers: IceServer[] = [];
  for (const row of rows) {
    const urls = [row?.urls ?? []].flat().filter((url: unknown): url is string =>
      typeof url === 'string' && !/:53(\?|$)/.test(url) &&
      !(relayOnly && url.startsWith('stun'))
    );
    if (urls.length === 0) continue;
    servers.push(
      row.username && row.credential
        ? { urls, username: row.username, credential: row.credential }
        : { urls },
    );
  }
  return servers;
}

async function handle(request: Request): Promise<Response> {
  const keyId = Deno.env.get('TURN_KEY_ID')?.trim();
  const token = Deno.env.get('TURN_KEY_API_TOKEN')?.trim();
  if (request.method === 'GET') return json({ secrets_set: Boolean(keyId && token) });
  if (request.method !== 'POST') return json({ error: 'use POST' }, 405);

  const person = request.headers.get('Authorization');
  const call = (await request.json().catch(() => null))?.call;
  if (!person) return json({ error: 'sign in first' }, 401);
  if (typeof call !== 'string' || !uuid.test(call)) return json({ error: 'no such call' }, 400);
  if (!keyId || !token) {
    console.error('TURN_KEY_ID or TURN_KEY_API_TOKEN is not set');
    return json({ error: 'calling is not set up on the server' }, 503);
  }

  // Asked with the person's own sign-in, so the database decides.
  const ticketReply = await fetch(`${Deno.env.get('SUPABASE_URL')}/rest/v1/rpc/relay_ticket`, {
    method: 'POST',
    headers: {
      apikey: request.headers.get('apikey') ?? Deno.env.get('SUPABASE_ANON_KEY') ?? '',
      Authorization: person,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ call }),
  });
  if (!ticketReply.ok) {
    const why = (await ticketReply.json().catch(() => null))?.message;
    return json({ error: typeof why === 'string' ? why : 'refused' }, 403);
  }
  const ticket = (await ticketReply.json()) as { ttl: number; relay_only: boolean };
  const relayOnly = ticket.relay_only !== false;

  const reply = await fetch(
    `https://rtc.live.cloudflare.com/v1/turn/keys/${encodeURIComponent(keyId)}/credentials/generate-ice-servers`,
    {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      // Nothing about the person goes to Cloudflare.
      body: JSON.stringify({ ttl: ticket.ttl }),
    },
  );
  if (!reply.ok) {
    console.error(`Cloudflare answered ${reply.status}`);
    return json({ error: `the relay refused (${reply.status})` }, 502);
  }
  const servers = usable(await reply.json(), relayOnly);
  if (!servers.some((server) => server.credential)) {
    console.error('Cloudflare sent no relay');
    return json({ error: 'the relay sent nothing to use' }, 502);
  }
  return json({ servers, relay_only: relayOnly });
}

Deno.serve(async (request: Request) => {
  try {
    return await handle(request);
  } catch (error) {
    console.error(String(error));
    return json({ error: 'the relay could not be reached' }, 502);
  }
});
