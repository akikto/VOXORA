// Supabase Edge Function. Gives a phone in a call a password for a TURN relay
// that someone else runs. The app calls it when ice_servers() says "managed".
//
// Secrets to set, for one of the two:
//   Cloudflare (a new password for every call, needs a payment card)
//     TURN_KEY_ID         the Turn Token ID of the TURN key
//     TURN_KEY_API_TOKEN  its API Token
//   Metered (500 MB a month without a card, 20 GB with one, for testing)
//     METERED_URL         https://<app>.metered.live/api/v1/turn/credentials?apiKey=<key>
// When both are there, Cloudflare is used.
//
// Metered needs up to two minutes before a new password works, so it cannot
// make one for each call. All calls share one password, which stays valid until
// it is replaced in their dashboard.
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
  // Cloudflare wraps the list in an object, Metered sends the list itself.
  const raw = Array.isArray(reply)
    ? reply
    : (reply as { iceServers?: unknown } | null)?.iceServers;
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

type Relay = { name: string; ask: (ttl: number) => Promise<Response> };

/// The relay whose secrets are set, or null.
function chooseRelay(): Relay | null {
  const keyId = Deno.env.get('TURN_KEY_ID')?.trim();
  const token = Deno.env.get('TURN_KEY_API_TOKEN')?.trim();
  if (keyId && token) {
    return {
      name: 'cloudflare',
      ask: (ttl) =>
        fetch(
          `https://rtc.live.cloudflare.com/v1/turn/keys/${encodeURIComponent(keyId)}/credentials/generate-ice-servers`,
          {
            method: 'POST',
            headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
            // Nothing about the person goes to the relay.
            body: JSON.stringify({ ttl }),
          },
        ),
    };
  }
  // Copied from a code example, so quotes may have come along.
  const address = Deno.env.get('METERED_URL')?.trim().replace(/^["'`]|["'`;]+$/g, '');
  if (address && /^https:\/\/[\w-]+\.metered\.live\/api\/v1\/turn\/credentials\?apiKey=\w+/.test(address)) {
    return { name: 'metered', ask: () => fetch(address) };
  }
  return null;
}

async function handle(request: Request): Promise<Response> {
  const relay = chooseRelay();
  if (request.method === 'GET') {
    return json({ secrets_set: relay !== null, relay: relay?.name ?? null });
  }
  if (request.method !== 'POST') return json({ error: 'use POST' }, 405);

  const person = request.headers.get('Authorization');
  const call = (await request.json().catch(() => null))?.call;
  if (!person) return json({ error: 'sign in first' }, 401);
  if (typeof call !== 'string' || !uuid.test(call)) return json({ error: 'no such call' }, 400);
  if (!relay) {
    console.error('No relay secrets are set, or METERED_URL is not a Metered address');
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

  const reply = await relay.ask(ticket.ttl);
  if (!reply.ok) {
    console.error(`${relay.name} answered ${reply.status}`);
    return json({ error: `the relay refused (${reply.status})` }, 502);
  }
  const servers = usable(await reply.json(), relayOnly);
  if (!servers.some((server) => server.credential)) {
    console.error(`${relay.name} sent no relay`);
    return json({ error: 'the relay sent nothing to use' }, 502);
  }
  return json({ servers, relay_only: relayOnly });
}

Deno.serve(async (request: Request) => {
  try {
    return await handle(request);
  } catch (error) {
    // Only the kind of error: the text could hold an address with a key in it.
    console.error(error instanceof Error ? error.name : 'unknown error');
    return json({ error: 'the relay could not be reached' }, 502);
  }
});
