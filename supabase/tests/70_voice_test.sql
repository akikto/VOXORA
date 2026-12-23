-- Tests for 0005: signaling, sound state, connected time, lost sound, TURN.
-- People: 701 Caller, 702 Receiver, 703 Outsider.
-- Inside one DO block now() does not move, so times can be checked exactly.

create function t.voice_fresh() returns void language plpgsql as $$
begin
  perform t.sys();
  perform t.end_calls();
  delete from public.push_outbox;
  delete from public.match_attempts;
  delete from public.match_requests;
  update public.presence set online = false, activity = 'idle', available_since = null,
         last_heartbeat = now(), missed_rings = 0;
  update public.matching_config set value = 300 where key = 'signal_limit_per_call';
  update public.call_config set value = '' where key in ('stun_urls', 'turn_urls', 'turn_secret');
  update public.call_config set value = 'true' where key = 'relay_only';
end $$;

-- Person 602 goes online, 601 searches, 602 answers. Returns the call.
create function t.make_call() returns uuid language plpgsql as $$
declare rid uuid; cid uuid;
begin
  perform t.voice_fresh();
  perform t.act(t.u(702)); perform public.set_presence(true);
  perform t.act(t.u(701)); rid := public.start_search(p_mood => 'heart');
  perform t.act(t.u(702)); cid := public.respond_to_request(rid, true);
  perform t.sys();
  return cid;
end $$;

create function t.media(uid uuid, call uuid, state text) returns void language plpgsql as $$
begin
  perform t.act(uid); perform public.report_media(call, state); perform t.sys();
end $$;

create function t.me_sync(uid uuid) returns jsonb language plpgsql as $$
declare out jsonb;
begin
  perform t.act(uid); out := public.sync_matching(); perform t.sys();
  return out;
end $$;

do $$
declare n int;
begin
  insert into auth.users (id) select t.u(i) from generate_series(701, 703) i;
  for n in 701..703 loop
    perform t.act(t.u(n));
    perform public.create_profile('Voice ' || n, '26-35', true, 'v1', 'bn');
  end loop;
  perform t.sys();
  perform t.fund(array[t.u(701), t.u(702), t.u(703)], 50000);
  -- An hour on the line costs 60 rupees; the limit must not get in the way here.
  update public.wallets set daily_limit_paise = 100000 where user_id in (t.u(701), t.u(702));
end $$;

-- --------------------------------------------------------------- Signaling
do $$
declare a uuid := t.u(701); b uuid := t.u(702); x uuid := t.u(703);
        cid uuid; id1 bigint; id2 bigint; id3 bigint; rows int; seen record;
