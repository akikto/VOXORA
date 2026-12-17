-- Acceptance tests for matching and presence (docs/VOXORA_MASTER.md, 02 and 09).
--
-- People used here:
--   101 Caller A (26-35)    102 Receiver 1 (26-35, bangla+english, female, both)
--   103 Receiver 2 (36+, bangla, female, listens, also takes sad calls)
--   104 Receiver 3 (18-25, bangla+hindi, male, both, only fun and adda)
--   105 Caller B   106 Caller C (18-25)   107 Caller D
-- Waiting time: Receiver 2 longest, then Receiver 1, then Receiver 3.

create function t.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid
$$;

-- Puts every person and every setting back to the starting picture.
create function t.fresh() returns void language plpgsql as $$
begin
  perform t.sys();
  delete from public.match_attempts;
  delete from public.match_requests;
  perform t.end_calls();
  delete from public.blocks where blocker_id between t.u(100) and t.u(199);
  update public.profiles set status = 'active' where id between t.u(100) and t.u(199);
  update public.match_preferences set advice_gives = '{}', advice_takes = '{}'
   where user_id between t.u(100) and t.u(199);
  update public.match_preferences set languages = '{bangla,english}', gender = 'female',
         talk_role = 'both', accepted_moods = '{fun,adda,heart}' where user_id = t.u(102);
  update public.match_preferences set languages = '{bangla}', gender = 'female',
         talk_role = 'listen', accepted_moods = '{fun,adda,heart,sad}' where user_id = t.u(103);
  update public.match_preferences set languages = '{bangla,hindi}', gender = 'male',
         talk_role = 'both', accepted_moods = '{fun,adda}' where user_id = t.u(104);
  update public.presence set online = false, activity = 'idle', available_since = null,
         last_heartbeat = now() where user_id between t.u(100) and t.u(199);
  update public.presence set online = true, available_since = now() - interval '2 minutes'
   where user_id = t.u(102);
  update public.presence set online = true, available_since = now() - interval '3 minutes'
   where user_id = t.u(103);
  update public.presence set online = true, available_since = now() - interval '1 minute'
   where user_id = t.u(104);
end $$;

create function t.receiver_of(rid uuid) returns uuid language sql stable as $$
  select receiver_id from public.match_requests where id = rid
$$;
create function t.status_of(rid uuid) returns text language sql stable as $$
  select status from public.match_requests where id = rid
$$;
create function t.activity_of(uid uuid) returns text language sql stable as $$
  select activity from public.presence where user_id = uid
$$;

-- ------------------------------------------------------------------ Set-up
do $$
declare n int;
begin
  insert into auth.users (id) select t.u(i) from generate_series(101, 107) i;
  insert into public.profiles (id, display_name, age_band) values
    (t.u(101), 'Caller A', '26-35'), (t.u(102), 'Receiver 1', '26-35'),
    (t.u(103), 'Receiver 2', '36+'),  (t.u(104), 'Receiver 3', '18-25'),
    (t.u(105), 'Caller B', '26-35'),  (t.u(106), 'Caller C', '18-25'),
    (t.u(107), 'Caller D', '26-35');
  perform t.fund(array(select t.u(i) from generate_series(101, 107) i));
  -- The receivers join through the real functions.
  for n in 102..104 loop
    perform t.act(t.u(n));
    perform public.set_presence(true);
    perform public.heartbeat();
  end loop;
  perform t.sys();
  perform t.fresh();
  perform t.ok((select count(*) from public.presence where online) = 3, 'three receivers are online');
  perform t.ok((select accepted_moods from public.match_preferences where user_id = t.u(102))
               @> '{fun,adda,heart}' and not (select accepted_moods from public.match_preferences
               where user_id = t.u(102)) && '{sad,lonely}',
    'sad and lonely calls are off until a person opts in');
end $$;

