-- Tests for 0004: the app's poll, real balance check, favourites, push and
-- lost calls. People: 501 Asha, 502 Bela, 503 Chandan, 504 Dipu.

create function t.sync(uid uuid) returns jsonb language plpgsql as $$
declare out jsonb;
begin
  perform t.act(uid);
  out := public.sync_matching();
  perform t.sys();
  return out;
end $$;

-- Makes the next poll sweep.
create function t.sweep_now() returns void language sql as $$
  update public.matching_state set last_sweep = 'epoch'
$$;

create function t.live_fresh() returns void language plpgsql as $$
begin
  perform t.sys();
  delete from public.push_outbox;
  delete from public.push_devices;
  delete from public.match_attempts;
  delete from public.match_requests;
  perform t.end_calls();
  delete from public.blocks where blocker_id between t.u(500) and t.u(599);
  update public.presence set online = false, activity = 'idle', available_since = null,
         last_heartbeat = now(), missed_rings = 0;
  update public.match_preferences set accepted_moods = '{fun,adda,heart}', talk_role = 'both',
         advice_gives = '{}', advice_takes = '{}', gender = 'unspecified', languages = '{bangla}'
   where user_id between t.u(500) and t.u(599);
end $$;

-- As if the phone had been silent for this many seconds.
create function t.silent(uid uuid, secs int) returns void language sql as $$
  update public.presence set last_heartbeat = now() - make_interval(secs => secs)
   where user_id = uid
$$;

do $$
declare n int;
begin
  insert into auth.users (id) select t.u(i) from generate_series(501, 505) i;
  for n in 501..504 loop
    perform t.act(t.u(n));
    perform public.create_profile('Person ' || n, '26-35', true, 'v1', 'bn');
  end loop;
  perform t.sys();
end $$;