begin
  cid := t.make_call();
  perform t.ok(cid is not null, 'set-up: a call is running');

  perform t.act(a);
  id1 := public.send_signal(cid, 'offer', '{"sdp":"v=0 offer"}');
  perform t.ok(id1 is not null, 'the caller can send the offer');
  perform t.fails(format($q$select public.send_signal(%L, 'answer', '{"sdp":"x"}')$q$, cid),
    '%not yours%', 'the caller cannot answer their own offer');
  perform t.act(b);
  perform t.fails(format($q$select public.send_signal(%L, 'offer', '{"sdp":"x"}')$q$, cid),
    '%not yours%', 'the receiver cannot make the offer');
  id2 := public.send_signal(cid, 'answer', '{"sdp":"v=0 answer"}');
  id3 := public.send_signal(cid, 'candidate', '{"candidate":"candidate:1 1 udp 1 10.0.0.1 9 typ host"}');
  perform t.ok(id2 > id1 and id3 > id2, 'messages are numbered in order');
  perform t.act(a);
  perform public.send_signal(cid, 'candidate', '{"candidate":"candidate:2"}');

  -- Each person reads only what the other one sent.
  select count(*) into rows from public.poll_signals(cid);
  perform t.ok(rows = 2, 'the caller reads the 2 messages from the receiver');
  select count(*) into rows from public.poll_signals(cid, id2);
  perform t.ok(rows = 1, 'a message already seen is not sent again');
  select * into seen from public.poll_signals(cid) order by id limit 1;
  perform t.ok(seen.kind = 'answer' and seen.payload ->> 'sdp' = 'v=0 answer', 'the messages arrive unchanged and in order');
  perform t.act(b);
  select count(*) into rows from public.poll_signals(cid);
  perform t.ok(rows = 2, 'the receiver reads the offer and the candidate of the caller');
  perform t.ok(not exists (select 1 from public.poll_signals(cid) p where p.id in (id2, id3)),
    'and never their own messages');

  -- Strangers and bad input
  perform t.act(x);
  perform t.fails(format($q$select public.send_signal(%L, 'candidate', '{}')$q$, cid),
    '%no such call%', 'a stranger cannot send a message into the call');
  perform t.fails(format('select * from public.poll_signals(%L)', cid),
    '%no such call%', 'a stranger cannot read the messages');
  perform t.fails(format('select public.ice_servers(%L)', cid), '%no such call%', 'a stranger gets no TURN password');
  perform t.fails(format($q$select public.report_media(%L, 'connected')$q$, cid),
    '%no such call%', 'a stranger cannot report sound for the call');
  perform t.act(a);
  perform t.fails(format($q$select public.send_signal(%L, 'bye', '{}')$q$, cid),
    '%unknown message kind%', 'only offer, answer and candidate exist');
  perform t.fails(format($q$select public.send_signal(%L, 'candidate', %L::jsonb)$q$, cid,
      json_build_object('x', repeat('x', 20000))::text),
    '%too large%', 'a message over 16 KB is refused');
  perform t.fails(format($q$select public.send_signal(%L, 'candidate', null)$q$, cid),
    '%too large%', 'an empty payload is refused');
  perform t.fails('select * from public.call_signals', '%permission denied%', 'signals cannot be read directly');
  perform t.fails('insert into public.call_signals (call_id, sender_id, kind, payload) select id, caller_id, ''offer'', ''{}'' from public.calls',
    '%permission denied%', 'signals cannot be written directly');
  perform t.sys();
  execute 'set local role anon';
  perform t.fails(format($q$select public.send_signal(%L, 'candidate', '{}')$q$, cid),
    '%permission denied%', 'signed-out visitors cannot signal');
  perform t.sys();

  -- A call may use only so many messages
  update public.matching_config set value = 4 where key = 'signal_limit_per_call';
  perform t.act(a);
  perform t.fails(format($q$select public.send_signal(%L, 'candidate', '{}')$q$, cid),
    '%too many%', 'a call cannot use up unlimited messages');
  perform t.sys();
  update public.matching_config set value = 300 where key = 'signal_limit_per_call';

  -- Ending the call clears the messages, which hold IP addresses.
  perform t.ok((select count(*) from public.call_signals where call_id = cid) = 4, 'set-up: 4 messages are stored');
  perform t.act(a); perform public.end_call(cid); perform t.sys();
  perform t.ok((select count(*) from public.call_signals where call_id = cid) = 0, 'ending the call deletes every message');
  perform t.act(a);
  perform t.ok(public.send_signal(cid, 'candidate', '{}') is null, 'a late message after the end is dropped');
  perform t.ok((select count(*) from public.poll_signals(cid)) = 0, 'and nothing is left to read');
  perform t.fails(format('select public.ice_servers(%L)', cid), '%has ended%', 'no TURN password for a finished call');
  perform t.sys();
  perform t.ok((select count(*) from public.call_signals where call_id = cid) = 0, 'nothing was stored by the late message');
end $$;