-- ------------------------------------------------------- Ringing the best fit
do $$
declare a uuid := t.u(101); r2 uuid := t.u(103); rid uuid; rec record;
begin
  perform t.fresh();
  perform t.act(a);
  rid := public.start_search(p_mood => 'heart');
  perform t.sys();
  perform t.ok(t.status_of(rid) = 'ringing', 'a search rings someone straight away');
  perform t.ok(t.receiver_of(rid) = r2, 'the person who has waited longest rings first');
  perform t.ok(t.activity_of(r2) = 'ringing', 'the receiver is marked ringing');
  perform t.ok(t.activity_of(a) = 'searching', 'the caller is marked searching');

  perform t.act(r2);
  select * into rec from public.my_incoming();
  perform t.ok(rec.request_id = rid and rec.caller_name = 'Caller A' and rec.mood = 'heart'
               and rec.caller_role = 'talk',
    'the receiver sees who is calling, the mood and the role');
  perform t.act(a);
  perform t.ok((select count(*) from public.my_incoming()) = 0, 'the caller sees no incoming call');
  perform t.ok((select status from public.my_search()) = 'ringing', 'the caller sees their own search');
  perform t.sys();
end $$;

-- ------------------------------------------------------------- No double booking
do $$
declare a uuid := t.u(101); b uuid := t.u(105); c uuid := t.u(106);
        ra uuid; rb uuid; rc uuid;
begin
  perform t.fresh();
  perform t.act(a); ra := public.start_search(p_mood => 'heart');
  perform t.act(b); rb := public.start_search(p_mood => 'heart');
  perform t.act(c); rc := public.start_search(p_mood => 'heart');
  perform t.sys();
  perform t.ok(t.receiver_of(ra) = t.u(103), 'the first caller gets the longest-waiting receiver');
  perform t.ok(t.receiver_of(rb) = t.u(102), 'the second caller gets the next one');
  perform t.ok(t.status_of(rc) = 'searching', 'the third caller waits, nobody else fits');
  perform t.ok((select count(distinct receiver_id) from public.match_requests where status = 'ringing') = 2,
    'no receiver rings for two callers');
  perform t.fails(format($q$insert into public.match_requests
      (caller_id, mood, status, receiver_id, ring_expires_at, expires_at, next_step_at)
      values (%L, 'heart', 'ringing', %L, now() + interval '20 seconds',
              now() + interval '1 hour', now())$q$, t.u(107), t.u(103)),
    '%one_ringing_per_receiver%', 'the database itself refuses a second ring for one receiver');
end $$;

-- ------------------------------------------------ Decline, cooldown, release
do $$
declare a uuid := t.u(101); b uuid := t.u(105); r1 uuid := t.u(102); r2 uuid := t.u(103);
        ra uuid; rb uuid; got uuid;
begin
  perform t.fresh();
  perform t.act(a); ra := public.start_search(p_mood => 'heart');
  perform t.act(b); rb := public.start_search(p_mood => 'heart');
  -- A rings Receiver 2, B rings Receiver 1. Receiver 2 declines.
  perform t.act(r2);
  got := public.respond_to_request(ra, false);
  perform t.sys();
  perform t.ok(got is null, 'declining returns no call');
  perform t.ok((select outcome from public.match_attempts where request_id = ra and receiver_id = r2) = 'declined',
    'the decline is recorded');
  perform t.ok(t.status_of(ra) = 'searching' and t.activity_of(r2) = 'idle',
    'the caller keeps searching and the receiver is free again');

  -- B gives up, which frees Receiver 1 for A. Receiver 2 is never offered again.
  perform t.act(b); perform public.cancel_search(); perform t.sys();
  perform t.ok(t.receiver_of(ra) = r1, 'a freed receiver goes to the waiting caller at once');
  perform t.ok(t.status_of(rb) = 'cancelled' and t.activity_of(b) = 'idle', 'a cancelled search is over');

  -- A starts again: the declining person stays out for a while.
  perform t.act(a); perform public.cancel_search();
  rb := public.start_search(p_mood => 'heart');
  perform t.sys();
  perform t.ok(t.receiver_of(rb) = r1, 'someone who declined is not offered to the same caller again soon');
