-- VOXORA: voice calls (phase P4).
--
-- 0004 connects two people in the database. This file is what the two phones
-- need to put sound between them (docs/VOXORA_MASTER.md, sections 04 and 05):
--   * Signaling: the two phones swap the small WebRTC messages (offer, answer,
--     ICE candidates) through call_signals. Only the two people on the call
--     can write or read them, and they are deleted when the call ends, since
--     candidates hold IP addresses.
--   * TURN: ice_servers() hands out short-lived TURN passwords made from a
--     secret that never leaves the database (coturn "use-auth-secret").
--     "relay only" can be switched on so the two people never see each
--     other's IP address.
--   * Media state: each phone says whether it hears the other. Only when BOTH
--     do is the call "connected", and only that time counts
--     (connected_seconds). Billing (P5) must use connected_seconds and
--     nothing else. Time is added up in whole seconds, rounded down.
--   * A call that never gets sound ends after connect_timeout_seconds. Sound
--     that is lost ends the call after media_grace_seconds.
--   * Pausing an account (suspend, restrict, close) now also ends its call.
--
-- Run after 0001 to 0004. Settings are in matching_config and call_config.
-- The TURN secret and addresses are put in call_config by hand (see README).

create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

-- ---------------------------------------------------------------- Settings

insert into public.matching_config (key, value) values
  ('connect_timeout_seconds', 45),  -- no sound by then: the call ends
  ('media_grace_seconds', 20),      -- sound lost: time to come back
  ('signal_limit_per_call', 300),   -- messages one call may use up
  ('signal_max_bytes', 16384),      -- size of one message
  ('turn_ttl_seconds', 3600);       -- how long a TURN password lives

-- Text settings. Not readable by the app. The secret must never be.
create table public.call_config (
  key   text primary key,
  value text not null default ''
);
insert into public.call_config (key, value) values
  ('stun_urls', ''),     -- comma separated, for example stun:turn.example.com:3478
  ('turn_urls', ''),     -- comma separated, for example turn:turn.example.com:3478?transport=udp,turns:turn.example.com:443?transport=tcp
  ('turn_secret', ''),   -- the same secret as coturn's static-auth-secret
  ('relay_only', 'true');
alter table public.call_config enable row level security;
revoke all on public.call_config from anon, authenticated;

-- ------------------------------------------------------------------ Columns

alter table public.calls drop constraint if exists calls_end_reason_check;
alter table public.calls
  add constraint calls_end_reason_check
  check (end_reason in ('hangup', 'lost', 'not_connected', 'account_paused'));

alter table public.calls
  add column caller_media text not null default 'new'
    check (caller_media in ('new', 'connecting', 'connected', 'reconnecting', 'failed')),
  add column callee_media text not null default 'new'
    check (callee_media in ('new', 'connecting', 'connected', 'reconnecting', 'failed')),
  -- The first moment both phones had sound.
  add column connected_at timestamptz,
  -- Start of the stretch of sound that is running now. Null when there is none.
  add column media_since timestamptz,
  -- When sound was last lost after it had been there.
  add column media_lost_at timestamptz;

-- -------------------------------------------------------------- Signal table

create table public.call_signals (
  id         bigint generated always as identity primary key,
  call_id    uuid not null references public.calls (id) on delete cascade,
  sender_id  uuid not null references public.profiles (id) on delete cascade,
  kind       text not null check (kind in ('offer', 'answer', 'candidate')),
  payload    jsonb not null,
  created_at timestamptz not null default now()
);
create index call_signals_call_idx on public.call_signals (call_id, id);
alter table public.call_signals enable row level security;
revoke all on public.call_signals from anon, authenticated;

-- Candidates hold IP addresses. They go as soon as the call is over.
create function public.call_signals_clear() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.call_signals where call_id = new.id;
  return new;
end $$;
create trigger calls_clear_signals after update of ended_at on public.calls
  for each row when (old.ended_at is null and new.ended_at is not null)
  execute function public.call_signals_clear();

-- ------------------------------------------------- Ending a call, and polling