-- ------------------------------------------------------------ Sound and time
do $$
declare a uuid := t.u(701); b uuid := t.u(702); cid uuid; s jsonb; c public.calls;
begin
  cid := t.make_call();
  s := t.me_sync(a) -> 'call';
  perform t.ok((s ->> 'caller')::boolean and not (s ->> 'connected')::boolean and (s ->> 'connected_seconds')::int = 0,
    'a new call: the caller is told they started it, not connected, no time counted');
  s := t.me_sync(b) -> 'call';
  perform t.ok(not (s ->> 'caller')::boolean, 'the receiver is told they did not start it');

  perform t.media(a, cid, 'connecting');
  perform t.media(a, cid, 'connected');
  perform t.ok(not (t.me_sync(a) -> 'call' ->> 'connected')::boolean and (select media_since is null from public.calls where id = cid),
    'sound on one phone only is not a connected call');
  perform t.media(b, cid, 'connected');
  select * into c from public.calls where id = cid;
  perform t.ok(c.media_since is not null and c.connected_at is not null, 'sound on both phones starts the clock');
  perform t.ok((t.me_sync(b) -> 'call' ->> 'connected')::boolean, 'both phones are told the call is connected');

  -- 30 seconds go by, counted by the server.
  update public.calls set media_since = now() - interval '30 seconds', connected_at = now() - interval '30 seconds' where id = cid;
  perform t.ok((t.me_sync(a) -> 'call' ->> 'connected_seconds')::int = 30, 'the server counts the seconds that had sound');

  -- Sound is lost on one side: the time so far is kept and the clock stops.
  perform t.media(b, cid, 'reconnecting');
  select * into c from public.calls where id = cid;
  perform t.ok(c.media_since is null and c.connected_seconds = 30 and c.media_lost_at is not null,
    'lost sound stops the clock and keeps the 30 seconds');
  perform t.ok(not (t.me_sync(a) -> 'call' ->> 'connected')::boolean and (t.me_sync(a) -> 'call' ->> 'connected_seconds')::int = 30,
    'the phones see not connected, 30 seconds');

  -- It comes back: the clock runs again, the first connection time stays.
  perform t.media(b, cid, 'connected');
  select * into c from public.calls where id = cid;
  perform t.ok(c.media_since is not null and c.media_lost_at is null and c.connected_at = now() - interval '30 seconds',
    'recovered sound restarts the clock and keeps the first connection time');

  -- Ending adds the running stretch, rounded down, once only.
  update public.calls set media_since = now() - interval '9.9 seconds' where id = cid;
  perform t.act(a); perform public.end_call(cid); perform public.end_call(cid); perform t.sys();
  select * into c from public.calls where id = cid;
  perform t.ok(c.connected_seconds = 39 and c.media_since is null and c.end_reason = 'hangup',
    'the end adds the 9 whole seconds that were running (30 + 9) and ending twice changes nothing');

  -- Bad input and late reports
  cid := t.make_call();
  perform t.act(a);
  perform t.fails(format($q$select public.report_media(%L, 'new')$q$, cid), '%unknown media state%', 'only real states are accepted');
  perform t.fails(format($q$select public.report_media(%L, 'happy')$q$, cid), '%unknown media state%', 'an invented state is refused');
  perform t.sys();
  perform t.media(a, cid, 'connected'); perform t.media(b, cid, 'connected');
  update public.calls set media_since = now() - interval '12 seconds' where id = cid;
  perform t.act(b); perform public.end_call(cid); perform t.sys();
  perform t.media(a, cid, 'failed');
  select * into c from public.calls where id = cid;
  perform t.ok(c.connected_seconds = 12 and c.caller_media = 'connected', 'a report after the end changes nothing');
end $$;