end $$;

-- ------------------------------------------------------------ Accept and end
do $$
declare a uuid := t.u(101); b uuid := t.u(105); r2 uuid := t.u(103); r3 uuid := t.u(104);
        ra uuid; rb uuid; cid uuid;
begin
  perform t.fresh();
  perform t.act(a); ra := public.start_search(p_mood => 'heart');
  -- Someone else cannot answer for the receiver.
  perform t.act(r3);
  perform t.ok(public.respond_to_request(ra, true) is null, 'only the ringing person can answer');
  perform t.act(r2);
  cid := public.respond_to_request(ra, true);
  perform t.sys();
  perform t.ok(cid is not null, 'accepting starts a call');
  perform t.ok(exists (select 1 from public.calls where id = cid and caller_id = a and callee_id = r2),
    'the call is between the caller and the receiver');
  perform t.ok(t.status_of(ra) = 'matched', 'the search is matched');
  perform t.ok(t.activity_of(a) = 'busy' and t.activity_of(r2) = 'busy', 'both people are busy');

  perform t.act(a);
  perform t.ok((select m.call_id from public.my_search() m) = cid, 'the caller can see their call');
  perform t.act(b); rb := public.start_search(p_mood => 'heart');
  perform t.sys();
  perform t.ok(t.receiver_of(rb) = t.u(102), 'a busy receiver is never rung');

  perform t.act(b); perform public.end_call(cid); perform t.sys();
  perform t.ok((select ended_at from public.calls where id = cid) is null,
    'someone outside the call cannot end it');
  perform t.act(a); perform public.end_call(cid); perform t.sys();
  perform t.ok((select ended_at from public.calls where id = cid) is not null, 'the caller can end the call');
  perform t.ok(t.activity_of(a) = 'idle' and t.activity_of(r2) = 'idle', 'both people are free after the call');
  perform t.ok((select available_since from public.presence where user_id = r2) > now() - interval '1 minute',
    'a receiver who just finished goes to the back of the line');
end $$;

-- ------------------------------------------------- Missed rings and late answers
do $$
declare a uuid := t.u(101); r1 uuid := t.u(102); r2 uuid := t.u(103);
        ra uuid; res jsonb; got uuid;
begin
  perform t.fresh();
  perform t.act(a); ra := public.start_search(p_mood => 'heart'); perform t.sys();
  perform t.ok(t.receiver_of(ra) = r2, 'first ring goes to Receiver 2');
  update public.match_requests set ring_expires_at = now() - interval '1 second' where id = ra;
  res := public.sweep_matching();
  perform t.ok((res ->> 'missed_rings')::int = 1, 'the sweep notices the missed ring');
  perform t.ok((select outcome from public.match_attempts where request_id = ra and receiver_id = r2) = 'timeout',
    'a missed ring is recorded');
  perform t.ok(t.activity_of(r2) = 'idle', 'the receiver is free again');
  perform t.ok(t.receiver_of(ra) = r1, 'the search moves on to the next person');

  -- A late answer does not start a call.
  update public.match_requests set ring_expires_at = now() - interval '1 second' where id = ra;
  perform t.act(r1);
  got := public.respond_to_request(ra, true);
  perform t.sys();
  perform t.ok(got is null, 'answering after the time is up does nothing');
  perform t.ok(not exists (select 1 from public.calls where caller_id = a and ended_at is null), 'no call was made');
  perform t.ok((select outcome from public.match_attempts where request_id = ra and receiver_id = r1) = 'timeout',
    'a late answer counts as a missed ring');
  perform t.ok(not exists (select 1 from public.match_requests where id = ra and status = 'ringing'
                           and receiver_id in (r1, r2)), 'neither missed receiver is rung again for this search');
end $$;

