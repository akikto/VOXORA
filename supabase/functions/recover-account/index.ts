// Supabase Edge Function. Gives an account back to a new phone that knows the
// account's recovery code (made in Settings, see migration 0012).
//
// The app signs in anonymously first and sends { code } with that sign-in.
// Then:
//   1. claim_recovery() in the database checks the code and counts wrong ones.
//   2. The account gets a hidden sign-in address and a new random password
//      that nobody sees. Supabase ends every older sign-in when the password
//      changes, so the old phone is signed out.
//   3. The function signs in with it. Nothing changes the account after this,
//      because a second password change would sign the new phone out too.
//   4. The new phone gets the sign-in and keeps the same account: same name,
//      wallet, history and block list.
//
// Needs the Email sign-in method turned on in Authentication (it is on in a new
// project); no email is ever sent. SUPABASE_URL, SUPABASE_ANON_KEY and
// SUPABASE_SERVICE_ROLE_KEY are provided by Supabase. Turn "Verify JWT with
// legacy secret" OFF for this function: it checks the sign-in itself.

const json = (body: unknown, status = 200): Response =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
  });

/// A code as typed by a person, before the database looks at it. Only its
/// shape is checked here.
export function cleanCode(raw: unknown): string | null {
  if (typeof raw !== 'string') return null;
  const letters = raw.toUpperCase().replace(/[^A-Z0-9]/g, '').replace(/^VOX/, '');
  return /^[2-9A-HJ-NP-Z]{12}$/.test(letters) ? `VOX-${letters}` : null;
}

function randomPassword(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  return Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');
}

async function handle(request: Request): Promise<Response> {
  if (request.method !== 'POST') return json({ error: 'use POST' }, 405);
  const base = Deno.env.get('SUPABASE_URL');
  const anon = Deno.env.get('SUPABASE_ANON_KEY') ?? '';
  const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  const person = request.headers.get('Authorization');
  if (!person) return json({ error: 'sign in first' }, 401);
  const code = cleanCode((await request.json().catch(() => null))?.code);
  if (!code) return json({ error: 'wrong code' }, 400);

  const asAdmin = { apikey: service, Authorization: `Bearer ${service}`, 'Content-Type': 'application/json' };

  // Who is asking: the new phone's own anonymous sign-in.
  const me = await fetch(`${base}/auth/v1/user`, { headers: { apikey: anon, Authorization: person } });
  const asker = me.ok ? (await me.json())?.id : null;
  if (typeof asker !== 'string') return json({ error: 'sign in first' }, 401);

  const claim = await fetch(`${base}/rest/v1/rpc/claim_recovery`, {
    method: 'POST',
    headers: asAdmin,
    body: JSON.stringify({ p_code: code, p_asker: asker }),
  });
  if (!claim.ok) {
    const why = (await claim.json().catch(() => null))?.message;
    return json({ error: typeof why === 'string' ? why : 'refused' }, 429);
  }
  const owner = await claim.json();
  if (typeof owner !== 'string') return json({ error: 'wrong code' }, 404);

  // A hidden address under a name that can never receive mail. Setting a new
  // password also ends every sign-in the account has, so the old phone is
  // signed out here. The password is random and never shown; the next
  // recovery replaces it again.
  const email = `${owner}@users.voxora.invalid`;
  const password = randomPassword();
  const prepared = await fetch(`${base}/auth/v1/admin/users/${owner}`, {
    method: 'PUT',
    headers: asAdmin,
    body: JSON.stringify({ email, password, email_confirm: true }),
  });
  if (!prepared.ok) {
    console.error(`preparing the account failed: ${prepared.status}`);
    return json({ error: 'the account could not be moved' }, 502);
  }
  // Sent with the service key: Supabase then skips its CAPTCHA check for this
  // sign-in. The new phone already passed that check for its own sign-in.
  const signIn = await fetch(`${base}/auth/v1/token?grant_type=password`, {
    method: 'POST',
    headers: asAdmin,
    body: JSON.stringify({ email, password }),
  });
  if (!signIn.ok) {
    console.error(`signing in failed: ${signIn.status}`);
    return json({ error: 'the account could not be moved' }, 502);
  }
  const session = await signIn.json();
  if (typeof session?.refresh_token !== 'string') {
    return json({ error: 'the account could not be moved' }, 502);
  }

  // Nothing may change the account after this point: a password change would
  // end the new phone's sign-in too. This only makes sure no other sign-in is
  // left over; when it fails, the password change above has already done it.
  const out = await fetch(`${base}/auth/v1/logout?scope=others`, {
    method: 'POST',
    headers: { apikey: anon, Authorization: `Bearer ${session.access_token}` },
  });
  if (!out.ok) console.error(`extra sign-out answered ${out.status}`);

  return json({ refresh_token: session.refresh_token });
}

Deno.serve(async (request: Request) => {
  try {
    return await handle(request);
  } catch (error) {
    console.error(error instanceof Error ? error.name : 'unknown error');
    return json({ error: 'the account could not be moved' }, 502);
  }
});