-- As 0004, and now the running stretch of sound is added to the total.
create or replace function public.finish_call(call uuid, reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare c record;
begin
  -- The stretch of sound that was running counts too, rounded down so the
  -- person is never charged for a part of a second.
  update public.calls
     set ended_at = now(), end_reason = reason,
         connected_seconds = connected_seconds
           + case when media_since is null then 0
                  else floor(extract(epoch from now() - media_since))::int end,
         media_since = null
   where id = call and ended_at is null
  returning caller_id, callee_id into c;
  if c.caller_id is null then return; end if;
  update public.presence
     set activity = 'idle',
         available_since = case when online then now() else null end
   where user_id in (c.caller_id, c.callee_id) and activity = 'busy';
  perform public.dispatch_waiting();
end $$;

-- As 0004, with the voice fields added to the running call. The sweeper for
-- voice runs together with the matching sweeper.
create or replace function public.sync_matching() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  me public.presence;
  account text;
  search jsonb; ring jsonb; talk jsonb;
begin
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  select status into account from public.profiles where id = uid;
  if account is null then raise exception 'no profile yet'; end if;

  insert into public.presence (user_id) values (uid)
  on conflict (user_id) do update set last_heartbeat = now(), missed_rings = 0;

  -- Sweep when it is time, unless matching is busy. A poll never waits for it:
  -- it has already changed a row, and the next poll will do just as well.
  if (select last_sweep < now() - make_interval(secs => public.cfg('sweep_every_seconds'))
        from public.matching_state)
     and pg_try_advisory_xact_lock(7440124) then
    perform public.sweep_matching();
    perform public.sweep_voice();
  end if;

  select * into me from public.presence where user_id = uid;

  select jsonb_build_object(
           'id', r.id, 'status', r.status, 'direct', r.direct,
           'widened', r.widened,
           -- Everyone who fits has been tried and nothing more may be widened.
           'nobody', r.status = 'searching' and r.next_step_at <= now()
                     and public.next_expansion(r) is null,
           'peer_id', p.id, 'peer_name', p.display_name,
           'mood', r.mood, 'advice_topic', r.advice_topic, 'advice_side', r.advice_side)
    into search
    from public.match_requests r
    left join public.profiles p on p.id = r.receiver_id and r.status = 'ringing'
   where r.caller_id = uid
   order by r.created_at desc limit 1;

  select jsonb_build_object(
           'request_id', i.request_id, 'peer_id', i.caller_id, 'peer_name', i.caller_name,
           'mood', i.mood, 'advice_topic', i.advice_topic, 'advice_side', i.advice_side,
           'caller_role', i.caller_role,
           'seconds_left', ceil(extract(epoch from i.ring_expires_at - now()))::int)
    into ring from public.my_incoming() i limit 1;

  select jsonb_build_object(
           'id', c.id, 'peer_id', o.id, 'peer_name', o.display_name,
           'subject_kind', c.subject_kind, 'subject', c.subject,
           'seconds', floor(extract(epoch from now() - c.started_at))::int,
           -- Voice (P4): who started it, whether both phones have sound now,
           -- and the time that counts, by the server's clock.
           'caller', c.caller_id = uid,
           'connected', c.media_since is not null,
           'connected_seconds', c.connected_seconds
             + case when c.media_since is null then 0
                    else floor(extract(epoch from now() - c.media_since))::int end)
    into talk
    from public.calls c
    join public.profiles o
      on o.id = case when c.caller_id = uid then c.callee_id else c.caller_id end
   where (c.caller_id = uid or c.callee_id = uid) and c.ended_at is null
   order by c.started_at desc limit 1;

  return jsonb_build_object('account_status', account, 'online', me.online,
                            'search', search, 'incoming', ring, 'call', talk);
end $$;

-- -------------------------------------------------------- A phone says what it hears

-- Banks the stretch of sound that was running, or starts a new one, whenever
-- the two phones agree or stop agreeing.
create function public.touch_call_media(call uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare c public.calls;
begin
  select * into c from public.calls where id = call and ended_at is null for update;
  if c.id is null then return; end if;
  if c.caller_media = 'connected' and c.callee_media = 'connected' then
    if c.media_since is null then
      update public.calls
         set media_since = now(), connected_at = coalesce(connected_at, now()),
             media_lost_at = null
       where id = call;
    end if;
  elsif c.media_since is not null then
    update public.calls
       set connected_seconds = connected_seconds
             + floor(extract(epoch from now() - media_since))::int,
           media_since = null, media_lost_at = now()
     where id = call;
  end if;
end $$;

create function public.report_media(call uuid, state text) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); c public.calls;
begin
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if state not in ('connecting', 'connected', 'reconnecting', 'failed') then
    raise exception 'unknown media state';
  end if;
  perform public.matching_lock();
  select * into c from public.calls
   where id = call and (caller_id = uid or callee_id = uid);
  if c.id is null then raise exception 'no such call' using errcode = '42501'; end if;
  -- A report that arrives after the call is over is harmless.
  if c.ended_at is not null then return; end if;
  if c.caller_id = uid then
    update public.calls set caller_media = state where id = call;
  else
    update public.calls set callee_media = state where id = call;
  end if;
  perform public.touch_call_media(call);
end $$;

-- ------------------------------------------------------------ Signaling

create function public.send_signal(call uuid, kind text, payload jsonb)
returns bigint language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); c public.calls; new_id bigint;
begin
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  select * into c from public.calls
   where id = call and (caller_id = uid or callee_id = uid);
  if c.id is null then raise exception 'no such call' using errcode = '42501'; end if;
  if c.ended_at is not null then return null; end if;
  if kind not in ('offer', 'answer', 'candidate') then
    raise exception 'unknown message kind';
  end if;
  -- The caller makes the offer and the receiver answers it.
  if (kind = 'offer' and c.caller_id <> uid) or (kind = 'answer' and c.callee_id <> uid) then
    raise exception 'that message is not yours to send';
  end if;
  if payload is null or octet_length(payload::text) > public.cfg('signal_max_bytes') then
    raise exception 'message too large';
  end if;
  if (select count(*) from public.call_signals s where s.call_id = call)
       >= public.cfg('signal_limit_per_call') then
    raise exception 'too many messages for one call' using errcode = '54000';
  end if;
  insert into public.call_signals (call_id, sender_id, kind, payload)
  values (call, uid, kind, payload) returning id into new_id;
  return new_id;