-- ---------------------------------------------------------------- Hard rules
do $$
declare c uuid := t.u(106); a uuid := t.u(101); rid uuid;
begin
  -- Language
  perform t.fresh(); perform t.act(c);
  rid := public.start_search(p_mood => 'fun', p_languages => array['hindi']); perform t.sys();
  perform t.ok(t.receiver_of(rid) = t.u(104), 'a Hindi speaker is matched with a Hindi speaker');
  perform t.fresh(); perform t.act(c);
  rid := public.start_search(p_mood => 'heart', p_languages => array['hindi']); perform t.sys();
  perform t.ok(t.status_of(rid) = 'searching', 'nobody is rung when no language fits');

  -- Age
  perform t.fresh(); perform t.act(c);
  rid := public.start_search(p_mood => 'fun', p_age => '18-25'); perform t.sys();
  perform t.ok(t.receiver_of(rid) = t.u(104), 'the age choice is respected');
  perform t.fresh(); perform t.act(c);
  rid := public.start_search(p_mood => 'heart', p_age => '18-25'); perform t.sys();
  perform t.ok(t.status_of(rid) = 'searching', 'nobody is rung when no age fits');

  -- Gender
  perform t.fresh(); perform t.act(c);
  rid := public.start_search(p_mood => 'fun', p_partner => 'male'); perform t.sys();
  perform t.ok(t.receiver_of(rid) = t.u(104), 'an asked-for gender is respected');
  perform t.fresh(); perform t.act(c);
  rid := public.start_search(p_mood => 'heart', p_partner => 'male'); perform t.sys();
  perform t.ok(t.status_of(rid) = 'searching', 'an excluded gender is never rung');

  -- Role: a listener needs a talker or an either-way person
  perform t.fresh(); perform t.act(a);
  rid := public.start_search(p_mood => 'heart', p_role => 'listen'); perform t.sys();
  perform t.ok(t.receiver_of(rid) = t.u(102), 'two listeners are not matched');
  perform t.fresh(); perform t.act(a);
  rid := public.start_search(p_mood => 'heart', p_role => 'talk'); perform t.sys();
  perform t.ok(t.receiver_of(rid) = t.u(103), 'a talker can reach a listener');
end $$;

-- ---------------------------------------------------- Consent for sad and advice
do $$
declare a uuid := t.u(101); rid uuid;
begin
  perform t.fresh(); perform t.act(a);
  rid := public.start_search(p_mood => 'sad'); perform t.sys();
  perform t.ok(t.receiver_of(rid) = t.u(103), 'a sad call goes only to someone who opted in');

  perform t.fresh();
  perform t.act(t.u(103));
  perform public.set_match_preferences(p_accepted_moods => array['fun', 'adda', 'heart']);
  perform t.act(a);
  rid := public.start_search(p_mood => 'sad'); perform t.sys();
  perform t.ok(t.status_of(rid) = 'searching', 'nobody is rung for a sad call once the opt-in is off');
  perform t.fresh(); perform t.act(a);
  rid := public.start_search(p_mood => 'lonely'); perform t.sys();
  perform t.ok(t.status_of(rid) = 'searching', 'a lonely call also needs an opt-in');

  -- "Any mood" never reaches someone who accepts no moods.
  perform t.fresh();
  update public.match_preferences set accepted_moods = '{}' where user_id = t.u(103);
  perform t.act(a);
  rid := public.start_search(p_mood => 'any'); perform t.sys();
  perform t.ok(t.receiver_of(rid) = t.u(102), 'an any-mood search skips people who accept no moods');

  -- Advice: someone who gives social advice
  perform t.fresh();
  perform t.act(t.u(102)); perform public.set_match_preferences(p_advice_gives => array['social']);
  perform t.act(t.u(104)); perform public.set_match_preferences(p_advice_takes => array['social']);
  perform t.act(a);
  rid := public.start_search(p_advice_topic => 'social', p_advice_side => 'take'); perform t.sys();
  perform t.ok(t.receiver_of(rid) = t.u(102), 'someone seeking advice reaches someone who gives it');
  perform t.fresh(); perform t.act(a);
  rid := public.start_search(p_advice_topic => 'family', p_advice_side => 'take'); perform t.sys();
  perform t.ok(t.status_of(rid) = 'searching', 'nobody is rung for a topic nobody gives advice on');
  perform t.fresh();
  perform t.act(t.u(104)); perform public.set_match_preferences(p_advice_takes => array['social']);
  perform t.act(a);
  rid := public.start_search(p_advice_topic => 'social', p_advice_side => 'give'); perform t.sys();
  perform t.ok(t.receiver_of(rid) = t.u(104), 'someone offering advice reaches someone who wants it');