-- ------------------------------------------------------- Search, ring, answer
do $$
declare a uuid := t.u(501); b uuid := t.u(502); s jsonb; call_id uuid;
begin
  perform t.live_fresh();
  s := t.sync(a);
  perform t.ok(s ->> 'account_status' = 'active' and not (s ->> 'online')::boolean
           and s -> 'incoming' = 'null' and s -> 'call' = 'null',
    'a quiet poll says: active, offline, nothing happening');

  perform t.act(b); perform public.set_presence(true);
  perform t.act(a); perform public.start_search(p_mood => 'heart', p_role => 'talk');
  perform t.sys();

  s := t.sync(a);
  perform t.ok(s #>> '{search,status}' = 'ringing' and s #>> '{search,peer_name}' = 'Person 502',
    'the caller sees who is ringing');
  s := t.sync(b);
  perform t.ok(s #>> '{incoming,peer_name}' = 'Person 501' and s #>> '{incoming,mood}' = 'heart'
           and s #>> '{incoming,caller_role}' = 'talk'
           and (s #>> '{incoming,seconds_left}')::int between 1 and 20,
    'the receiver sees name, mood, role and the seconds left');

  perform t.act(b);
  call_id := public.respond_to_request((s #>> '{incoming,request_id}')::uuid, true);
  perform t.sys();
  perform t.ok(call_id is not null, 'answering starts a call');
  perform t.ok(t.sync(a) #>> '{call,id}' = call_id::text
           and t.sync(b) #>> '{call,id}' = call_id::text, 'both polls show the same call');
  s := t.sync(a);
  perform t.ok(s #>> '{call,peer_name}' = 'Person 502' and s #>> '{call,subject}' = 'heart'
           and s #>> '{call,subject_kind}' = 'mood', 'the call says who and about what');

  perform t.act(b); perform public.end_call(call_id);
  perform t.sys();
  perform t.ok(t.sync(a) -> 'call' = 'null', 'when one hangs up the other sees it');
  perform t.ok((select end_reason from public.calls where id = call_id) = 'hangup',
    'the reason is recorded');
  perform t.ok(t.activity_of(a) = 'idle' and t.activity_of(b) = 'idle', 'both are free again');
  perform t.ok((select balance_paise from public.wallets where user_id = a) = 10000
           and (select balance_paise from public.wallets where user_id = b) = 10000,
    'a call that never had sound costs nothing');
end $$;

-- -------------------------------------------------- Nobody, and widening shown
do $$
declare a uuid := t.u(501); s jsonb;
begin
  perform t.live_fresh();
  perform t.act(a);
  perform public.start_search(p_mood => 'heart', p_smart => true,
    p_age => '18-25', p_expansions => '{age}');
  perform t.sys();
  s := t.sync(a);
  perform t.ok(s #>> '{search,status}' = 'searching' and not (s #>> '{search,nobody}')::boolean,
    'at first the search is simply running');
  update public.match_requests set next_step_at = now() - interval '1 second';
  perform t.sweep_now();
  s := t.sync(a);
  perform t.ok(s #> '{search,widened}' = '["age"]' and not (s #>> '{search,nobody}')::boolean,
    'what is being widened is shown');
  update public.match_requests set next_step_at = now() - interval '1 second';
  s := t.sync(a);
  perform t.ok((s #>> '{search,nobody}')::boolean and s #>> '{search,status}' = 'searching',
    'after that it says nobody is free and keeps looking');
end $$;

-- ---------------------------------------------------------- Sweeping by itself
do $$
declare a uuid := t.u(501); b uuid := t.u(502); c uuid := t.u(503); s jsonb;
begin
  perform t.live_fresh();
  perform t.act(b); perform public.set_presence(true);
  perform t.act(a); perform public.start_search(p_mood => 'fun');
  perform t.sys();
  update public.match_requests set ring_expires_at = now() - interval '1 second';
  perform t.sweep_now();
  s := t.sync(c);
  perform t.ok(t.activity_of(b) = 'idle' and t.status_of((select id from public.match_requests)) = 'searching',
    'anyone''s poll clears a missed ring, without a scheduled job');
  perform t.ok((select last_sweep from public.matching_state) = now(), 'the sweep time is kept');
  update public.matching_state set last_sweep = now() - interval '1 second';
  s := t.sync(c);
  perform t.ok((select last_sweep from public.matching_state) = now() - interval '1 second',
    'the next poll does not sweep again straight away');
end $$;

-- ------------------------------------------------------------- Lost and crossed
do $$
declare a uuid := t.u(501); b uuid := t.u(502); r uuid; k uuid;
begin
  perform t.live_fresh();
  perform t.act(b); perform public.set_presence(true);
  perform t.act(a); r := public.start_search(p_mood => 'fun');
  perform t.act(b); k := public.respond_to_request(r, true);
  perform t.sys();
  perform t.silent(a, 40);
  perform public.sweep_matching();
  perform t.ok((select ended_at from public.calls where id = k) is null,
    'a short silence does not end a call');
  perform t.silent(a, 61);
  perform public.sweep_matching();
  perform t.ok((select end_reason from public.calls where id = k) = 'lost'
           and t.activity_of(b) = 'idle', 'a phone that is gone for a minute ends the call for both');

  perform t.live_fresh();
  perform t.act(b); perform public.set_presence(true);
  perform t.act(a); r := public.start_search(p_mood => 'fun');
  perform t.act(b); k := public.respond_to_request(r, true);
  perform t.act(a); perform public.cancel_search();
  perform t.sys();
  perform t.ok((select ended_at from public.calls where id = k) is not null
           and t.activity_of(a) = 'idle' and t.activity_of(b) = 'idle',
    'cancel at the moment of answering still means no call');

  -- A stranger cannot end somebody's call.
  perform t.live_fresh();
  perform t.act(b); perform public.set_presence(true);
  perform t.act(a); r := public.start_search(p_mood => 'fun');
  perform t.act(b); k := public.respond_to_request(r, true);
  perform t.act(t.u(503)); perform public.end_call(k);
  perform t.sys();
  perform t.ok((select ended_at from public.calls where id = k) is null, 'a stranger cannot end a call');
end $$;

-- ------------------------------------------------------------------------ Money
do $$
declare a uuid := t.u(501); b uuid := t.u(502); d uuid := t.u(504); r uuid;
begin
  perform t.live_fresh();
  perform t.ok(public.can_afford_call(a), 'test credit allows calls');
  perform t.ok(not public.can_afford_call(t.u(505)), 'no wallet, no calls');

  -- Person 504 spends down to 99 paise.
  update public.wallets set daily_limit_paise = 100000 where user_id = d;
  perform public.post_ledger(d, 'admin_adjustment', -9901, 'test:low');
  perform t.ok(not public.can_afford_call(d), '99 paise is not enough');
  perform public.post_ledger(d, 'admin_adjustment', 1, 'test:low2');
  perform t.ok(public.can_afford_call(d), '100 paise is enough');
  perform public.post_ledger(d, 'admin_adjustment', -100, 'test:low3');

  perform t.act(d);
  perform t.fails('select public.start_search(p_mood => ''fun'')', '%not enough balance%',
    'without money a search does not start');
  perform public.set_presence(true);
  perform t.act(a); r := public.start_search(p_mood => 'fun');
  perform t.sys();
  perform t.ok(t.status_of(r) = 'searching', 'a person without money is never rung');

  -- Today's limit counts too, and it starts again at midnight in India.
  update public.wallets set daily_limit_paise = 1000 where user_id = b;
  insert into public.wallet_ledger (user_id, kind, amount_paise, idempotency_key, created_at)
  values (b, 'call_debit', -950, 'test:yesterday',
          (date_trunc('day', now() at time zone 'Asia/Kolkata') - interval '1 minute') at time zone 'Asia/Kolkata');
  perform t.ok(public.can_afford_call(b), 'yesterday''s spending does not count today');
  perform public.post_ledger(b, 'call_debit', -901, 'test:today');
  perform t.ok(not public.can_afford_call(b), 'the daily limit stops new calls');
  update public.wallets set daily_limit_paise = 5000 where user_id = b;
  perform t.ok(public.can_afford_call(b), 'raising the limit allows them again');
end $$;

-- -------------------------------------------------------------------- Favourites
do $$
declare a uuid := t.u(501); b uuid := t.u(502); c uuid := t.u(503); r uuid; s jsonb;
begin
  perform t.live_fresh();
  insert into public.calls (caller_id, callee_id, ended_at) values (a, b, now()), (a, c, now());
  perform t.act(a); perform public.set_favourite(b, true); perform public.set_favourite(c, true);
  perform t.act(b); perform public.set_presence(true);
  perform t.act(c); perform public.set_presence(true);
  perform t.act(a);
  perform t.ok(public.call_favourite(b) is null, 'a one-sided favourite cannot be called');
  perform t.ok((select count(*) from public.my_favourite_states()) = 0,
    'and their state stays hidden');
  perform t.act(b); perform public.set_favourite(a, true);
  perform t.act(a);
  perform t.ok((select state from public.my_favourite_states() where peer_id = b) = 'free',
    'a mutual favourite who is online is free');

  r := public.call_favourite(b);
  perform t.sys();
  perform t.ok(t.status_of(r) = 'ringing' and t.receiver_of(r) = b, 'calling rings exactly that person');
  perform t.ok(t.sync(b) #>> '{incoming,peer_name}' = 'Person 501', 'who must still answer');
  perform t.act(a);
  perform t.fails(format('select public.call_favourite(%L)', b), '%already searching%',
    'nobody can make two calls at once');
  perform t.act(b);
  perform t.ok(public.respond_to_request(r, false) is null, 'a favourite may decline');
  perform t.sys();
  perform t.ok(t.status_of(r) = 'stopped' and t.activity_of(a) = 'idle' and t.activity_of(c) = 'idle',
    'and the call is not passed on to strangers');
  perform t.act(a);
  perform t.ok(public.call_favourite(b) is null, 'right after a decline they cannot be rung again');
  perform t.sys();

  -- Not answering: three rings, then a pause.
  delete from public.match_attempts;
  for i in 1..3 loop
    perform t.act(a); r := public.call_favourite(b);
    perform t.sys();
    perform t.ok(r is not null, 'ring ' || i || ' is allowed');
    update public.match_requests set ring_expires_at = now() - interval '1 second' where id = r;
    perform public.sweep_matching();
  end loop;
  perform t.act(a);
  perform t.ok(public.call_favourite(b) is null, 'the fourth ring in ten minutes is not');
  perform t.sys();

  -- Busy, offline and blocked.
  update public.presence set activity = 'busy' where user_id = b;
  perform t.act(a);
  perform t.ok((select state from public.my_favourite_states()) = 'busy', 'busy is shown');
  perform t.sys();
  update public.presence set activity = 'idle', online = false where user_id = b;
  perform t.act(a);
  perform t.ok((select state from public.my_favourite_states()) = 'offline', 'offline is shown');
  perform t.act(b); perform public.block_user(a);
  perform t.act(a);
  perform t.ok((select count(*) from public.my_favourite_states()) = 0
           and public.call_favourite(b) is null, 'a blocked person sees no state and cannot ring');
  perform t.sys();
end $$;

-- -------------------------------------------------------------------------- Push
do $$
declare a uuid := t.u(501); b uuid := t.u(502); c uuid := t.u(503); r uuid; j record; n int;
        tok text := 'token-of-person-502-phone-1';
begin
  perform t.live_fresh();
  perform t.act(b);
  perform public.set_presence(true);
  perform public.register_push_device(tok);
  perform t.sys();
  perform t.silent(b, 600);
  perform t.act(a); r := public.start_search(p_mood => 'adda');
  perform t.sys();
  perform t.ok(t.receiver_of(r) = b, 'a closed app with push can ring');
  perform t.ok((select ring_expires_at from public.match_requests where id = r) = now() + interval '35 seconds',
    'and rings longer, so there is time to open it');
  select * into j from public.claim_push_jobs();
  perform t.ok(j.request_id = r and j.tokens = array[tok] and j.app_language = 'bn'
           and j.seconds_left between 1 and 35, 'one message is ready to send');
  perform t.ok((select count(*) from public.claim_push_jobs()) = 0, 'it is never sent twice');

  perform t.ok(t.sync(b) #>> '{incoming,request_id}' = r::text, 'opening the app shows the call');
  perform t.act(a); perform public.cancel_search(); perform t.sys();

  -- A ring that ended before the message went out is dropped.
  perform t.act(a); r := public.start_search(p_mood => 'adda');
  perform public.cancel_search(); perform t.sys();
  perform t.ok((select count(*) from public.claim_push_jobs()) = 0, 'a finished ring is not sent late');

  -- People with an open app come first.
  perform t.silent(b, 600);
  perform t.act(c); perform public.set_presence(true);
  perform t.act(a); r := public.start_search(p_mood => 'adda'); perform t.sys();
  perform t.ok(t.receiver_of(r) = c, 'an open app is rung before a closed one');
  perform t.act(a); perform public.cancel_search();
  perform t.act(c); perform public.set_presence(false); perform t.sys();

  -- Three missed rings with a closed app: offline.
  for i in 1..3 loop
    delete from public.match_attempts;
    perform t.silent(b, 600);
    perform t.act(a); r := public.start_search(p_mood => 'adda'); perform t.sys();
    update public.match_requests set ring_expires_at = now() - interval '1 second' where id = r;
    perform public.sweep_matching();
    perform t.act(a); perform public.cancel_search(); perform t.sys();
  end loop;
  perform t.ok(not (select online from public.presence where user_id = b),
    'after three missed rings a closed app goes offline by itself');

  -- Too long ago, or no phone registered.
  update public.presence set online = true where user_id = b;
  delete from public.match_attempts;
  perform t.silent(b, 14401);
  perform t.act(a); r := public.start_search(p_mood => 'adda'); perform t.sys();
  perform t.ok(t.status_of(r) = 'searching', 'an app closed for hours is not rung');
  perform t.act(a); perform public.cancel_search(); perform t.sys();
  perform t.silent(b, 600);
  perform t.act(b); perform public.unregister_push_device(tok); perform t.sys();
  perform t.silent(b, 600);
  perform t.act(a); r := public.start_search(p_mood => 'adda'); perform t.sys();
  perform t.ok(t.status_of(r) = 'searching', 'without push a closed app is not rung');

  -- The same phone after someone else signs in, and the limit per person.
  perform t.act(b); perform public.register_push_device(tok);
  perform t.act(c); perform public.register_push_device(tok); perform t.sys();
  perform t.ok((select user_id from public.push_devices where token = tok) = c,
    'a phone belongs to the last person who signed in on it');
  perform t.act(c);
  for i in 1..5 loop perform public.register_push_device('another-long-token-number-' || i); end loop;
  perform t.sys();
  select count(*) into n from public.push_devices where user_id = c;
  perform t.ok(n = 3, 'only the last three phones are kept');
  perform public.drop_push_tokens(array(select token from public.push_devices));
  perform t.ok((select count(*) from public.push_devices) = 0, 'dead tokens can be dropped');

  perform t.act(c); perform public.register_push_device(tok);
  perform t.sys();
  update public.profiles set status = 'closed' where id = c;
  perform t.ok((select count(*) from public.push_devices) = 0, 'a closed account keeps no phone');
  update public.profiles set status = 'active' where id = c;
end $$;

-- ------------------------------------------------------------------------ Access
do $$
begin
  perform t.act(t.u(505));
  perform t.fails('select public.sync_matching()', '%no profile%', 'a session without a profile gets nothing');
  perform t.fails('select * from public.claim_push_jobs()', '%permission denied%', 'the app cannot read push jobs');
  perform t.fails('select token from public.push_devices', '%permission denied%', 'the app cannot read tokens');
  perform t.fails('select public.finish_call(gen_random_uuid(), ''lost'')', '%permission denied%',
    'the app cannot close calls directly');
  perform t.fails(format('select public.spent_today_paise(%L)', t.u(501)), '%permission denied%',
    'people cannot probe spending');
  perform t.sys();
  perform t.ok(not exists (
    select 1 from information_schema.routine_privileges
    where specific_schema = 'public' and grantee in ('anon', 'PUBLIC')),
    'signed-out visitors can run nothing at all');
  perform t.ok(not exists (
    select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind = 'r' and not c.relrowsecurity),
    'every table has row level security');
  perform t.ok(not exists (
    select 1 from information_schema.columns where table_schema = 'public'
      and column_name ~* '(phone|mobile|msisdn|whatsapp|contact_no)'),
    'still no phone number column anywhere');
end $$;