-- --------------------------------------------------- Calls that go wrong
do $$
declare a uuid := t.u(701); b uuid := t.u(702); cid uuid; c public.calls; s jsonb;
begin
  -- Never any sound
  cid := t.make_call();
  update public.calls set started_at = now() - interval '44 seconds' where id = cid;
  perform public.sweep_voice();
  perform t.ok((select ended_at is null from public.calls where id = cid), 'a call is given 45 seconds to get sound');
  update public.calls set started_at = now() - interval '46 seconds' where id = cid;
  perform public.sweep_voice();
  select * into c from public.calls where id = cid;
  perform t.ok(c.ended_at is not null and c.end_reason = 'not_connected' and c.connected_seconds = 0,
    'a call that never got sound ends with nothing counted');
  perform t.ok(t.activity_of(a) = 'idle' and t.activity_of(b) = 'idle', 'and both people are free again');

  -- Sound on one side only still times out
  cid := t.make_call();
  perform t.media(a, cid, 'connected');
  update public.calls set started_at = now() - interval '50 seconds' where id = cid;
  perform public.sweep_voice();
  perform t.ok((select end_reason from public.calls where id = cid) = 'not_connected', 'sound on one phone is not enough');

  -- A call that had sound is not cut by the first rule
  cid := t.make_call();
  perform t.media(a, cid, 'connected'); perform t.media(b, cid, 'connected');
  update public.calls set started_at = now() - interval '1 hour', media_since = now() - interval '1 hour' where id = cid;
  perform public.sweep_voice();
  perform t.ok((select ended_at is null from public.calls where id = cid), 'a long call with sound is left alone');

  -- Sound lost: 20 seconds to come back
  perform t.media(b, cid, 'failed');
  update public.calls set media_lost_at = now() - interval '19 seconds' where id = cid;
  perform public.sweep_voice();
  perform t.ok((select ended_at is null from public.calls where id = cid), 'lost sound gets 20 seconds to come back');
  update public.calls set media_lost_at = now() - interval '21 seconds' where id = cid;
  perform public.sweep_voice();
  select * into c from public.calls where id = cid;
  perform t.ok(c.ended_at is not null and c.end_reason = 'lost' and c.connected_seconds = 3600,
    'sound lost for good ends the call and keeps the time that had sound');

  -- Sound that comes back in time is never cut
  cid := t.make_call();
  perform t.media(a, cid, 'connected'); perform t.media(b, cid, 'connected');
  perform t.media(a, cid, 'reconnecting');
  update public.calls set media_lost_at = now() - interval '15 seconds' where id = cid;
  perform t.media(a, cid, 'connected');
  update public.calls set connected_at = now() - interval '5 minutes' where id = cid;
  perform public.sweep_voice();
  perform t.ok((select ended_at is null from public.calls where id = cid), 'sound that came back is not cut');

  -- The app's own poll runs the voice sweeper too.
  cid := t.make_call();
  update public.calls set started_at = now() - interval '2 minutes' where id = cid;
  perform t.sweep_now();
  s := t.me_sync(a);
  perform t.ok(s -> 'call' = 'null', 'the poll itself ends a call that never got sound');
  perform t.ok((select end_reason from public.calls where id = cid) = 'not_connected', 'with the right reason');
end $$;

-- ------------------------------------------------- Pausing an account mid-call
do $$
declare a uuid := t.u(701); b uuid := t.u(702); cid uuid; c public.calls;
begin
  cid := t.make_call();
  perform t.media(a, cid, 'connected'); perform t.media(b, cid, 'connected');
  update public.calls set media_since = now() - interval '20 seconds' where id = cid;
  perform t.act(b); perform public.send_signal(cid, 'candidate', '{}'); perform t.sys();
  update public.profiles set status = 'suspended' where id = b;
  select * into c from public.calls where id = cid;
  perform t.ok(c.ended_at is not null and c.end_reason = 'account_paused' and c.connected_seconds = 20,
    'suspending someone ends their call and keeps the time that had sound');
  perform t.ok(t.activity_of(a) = 'idle', 'and frees the other person');
  perform t.ok((select count(*) from public.call_signals where call_id = cid) = 0, 'and clears the messages');
  update public.profiles set status = 'active' where id = b;

  cid := t.make_call();
  update public.profiles set status = 'restricted' where id = a;
  perform t.ok((select end_reason from public.calls where id = cid) = 'account_paused',
    'restricting the caller ends the call as well');
  update public.profiles set status = 'active' where id = a;
end $$;

-- ------------------------------------------------------------ TURN passwords
create table t.turn_check (username text, credential text, secret text, at timestamptz);

do $$
declare a uuid := t.u(701); b uuid := t.u(702); cid uuid; j jsonb; ja jsonb; jb jsonb;
        srv jsonb; expiry bigint;