end $$;

-- ---------------------------------------------- Blocks, pauses and presence
do $$
declare a uuid := t.u(101); rid uuid;
begin
  -- A blocked person is never rung, in either direction
  perform t.fresh(); perform t.act(a); perform public.block_user(t.u(103));
  rid := public.start_search(p_mood => 'heart'); perform t.sys();
  perform t.ok(t.receiver_of(rid) = t.u(102), 'a person the caller blocked is skipped');
  perform t.fresh(); perform t.act(t.u(103)); perform public.block_user(a);
  perform t.act(a); rid := public.start_search(p_mood => 'heart'); perform t.sys();
  perform t.ok(t.receiver_of(rid) = t.u(102), 'a person who blocked the caller is skipped');

  -- A new block ends a ring that is already going
  perform t.fresh(); perform t.act(a); rid := public.start_search(p_mood => 'heart');
  perform t.act(t.u(103)); perform public.block_user(a); perform t.sys();
  perform t.ok(t.receiver_of(rid) = t.u(102) and t.activity_of(t.u(103)) = 'idle',
    'blocking while it rings ends the ring and the search moves on');

  -- Paused receivers are skipped, and pausing mid-ring moves the search on
  perform t.fresh(); perform t.act(a); rid := public.start_search(p_mood => 'heart'); perform t.sys();
  update public.profiles set status = 'suspended' where id = t.u(103);
  perform t.ok(t.receiver_of(rid) = t.u(102), 'suspending a ringing receiver moves the search on');
  perform t.ok((select online from public.presence where user_id = t.u(103)) = false, 'a suspended person is taken offline');
  perform t.ok((select outcome from public.match_attempts where request_id = rid and receiver_id = t.u(103)) = 'released',
    'the interrupted ring is recorded');
  perform t.fresh(); update public.profiles set status = 'restricted' where id = t.u(103);
  perform t.act(a); rid := public.start_search(p_mood => 'heart'); perform t.sys();
  perform t.ok(t.receiver_of(rid) = t.u(102), 'a restricted person is not rung');

  -- A paused caller loses their search
  perform t.fresh(); perform t.act(a); rid := public.start_search(p_mood => 'heart'); perform t.sys();
  update public.profiles set status = 'suspended' where id = a;
  perform t.ok(t.status_of(rid) = 'cancelled' and t.activity_of(a) = 'idle', 'suspending a caller ends their search');
  perform t.ok(t.activity_of(t.u(103)) = 'idle', 'and frees the person who was ringing');
  perform t.act(a);
  perform t.fails('select public.start_search(p_mood => ''heart'')', '%paused%', 'a paused account cannot search');
  perform t.fails('select public.set_presence(true)', '%paused%', 'a paused account cannot go online');
  perform t.sys();

  -- Heartbeats, offline and busy
  perform t.fresh();
  update public.presence set last_heartbeat = now() - interval '5 minutes' where user_id = t.u(103);
  perform t.act(a); rid := public.start_search(p_mood => 'heart'); perform t.sys();
  perform t.ok(t.receiver_of(rid) = t.u(102), 'a receiver whose app went quiet is skipped');
  perform t.fresh(); perform t.act(a); rid := public.start_search(p_mood => 'heart');
  perform t.act(t.u(103)); perform public.set_presence(false); perform t.sys();
  perform t.ok(t.receiver_of(rid) = t.u(102) and t.activity_of(t.u(103)) = 'idle',
    'going offline while it rings passes the call on');
  perform t.fresh(); update public.presence set activity = 'busy' where user_id = t.u(103);
  perform t.act(a); rid := public.start_search(p_mood => 'heart'); perform t.sys();
  perform t.ok(t.receiver_of(rid) = t.u(102), 'a busy receiver is skipped');
  perform t.fresh();
  perform t.act(t.u(103)); perform public.set_presence(true); perform public.set_presence(true); perform t.sys();
  perform t.ok((select available_since from public.presence where user_id = t.u(103)) is not null,
    'tapping online twice does not lose the place in the line');