end $$;

-- Only what the OTHER person sent, after the last message already seen.
create function public.poll_signals(call uuid, after_id bigint default 0)
returns table (id bigint, kind text, payload jsonb)
language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if not exists (select 1 from public.calls c
                  where c.id = call and (c.caller_id = uid or c.callee_id = uid)) then
    raise exception 'no such call' using errcode = '42501';
  end if;
  return query
    select s.id, s.kind, s.payload from public.call_signals s
     where s.call_id = call and s.sender_id <> uid and s.id > after_id
     order by s.id limit 100;
end $$;

-- -------------------------------------------------------------- TURN passwords

-- coturn "use-auth-secret": the user name is "expiry:name" and the password is
-- base64(HMAC-SHA1(secret, user name)). The password stops working at expiry.
create function public.ice_servers(call uuid) returns jsonb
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

-- ---------------------------------------------------------------- Sweeper

-- Ends calls that never got sound, and calls whose sound was lost for good.
create function public.sweep_voice() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare r record; never int := 0; lost int := 0;
begin
  for r in select id from public.calls
            where ended_at is null and connected_at is null
              and started_at < now() - make_interval(secs => public.cfg('connect_timeout_seconds')) loop
    perform public.finish_call(r.id, 'not_connected');
    never := never + 1;
  end loop;
  for r in select id from public.calls
            where ended_at is null and media_since is null and media_lost_at is not null
              and media_lost_at < now() - make_interval(secs => public.cfg('media_grace_seconds')) loop
    perform public.finish_call(r.id, 'lost');
    lost := lost + 1;
  end loop;
  return jsonb_build_object('never_connected', never, 'sound_lost', lost);
end $$;

-- A call also ends the moment either person's account is paused (suspended,
-- restricted or closed). Before this, pausing stopped searches and rings but
-- left a running call going.
create function public.profiles_end_call_trigger() returns trigger
language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  for r in select id from public.calls
            where ended_at is null and (caller_id = new.id or callee_id = new.id) loop
    perform public.finish_call(r.id, 'account_paused');
  end loop;
  return new;
end $$;
create trigger profiles_end_call after update of status on public.profiles
  for each row
  when (new.status is distinct from old.status and new.status <> 'active')
  execute function public.profiles_end_call_trigger();

-- ------------------------------------------------------------------- Access

revoke all on function
  public.call_signals_clear(), public.touch_call_media(uuid),
  public.report_media(uuid, text), public.send_signal(uuid, text, jsonb),
  public.poll_signals(uuid, bigint), public.ice_servers(uuid),
  public.sweep_voice(), public.profiles_end_call_trigger()
  from public, anon, authenticated;
grant execute on function
  public.report_media(uuid, text), public.send_signal(uuid, text, jsonb),
  public.poll_signals(uuid, bigint), public.ice_servers(uuid)
  to authenticated;