begin
  cid := t.make_call();
  perform t.act(a);
  perform t.fails(format('select public.ice_servers(%L)', cid), '%not set up%', 'with nothing set up there is no TURN password');
  perform t.sys();

  update public.call_config set value = 'stun:s.example.org:3478' where key = 'stun_urls';
  update public.call_config set value = 'turn:t.example.org:443?transport=tcp,turns:t.example.org:5349' where key = 'turn_urls';
  update public.call_config set value = 'topsecret' where key = 'turn_secret';

  perform t.act(a); ja := public.ice_servers(cid);
  perform t.act(b); jb := public.ice_servers(cid);
  perform t.sys();
  perform t.ok((ja ->> 'relay_only')::boolean and jsonb_array_length(ja -> 'servers') = 1,
    'with relay only, the caller gets just the TURN server and no STUN server');
  srv := ja -> 'servers' -> 0;
  perform t.ok(jsonb_array_length(srv -> 'urls') = 2 and srv -> 'urls' ->> 1 = 'turns:t.example.org:5349',
    'both TURN addresses are listed');
  expiry := split_part(srv ->> 'username', ':', 1)::bigint;
  perform t.ok(expiry between extract(epoch from now())::bigint + 3590 and extract(epoch from now())::bigint + 3610
               and split_part(srv ->> 'username', ':', 2) = a::text,
    'the user name is "expiry:person" with a one hour expiry');
  perform t.ok(srv ->> 'credential' = encode(extensions.hmac(srv ->> 'username', 'topsecret', 'sha1'), 'base64'),
    'the password is the HMAC-SHA1 of the user name, as coturn expects');
  perform t.ok(split_part(jb -> 'servers' -> 0 ->> 'username', ':', 2) = b::text
               and jb -> 'servers' -> 0 ->> 'credential' <> srv ->> 'credential',
    'each person gets their own password');
  perform t.ok(position('topsecret' in ja::text) = 0, 'the secret itself is never in the answer');
  insert into t.turn_check values (srv ->> 'username', srv ->> 'credential', 'topsecret', now());

  update public.call_config set value = 'false' where key = 'relay_only';
  perform t.act(a); j := public.ice_servers(cid); perform t.sys();
  perform t.ok(not (j ->> 'relay_only')::boolean and jsonb_array_length(j -> 'servers') = 2
               and j -> 'servers' -> 0 -> 'urls' ->> 0 = 'stun:s.example.org:3478',
    'with relay only off a STUN server is added');

  update public.call_config set value = '' where key = 'turn_secret';
  update public.call_config set value = 'true' where key = 'relay_only';
  perform t.act(a);
  perform t.fails(format('select public.ice_servers(%L)', cid), '%not set up%',
    'relay only without a working TURN server is refused, not silently opened up');
  perform t.fails('select * from public.call_config', '%permission denied%', 'the TURN secret cannot be read by anyone using the app');
  perform t.sys();
  update public.call_config set value = '' where key in ('stun_urls', 'turn_urls', 'turn_secret');
end $$;

-- ------------------------------------------------------------------ Privacy
do $$
declare names text;
begin
  perform t.ok(not exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and column_name ~* '(phone|mobile|msisdn|whatsapp|contact_no|ip_address|\mip\M)'),
    'no phone number or IP address column anywhere');
  select string_agg(p.proname, ',' order by p.proname) into names
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.prosrc ilike '%call_signals%';
  -- tidy_old_rows (0013) only deletes leftovers and returns a count.
  perform t.ok(names = 'call_signals_clear,poll_signals,send_signal,tidy_old_rows',
    'only the signaling functions and the tidy-up touch the messages, so staff have no way to read them (found: ' || names || ')');
  perform t.ok((select prosrc from pg_proc where proname = 'tidy_old_rows') !~* 'select[^;]*payload',
    'the tidy-up never reads a message');
  perform t.ok(not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                            where n.nspname = 'public' and p.proname like 'admin\_%' and p.prosrc ilike '%turn_secret%'),
    'no admin function can touch the TURN secret');
end $$;