end $$;

-- -------------------------------------------------------------- Fair order
do $$
declare a uuid := t.u(101); rid uuid;
begin
  perform t.fresh();
  update public.presence set available_since = now() - interval '2 minutes'
   where user_id in (t.u(102), t.u(103));
  insert into public.calls (caller_id, callee_id) values (t.u(105), t.u(103));
  perform t.act(a); rid := public.start_search(p_mood => 'heart'); perform t.sys();
  perform t.ok(t.receiver_of(rid) = t.u(102), 'with equal waiting, the person with fewer recent calls rings first');
end $$;

-- -------------------------------------------------------------- Smart Matching
do $$
declare c uuid := t.u(106); a uuid := t.u(101); rid uuid;
begin
  -- Age is widened only after the first round, and only when allowed.
  perform t.fresh(); perform t.act(c);
  rid := public.start_search(p_mood => 'heart', p_age => '18-25', p_smart => true); perform t.sys();
  perform t.ok(t.status_of(rid) = 'searching' and (select widened from public.match_requests where id = rid) = '{}',
    'the exact search comes first');
  perform public.sweep_matching();
  perform t.ok((select widened from public.match_requests where id = rid) = '{}',
    'nothing is widened before the first round is over');
  update public.match_requests set next_step_at = now() - interval '1 second' where id = rid;
  perform public.sweep_matching();
  perform t.ok((select widened from public.match_requests where id = rid) = '{age}', 'the age range is widened first');
  perform t.ok(t.receiver_of(rid) = t.u(103), 'a match is found once the age is widened');

  -- Language is widened when it is the only thing in the way.
  perform t.fresh(); perform t.act(a);
  rid := public.start_search(p_mood => 'heart', p_languages => array['hindi'], p_smart => true); perform t.sys();
  update public.match_requests set next_step_at = now() - interval '1 second' where id = rid;
  perform public.sweep_matching();
  perform t.ok((select widened from public.match_requests where id = rid) = '{language}',
    'other languages are widened when allowed');
  perform t.ok(t.receiver_of(rid) = t.u(103), 'and that finds a match');

  -- Nothing the caller did not allow is ever widened.
  perform t.fresh(); perform t.act(c);
  rid := public.start_search(p_mood => 'heart', p_age => '18-25', p_smart => true,
                             p_expansions => array['language']); perform t.sys();
  update public.match_requests set next_step_at = now() - interval '1 second' where id = rid;
  perform public.sweep_matching();
  perform t.ok((select widened from public.match_requests where id = rid) = '{language}',
    'the allowed step is taken');
  update public.match_requests set next_step_at = now() - interval '1 second' where id = rid;
  perform public.sweep_matching();
  perform t.ok((select widened from public.match_requests where id = rid) = '{language}'
               and t.status_of(rid) = 'searching',
    'a step the caller did not allow (age) is never taken');
  perform t.fresh(); perform t.act(c);
  rid := public.start_search(p_mood => 'heart', p_age => '18-25', p_smart => false); perform t.sys();
  update public.match_requests set next_step_at = now() - interval '1 second' where id = rid;
  perform public.sweep_matching();
  perform t.ok((select widened from public.match_requests where id = rid) = '{}', 'with Smart Matching off nothing widens');

  -- Mood, role, gender and blocks never widen.
  perform t.fresh(); perform t.act(a);
  rid := public.start_search(p_mood => 'heart', p_partner => 'male', p_languages => array['hindi'], p_smart => true);
  perform t.sys();
  for i in 1..3 loop
    update public.match_requests set next_step_at = now() - interval '1 second' where id = rid;
    perform public.sweep_matching();
  end loop;
  perform t.ok(t.status_of(rid) = 'searching' and t.receiver_of(rid) is null,
    'an excluded gender is never widened');
  perform t.ok((select mood from public.match_requests where id = rid) = 'heart'
               and (select partner from public.match_requests where id = rid) = 'male',
    'the mood and the gender stay as chosen');
  perform t.fresh(); perform t.act(a); perform public.block_user(t.u(102)); perform public.block_user(t.u(103));
  rid := public.start_search(p_mood => 'heart', p_languages => array['hindi'], p_smart => true); perform t.sys();
  for i in 1..3 loop
    update public.match_requests set next_step_at = now() - interval '1 second' where id = rid;
    perform public.sweep_matching();
  end loop;
  perform t.ok(t.receiver_of(rid) is null, 'a blocked person is never found by widening');
