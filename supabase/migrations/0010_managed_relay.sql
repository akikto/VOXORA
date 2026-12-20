-- VOXORA: sound through Cloudflare's TURN relay.
--
-- The passwords of our own TURN server are made inside the database, in
-- ice_servers(). Cloudflare makes them itself, when it is asked with a secret
-- token. The Edge Function "call-servers" holds that token and asks.
--
--   1. The app calls ice_servers() as before. With the managed relay on, the
--      answer says "managed" and holds no servers.
--   2. The app then calls the Edge Function. The function asks relay_ticket(),
--      as the person themselves, whether they are in this call. Only then does
--      it ask Cloudflare for a password.
--
-- Nothing changes until the relay is switched on (docs/TURN_SETUP.md):
--   update public.call_config set value = 'cloudflare' where key = 'relay_provider';
--   update public.call_config set value = 'true' where key = 'relay_only';
--
-- Run after 0001 to 0009. It can safely be run twice.
--
-- To undo: switch it off by setting relay_provider to ''. Version 0.9.5 of
-- the app also works without this file.

insert into public.call_config (key, value) values ('relay_provider', '')
  on conflict (key) do nothing;

insert into public.matching_config (key, value) values
  -- How long a relay password lives. The phone that was called keeps its first
  -- password for the whole call, so this is also the longest call.
  ('relay_ttl_seconds', 21600),
  -- A phone asks again at every reconnect. This stops a changed app from
  -- collecting passwords.
  ('relay_tickets_per_call', 200)
  on conflict (key) do nothing;

alter table public.calls add column if not exists relay_tickets int not null default 0;

-- May this person have a relay password for this call?
create or replace function public.relay_ticket(call uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); c public.calls;
begin
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  select * into c from public.calls
   where id = call and (caller_id = uid or callee_id = uid);
  if c.id is null then raise exception 'no such call' using errcode = '42501'; end if;
  if not exists (select 1 from public.call_config
                  where key = 'relay_provider' and value = 'cloudflare') then
    raise exception 'calling is not set up on the server';
  end if;
  update public.calls set relay_tickets = relay_tickets + 1
   where id = c.id and ended_at is null
     and relay_tickets < public.cfg('relay_tickets_per_call');
  if not found then
    if exists (select 1 from public.calls where id = c.id and ended_at is not null) then
      raise exception 'this call has ended';
    end if;
    raise exception 'too many tries in one call';
  end if;
  return jsonb_build_object(
    'ttl', public.cfg('relay_ttl_seconds'),
    'relay_only', coalesce((select value <> 'false' from public.call_config
                             where key = 'relay_only'), true));
end $$;

-- The same as in 0005, with the managed relay added.
create or replace function public.ice_servers(call uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid(); c public.calls;
  stun text; turn text; secret text; relay boolean;
  expiry bigint; uname text; servers jsonb := '[]'::jsonb;
begin
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  select * into c from public.calls
   where id = call and (caller_id = uid or callee_id = uid);
  if c.id is null then raise exception 'no such call' using errcode = '42501'; end if;
  if c.ended_at is not null then raise exception 'this call has ended'; end if;

  select value into stun   from public.call_config where key = 'stun_urls';
  select value into turn   from public.call_config where key = 'turn_urls';
  select value into secret from public.call_config where key = 'turn_secret';
  select value = 'true' into relay from public.call_config where key = 'relay_only';

  if exists (select 1 from public.call_config
              where key = 'relay_provider' and value = 'cloudflare') then
    return jsonb_build_object('managed', true, 'servers', '[]'::jsonb,
      'relay_only', coalesce(relay, true));
  end if;

  if coalesce(stun, '') <> '' and not coalesce(relay, true) then
    servers := servers || jsonb_build_array(jsonb_build_object(
      'urls', to_jsonb(string_to_array(stun, ','))));
  end if;
  if coalesce(turn, '') <> '' and coalesce(secret, '') <> '' then
    expiry := extract(epoch from now())::bigint + public.cfg('turn_ttl_seconds');
    uname := expiry::text || ':' || uid::text;
    servers := servers || jsonb_build_array(jsonb_build_object(
      'urls', to_jsonb(string_to_array(turn, ',')),
      'username', uname,
      'credential', encode(extensions.hmac(uname, secret, 'sha1'), 'base64')));
  end if;
  -- Relay only without a relay, or no server at all, can never carry sound.
  if jsonb_array_length(servers) = 0 then
    raise exception 'calling is not set up on the server';
  end if;
  return jsonb_build_object('servers', servers, 'relay_only', coalesce(relay, true));
end $$;

revoke all on function public.relay_ticket(uuid), public.ice_servers(uuid)
  from public, anon, authenticated;
grant execute on function public.relay_ticket(uuid), public.ice_servers(uuid)
  to authenticated;