end $$;

-- -------------------------------------------------------- Continuous Search
do $$
declare a uuid := t.u(101); rid uuid; res jsonb;
begin
  -- Not continuous: one round, then it stops.
  perform t.fresh(); perform t.act(a);
  rid := public.start_search(p_mood => 'heart', p_languages => array['hindi'], p_continuous => false); perform t.sys();
  perform public.sweep_matching();
  perform t.ok(t.status_of(rid) = 'searching', 'a search is not stopped before the first round ends');
  update public.match_requests set next_step_at = now() - interval '1 second' where id = rid;
  perform public.sweep_matching();
  perform t.ok(t.status_of(rid) = 'stopped' and t.activity_of(a) = 'idle', 'a search that is not continuous stops after one round');

  -- Not continuous with Smart Matching: it tries every allowed step first.
  perform t.fresh(); perform t.act(a);
  rid := public.start_search(p_mood => 'heart', p_partner => 'male', p_languages => array['hindi'],
                             p_smart => true, p_continuous => false); perform t.sys();
  update public.match_requests set next_step_at = now() - interval '1 second' where id = rid;
  perform public.sweep_matching();
  perform t.ok(t.status_of(rid) = 'searching' and (select widened from public.match_requests where id = rid) = '{language}',
    'every allowed step is tried before giving up');
  update public.match_requests set next_step_at = now() - interval '1 second' where id = rid;
  perform public.sweep_matching();
  perform t.ok(t.status_of(rid) = 'stopped', 'then it stops');

  -- Continuous: keeps going until it ends some other way.
  perform t.fresh(); perform t.act(a);
  rid := public.start_search(p_mood => 'heart', p_languages => array['hindi']); perform t.sys();
  for i in 1..5 loop
    update public.match_requests set next_step_at = now() - interval '1 second' where id = rid;
    perform public.sweep_matching();
  end loop;
  perform t.ok(t.status_of(rid) = 'searching', 'a continuous search keeps going');
  -- A receiver who comes online later is found.
  perform t.act(t.u(103)); perform public.set_presence(false); perform public.set_presence(true);
  perform t.act(t.u(102));
  perform public.set_match_preferences(p_languages => array['hindi']); perform t.sys();
  perform public.sweep_matching();
  perform t.ok(t.receiver_of(rid) = t.u(102), 'a receiver who becomes available is found by the waiting search');

  -- It ends when the request is too old.
  perform t.fresh(); perform t.act(a);
  rid := public.start_search(p_mood => 'heart', p_languages => array['hindi']); perform t.sys();
  update public.match_requests set expires_at = now() - interval '1 second' where id = rid;
  res := public.sweep_matching();
  perform t.ok(t.status_of(rid) = 'expired' and t.activity_of(a) = 'idle', 'an old search expires');

  -- It ends when the caller's app stops sending heartbeats.
  perform t.fresh(); perform t.act(a);
  rid := public.start_search(p_mood => 'heart', p_languages => array['hindi']); perform t.sys();
  update public.presence set last_heartbeat = now() - interval '5 minutes' where user_id = a;
  perform public.sweep_matching();
  perform t.ok(t.status_of(rid) = 'cancelled' and t.activity_of(a) = 'idle', 'a caller who lost connection is dropped');
  perform t.fresh(); perform t.act(a); rid := public.start_search(p_mood => 'heart'); perform t.sys();
  update public.presence set last_heartbeat = now() - interval '5 minutes' where user_id = a;
  perform public.sweep_matching();
  perform t.ok(t.status_of(rid) = 'cancelled' and t.activity_of(t.u(103)) = 'idle',
    'and the person who was ringing is freed');
end $$;

-- ------------------------------------------------------------ Bad input
do $$
declare a uuid := t.u(101);
begin
  perform t.fresh(); perform t.act(a);
  perform public.start_search(p_mood => 'heart');
  perform t.fails('select public.start_search(p_mood => ''heart'')', '%already%', 'only one search at a time');
  perform public.cancel_search();
  perform t.fails('select public.start_search(p_mood => ''happy'')', '%check constraint%', 'an unknown mood is refused');
  perform t.fails('select public.start_search()', '%check constraint%', 'a search needs a mood or an advice topic');
  perform t.fails('select public.start_search(p_mood => ''fun'', p_advice_topic => ''social'', p_advice_side => ''take'')',
    '%check constraint%', 'a search cannot be both a mood and advice');
  perform t.fails('select public.start_search(p_advice_topic => ''social'')', '%check constraint%', 'advice needs a side');
  perform t.fails('select public.start_search(p_mood => ''fun'', p_languages => array[]::text[])',
    '%check constraint%', 'a search needs at least one language');
  perform t.fails('select public.start_search(p_mood => ''fun'', p_age => ''12-17'')',
    '%check constraint%', 'only adult age ranges exist');
  perform t.sys();
end $$;

-- --------------------------------------------------------------- Privacy
do $$
declare a uuid := t.u(101);
begin
  perform t.fresh(); perform t.act(a);
  perform t.fails('select * from public.presence', '%permission denied%', 'presence cannot be read directly');
  perform t.fails('select * from public.match_requests', '%permission denied%', 'searches cannot be read directly');
  perform t.fails('select * from public.match_attempts', '%permission denied%', 'ring history cannot be read directly');
  perform t.fails('select * from public.match_preferences', '%permission denied%', 'other people''s preferences cannot be read');
  perform t.fails('select * from public.matching_config', '%permission denied%', 'the settings cannot be read directly');
  perform t.fails('update public.presence set online = true', '%permission denied%', 'presence cannot be changed directly');
  perform t.fails('select public.sweep_matching()', '%permission denied%', 'people cannot run the sweeper');
  perform t.fails(format('select public.dispatch_request(%L)', gen_random_uuid()), '%permission denied%', 'people cannot dispatch');
  perform t.fails(format('select public.pause_matching(%L)', t.u(102)), '%permission denied%', 'people cannot pause others');
  perform t.fails(format('select public.release_ringing(%L, ''released'')', gen_random_uuid()), '%permission denied%', 'people cannot release rings');
  perform t.fails(format('select public.can_afford_call(%L)', t.u(102)), '%permission denied%', 'people cannot probe balances');
  perform t.sys();
  execute 'set local role anon';
  perform t.fails('select public.start_search(p_mood => ''fun'')', '%permission denied%', 'signed-out visitors cannot search');
  perform t.fails('select public.set_presence(true)', '%permission denied%', 'signed-out visitors cannot go online');
  perform t.sys();
  perform t.ok(not exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and column_name ~* '(phone|mobile|msisdn|whatsapp|contact_no)'),
    'still no phone number anywhere after matching was added');
  perform t.ok(not exists (
    select 1 from information_schema.parameters
    where specific_schema = 'public' and parameter_name ~* '(phone|mobile|msisdn|whatsapp|contact_no)'),
    'no phone number in any matching function');
end $$;
