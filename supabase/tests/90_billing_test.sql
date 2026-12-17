-- Tests for 0006: rates, reserve, settlement, running out of money, silent
-- phones, test credit, refunds. People: 801 Caller, 802 Receiver, 803 Outsider,
-- 804 Super admin, 805 Moderator.
-- Inside one DO block now() does not move, so times can be checked exactly.

create function t.money(uid uuid) returns bigint language sql as $$
  select balance_paise from public.wallets where user_id = uid
$$;

-- Sets a wallet to an exact amount, through the ledger.
create function t.set_money(uid uuid, paise bigint, day_limit int default 100000) returns void
language plpgsql as $$
begin
  update public.wallets set daily_limit_paise = day_limit where user_id = uid;
  if paise <> t.money(uid) then
    perform public.post_ledger(uid, 'admin_adjustment', paise - t.money(uid), 'set:' || gen_random_uuid());
  end if;
end $$;

-- A call from 801 to 802 in which both phones have had sound for this long.
create function t.paid_call(seconds int, money_a bigint default 10000, money_b bigint default 10000,
                            limit_a int default 100000, limit_b int default 100000)
returns uuid language plpgsql as $$
declare rid uuid; cid uuid;
begin
  perform t.voice_fresh();
  perform t.set_money(t.u(801), money_a, limit_a);
  perform t.set_money(t.u(802), money_b, limit_b);
  perform t.act(t.u(802)); perform public.set_presence(true);
  perform t.act(t.u(801)); rid := public.start_search(p_mood => 'heart');
  perform t.act(t.u(802)); cid := public.respond_to_request(rid, true);
  perform t.sys();
  if seconds > 0 then
    perform t.media(t.u(801), cid, 'connected');
    perform t.media(t.u(802), cid, 'connected');
    perform t.go_on(cid, seconds);
  end if;
  return cid;
end $$;

-- Pretends the sound has been running for this long.
create function t.go_on(call uuid, seconds numeric) returns void language sql as $$
  update public.calls set media_since = now() - make_interval(secs => seconds::float8) where id = call
$$;

create function t.hang_up(uid uuid, call uuid) returns void language plpgsql as $$
begin
  perform t.act(uid); perform public.end_call(call); perform t.sys();
end $$;

create function t.debits(call uuid, uid uuid) returns text language sql as $$
  select coalesce(string_agg(kind || ':' || amount_paise, ',' order by id), '')
    from public.wallet_ledger where call_id = call and user_id = uid and kind <> 'call_reserve'
$$;

do $$
declare n int;
begin
  insert into auth.users (id) select t.u(i) from generate_series(801, 805) i;
  for n in 801..805 loop
    perform t.act(t.u(n));
    perform public.create_profile('Money ' || n, '26-35', true, 'v1', 'bn');
  end loop;
  perform t.sys();
  insert into public.admin_users (user_id, role) values (t.u(804), 'super_admin'), (t.u(805), 'moderator');
end $$;

-- ------------------------------------------------------------------ The sums
do $$
declare r public.call_rates := public.current_rate();
begin
  perform t.ok(r.paise = 1000 and r.per_seconds = 600, 'the first rate is 10 rupees for 10 minutes');
  perform t.ok(public.charge_for(270, r) = 450, '4:30 costs 4.50');
  perform t.ok(public.charge_for(300, r) = 500, '5:00 costs 5.00');
  perform t.ok(public.charge_for(600, r) = 1000, '10:00 costs 10.00');
  perform t.ok(public.charge_for(59, r) = 98 and public.charge_for(0, r) = 0, 'parts of a paisa are dropped');
  perform t.ok(public.seconds_for(1000, r) = 600 and public.seconds_for(0, r) = 0 and public.seconds_for(-5, r) = 0,
    'money turns into time the same way');
  perform t.ok(not exists (select 1 from generate_series(0, 5000) f
                            where public.charge_for(public.seconds_for(f, r), r) > f),
    'the time that money buys never costs more than the money');
end $$;

-- ------------------------------------------------------------ Reserve, settle
do $$
declare a uuid := t.u(801); b uuid := t.u(802); cid uuid; s jsonb; c public.calls;
begin
  cid := t.paid_call(0);
  perform t.ok(t.money(a) = 9900 and t.money(b) = 9900, 'answering holds 1 rupee from each wallet');
  perform t.ok(public.call_reserved(cid, a) = 100 and public.call_reserved(cid, b) = 100, 'as a reserve for this call');
  perform t.act(a);
  perform t.ok((public.my_account() #>> '{wallet,balance_paise}')::int = 10000, 'the person still sees the full balance');
  perform t.ok(not exists (select 1 from public.my_wallet_entries() where kind like '%reserve%'), 'and the reserve is not in their list');
  perform t.sys();

  s := t.me_sync(a);
  perform t.ok((s #>> '{call,rate_paise}')::int = 1000 and (s #>> '{call,rate_seconds}')::int = 600
           and (s #>> '{call,money_seconds_left}')::int = 6000, 'the poll gives the rate and how long the money lasts');
  perform t.ok((s #>> '{rate,paise}')::int = 1000 and (s #>> '{rate,seconds}')::int = 600, 'and the rate for new calls');

  perform t.media(a, cid, 'connected'); perform t.media(b, cid, 'connected');
  perform t.go_on(cid, 270);
  s := t.me_sync(a);
  perform t.ok((s #>> '{call,money_seconds_left}')::int = 5730, 'the time left goes down as they talk');
  perform t.ok(public.call_reserved(cid, a) >= 500 and public.call_reserved(cid, b) >= 500, 'the reserve grows ahead of the charge, for both');
  perform t.hang_up(b, cid);
  select * into c from public.calls where id = cid;
  perform t.ok(c.connected_seconds = 270 and c.end_reason = 'hangup' and c.short_of_money = '{}', 'a 4:30 call');
  perform t.ok(t.money(a) = 9550 and t.money(b) = 9550, 'costs each person exactly 4.50');
  perform t.ok(t.debits(cid, a) like 'reserve_release:%,call_debit:-450', 'the reserve comes back, then one charge');
  perform t.ok(public.call_reserved(cid, a) = 0 and public.call_reserved(cid, b) = 0, 'no reserve is left behind');
  perform t.ok((select (s.connected_seconds, s.caller_charge_paise, s.callee_charge_paise) = (270, 450, 450)
                  from public.call_settlements s where s.call_id = cid), 'the settlement is on record');

  -- Only once
  perform t.hang_up(a, cid); perform t.hang_up(b, cid);
  perform public.finish_call(cid, 'lost');
  perform t.ok(t.money(a) = 9550 and t.money(b) = 9550, 'ending again costs nothing');
  perform t.fails(format('select public.settle_call(%L)', cid), '%call_settlements_pkey%', 'a second settlement is impossible');
  perform t.fails('update public.call_settlements set caller_charge_paise = 0', '%cannot be changed%', 'a settlement cannot be edited');
  perform t.fails('delete from public.call_settlements', '%cannot be changed%', 'or deleted');

  -- The examples from the master document, starting with 10 rupees.
  cid := t.paid_call(300, 1000, 1000); perform t.hang_up(a, cid);
  perform t.ok(t.money(a) = 500 and t.money(b) = 500, '5 minutes from 10 rupees leaves 5.00 each');
  cid := t.paid_call(270, 1000, 1000); perform t.hang_up(a, cid);
  perform t.ok(t.money(a) = 550 and t.money(b) = 550, '4:30 from 10 rupees leaves 5.50 each');

  perform t.act(a);
  perform t.ok((select (m.charge_paise, m.connected_seconds, m.my_money_ended) = (450, 270, false)
                  from public.my_calls(1) m), 'the history shows the same charge and time');
  perform t.ok((select m.amount_paise from public.my_wallet_entries(1) m) = -450, 'and so does the wallet');
  perform t.sys();
end $$;

-- ------------------------------------------------------- The money runs out
do $$
declare a uuid := t.u(801); b uuid := t.u(802); cid uuid; s jsonb; c public.calls;
begin
  cid := t.paid_call(599, 1000, 50000);
  s := t.me_sync(a);
  perform t.ok(s -> 'call' <> 'null' and (s #>> '{call,money_seconds_left}')::int = 1, '10 rupees: at 9:59 the call still runs, one second left');
  perform t.ok((t.me_sync(b) #>> '{call,money_seconds_left}')::int = 29401, 'the other person sees only their own time left');
  perform t.go_on(cid, 607);
  perform t.ok(t.me_sync(b) -> 'call' = 'null', 'when the money is used up the next poll ends the call for both');
  select * into c from public.calls where id = cid;
  perform t.ok(c.end_reason = 'no_money' and c.connected_seconds = 600, 'the seconds after the end of the money are not counted');
  perform t.ok(t.money(a) = 0 and t.money(b) = 49000, 'both pay 10.00, and the empty wallet is at zero, not below');
  perform t.act(a);
  perform t.ok((select my_money_ended from public.my_calls(1)), 'the person whose money ran out is told');
  perform t.act(b);
  perform t.ok(not (select my_money_ended from public.my_calls(1)), 'the other person is not told about it');
  perform t.sys();

  cid := t.paid_call(605, 50000, 1000); perform t.hang_up(a, cid);
  select * into c from public.calls where id = cid;
  perform t.ok(c.connected_seconds = 600 and c.end_reason = 'no_money' and c.short_of_money = array[b]
           and t.money(b) = 0 and t.money(a) = 49000,
    'hanging up just after the money ran out charges no more than there was');

  cid := t.paid_call(61, 100, 100);
  perform t.me_sync(a);
  select * into c from public.calls where id = cid;
  perform t.ok(c.connected_seconds = 60 and cardinality(c.short_of_money) = 2 and t.money(a) = 0 and t.money(b) = 0,
    'the minimum of 1 rupee buys one minute');

  cid := t.paid_call(50, 130, 5000);
  perform t.me_sync(a);
  perform t.ok(t.money(a) = 0 and public.call_reserved(cid, a) = 130, 'the last part of a wallet is reserved as it is');
  perform t.go_on(cid, 78);
  perform t.me_sync(a);
  perform t.ok((select (end_reason, connected_seconds) = ('no_money', 78) from public.calls where id = cid)
           and t.money(a) = 0, '1.30 lasts 78 seconds');

  -- The daily limit stops a call like an empty wallet does.
  perform t.ok(public.spent_today_paise(a) > 1000, 'set-up: something was spent today');
  cid := t.paid_call(119, 10000, 10000, (((public.spent_today_paise(a) + 200 + 99) / 100) * 100)::int);
  s := t.me_sync(a);
  perform t.ok(s -> 'call' <> 'null' and (s #>> '{call,money_seconds_left}')::int < 70, 'the time left follows the daily limit, not only the balance');
  perform t.go_on(cid, 400);
  perform t.me_sync(a);
  select * into c from public.calls where id = cid;
  perform t.ok(c.end_reason = 'no_money' and c.short_of_money = array[a], 'reaching the daily limit ends the call');
  perform t.ok(public.spent_today_paise(a) <= (select daily_limit_paise from public.wallets where user_id = a),
    'and the limit is never passed');
end $$;

-- ------------------------------------------------- Only real talk is charged
do $$
declare a uuid := t.u(801); b uuid := t.u(802); cid uuid; s jsonb; c public.calls;
begin
  -- Never any sound
  cid := t.paid_call(0);
  update public.calls set started_at = now() - interval '46 seconds' where id = cid;
  perform public.sweep_voice();
  perform t.ok(t.money(a) = 10000 and t.money(b) = 10000, 'a call that never connected is free and the reserve comes back');
  perform t.ok(t.debits(cid, a) = 'reserve_release:100', 'with no charge in the ledger');
  perform t.ok((select caller_charge_paise from public.call_settlements where call_id = cid) = 0, 'and a settlement of zero');

  -- Lost and found
  cid := t.paid_call(120);
  perform t.media(b, cid, 'reconnecting');
  update public.calls set media_lost_at = now() - interval '15 seconds' where id = cid;
  perform t.media(b, cid, 'connected'); perform t.go_on(cid, 60);
  perform t.hang_up(a, cid);
  perform t.ok(t.money(a) = 9700 and t.money(b) = 9700, 'the 15 seconds without sound are not charged (2:00 + 1:00)');

  -- One phone goes silent while its last word was "connected"
  cid := t.paid_call(100);
  update public.calls set callee_beat = now() - interval '40 seconds' where id = cid;
  s := t.me_sync(a);
  perform t.ok(not (s #>> '{call,connected}')::boolean and (s #>> '{call,connected_seconds}')::int = 60,
    'a phone silent for 40 seconds stops the clock at its last answer');
  perform t.go_on(cid, 0); update public.calls set media_since = null where id = cid;
  s := t.me_sync(a);
  perform t.ok((s #>> '{call,connected_seconds}')::int = 60 and not (s #>> '{call,connected}')::boolean, 'and it stays stopped while only one phone answers');
  s := t.me_sync(b);
  perform t.ok((s #>> '{call,connected}')::boolean and (s #>> '{call,connected_seconds}')::int = 60, 'when it answers again the clock goes on from there');
  perform t.hang_up(a, cid);
  perform t.ok(t.money(a) = 9900 and t.money(b) = 9900, 'and only the confirmed minute is charged');

  cid := t.paid_call(100);
  update public.calls set callee_beat = now() - interval '11 seconds' where id = cid;
  perform t.ok((t.me_sync(a) #>> '{call,connected_seconds}')::int = 100, 'a short gap between two polls changes nothing');
  update public.calls set caller_beat = now() - interval '50 seconds', callee_beat = now() - interval '30 seconds' where id = cid;
  perform public.finish_call(cid, 'lost');
  perform t.ok((select connected_seconds from public.calls where id = cid) = 50 and t.money(a) = 9917,
    'when both phones vanish, time counts only up to the first one''s last answer');

  cid := t.paid_call(30);
  update public.calls set callee_beat = now() - interval '20 seconds' where id = cid;
  perform t.media(a, cid, 'reconnecting');
  perform t.ok((select media_lost_at is not null and connected_seconds = 10 from public.calls where id = cid),
    'sound reported lost after a silence still starts the 20 seconds');

  -- Suspended during a call
  cid := t.paid_call(120);
  update public.profiles set status = 'suspended' where id = b;
  perform t.ok((select end_reason from public.calls where id = cid) = 'account_paused'
           and t.money(a) = 9800 and t.money(b) = 9800, 'a call ended by staff is settled too');
  update public.profiles set status = 'active' where id = b;

  -- Answered before billing existed
  cid := t.paid_call(0);
  perform t.hang_up(a, cid);
  insert into public.calls (caller_id, callee_id, connected_seconds) values (a, b, 600) returning id into cid;
  s := t.me_sync(a);
  perform t.ok(s #> '{call,rate_paise}' = 'null' and s #> '{call,money_seconds_left}' = 'null', 'a call without a rate has no price');
  perform public.finish_call(cid, 'hangup');
  perform t.ok(t.money(a) = 10000 and not exists (select 1 from public.call_settlements where call_id = cid), 'and stays free');
end $$;

-- ------------------------------------------------------------------- New rate
do $$
declare a uuid := t.u(801); b uuid := t.u(802); cid uuid; s jsonb;
begin
  cid := t.paid_call(300);
  perform t.act(t.u(804), 'aal2');
  perform public.admin_set_call_rate(2000, 10, 'price test');
  perform t.sys();
  s := t.me_sync(a);
  perform t.ok((s #>> '{call,rate_paise}')::int = 1000 and (s #>> '{rate,paise}')::int = 2000,
    'a new rate is shown for new calls, the running call keeps its own');
  perform t.hang_up(a, cid);
  perform t.ok(t.money(a) = 9500, 'and is charged at the old rate');
  perform t.act(a);
  perform t.ok((public.my_account() #>> '{wallet,rate_paise}')::int = 2000, 'the wallet shows the new rate');
  perform t.sys();
end $$;

do $$
declare a uuid := t.u(801); cid uuid;
begin
  cid := t.paid_call(300);
  perform t.hang_up(a, cid);
  perform t.ok(t.money(a) = 9000, 'the next call costs the new rate');

  perform t.act(t.u(804), 'aal2');
  perform t.fails($q$select public.admin_set_call_rate(1000, 10, 'go back', now() - interval '1 day')$q$, '%past%', 'a rate cannot start in the past');
  perform t.fails($q$select public.admin_set_call_rate(0, 10, 'for free')$q$, '%not allowed%', 'a rate of zero is refused');
  perform t.fails($q$select public.admin_set_call_rate(1000, 10, 'x')$q$, '%reason%', 'a rate needs a reason');
  perform public.admin_set_call_rate(1500, 10, 'for next week', now() + interval '7 days');
  perform t.ok((public.admin_billing() #>> '{rate,paise}')::int = 2000
           and jsonb_array_length(public.admin_billing() -> 'next_rates') = 1, 'a later rate waits for its time');
  perform t.sys();
  perform t.ok((select count(*) from public.audit_logs where action = 'set_call_rate') = 2, 'each new rate is in the audit log');
  perform t.fails('update public.call_rates set paise = 1', '%cannot be changed%', 'an old rate cannot be edited');
end $$;

do $$
begin
  perform t.act(t.u(804), 'aal2');
  perform public.admin_set_call_rate(1000, 10, 'back to normal');
  perform t.sys();
end $$;

-- ---------------------------------------------------------------- Test credit
do $$
declare a uuid := t.u(803); req uuid := gen_random_uuid();
begin
  perform t.act(a);
  perform public.add_test_credit(5000, req);
  perform public.add_test_credit(5000, req);
  perform t.sys();
  perform t.ok(t.money(a) = 15000, 'a tap that is sent twice adds the money once');
  perform t.act(a);
  perform t.ok((select (kind, amount_paise) = ('test_credit', 5000) from public.my_wallet_entries(1)), 'it shows in the wallet');
  perform t.fails($q$select public.add_test_credit(123, gen_random_uuid())$q$, '%not allowed%', 'only the three amounts exist');
  perform t.fails($q$select public.add_test_credit(5000, null)$q$, '%not allowed%', 'a tap must have an id');
  perform public.add_test_credit(10000, gen_random_uuid());
  perform t.fails($q$select public.add_test_credit(10000, gen_random_uuid())$q$, '%limit for today%', 'no more than 200 rupees a day');
  perform public.add_test_credit(5000, gen_random_uuid());
  perform t.sys();
  perform t.ok(t.money(a) = 30000, 'exactly 200 rupees is allowed');

  update public.wallet_config set value = 0 where key = 'test_credit_on';
  perform t.act(t.u(801));
  perform t.fails($q$select public.add_test_credit(5000, gen_random_uuid())$q$, '%turned off%', 'test credit can be turned off');
  perform t.ok(not (public.my_account() #>> '{wallet,test_credit}')::boolean, 'and the app is told');
  perform t.sys();
  update public.wallet_config set value = 1 where key = 'test_credit_on';
  execute 'set local role anon';
  perform t.fails($q$select public.add_test_credit(5000, gen_random_uuid())$q$, '%permission denied%', 'signed-out visitors cannot add credit');
  perform t.sys();
end $$;

-- ----------------------------------------------------------- Refund and staff
do $$
declare a uuid := t.u(801); b uuid := t.u(802); x uuid := t.u(803); cid uuid; j jsonb;
begin
  cid := t.paid_call(600); perform t.hang_up(a, cid);
  perform t.act(t.u(805), 'aal2');
  perform t.fails(format($q$select public.admin_refund_call(%L, %L, 'bad line')$q$, cid, a), '%not allowed%', 'a moderator cannot refund');
  perform t.fails('select public.admin_billing()', '%not allowed%', 'or see the money');
  perform t.act(t.u(804), 'aal1');
  perform t.fails(format($q$select public.admin_refund_call(%L, %L, 'bad line')$q$, cid, a), '%not allowed%', 'a super admin needs the second sign-in step');
  perform t.act(t.u(804), 'aal2');
  perform t.ok((select (connected_seconds, charge_paise, refunded_paise) = (600, 1000, 0)
                  from public.admin_user_charges(a, 1)), 'a super admin sees what a call cost one person');
  perform t.fails(format($q$select public.admin_refund_call(%L, %L, 'bad line')$q$, cid, x), '%no settled call%', 'a stranger to the call gets no refund');
  perform t.fails(format($q$select public.admin_refund_call(%L, %L, '')$q$, cid, a), '%reason%', 'a refund needs a reason');
  perform t.ok(public.admin_refund_call(cid, a, 'bad line') = 1000, 'a refund gives back what was paid');
  perform t.fails(format($q$select public.admin_refund_call(%L, %L, 'bad line')$q$, cid, a), '%already refunded%', 'once only');
  perform t.sys();
  perform t.ok(t.money(a) = 10000 and t.money(b) = 9000, 'to that person only');
  perform t.ok((select count(*) from public.wallet_ledger where call_id = cid and user_id = a and kind in ('call_debit', 'refund')) = 2,
    'the charge stays in the ledger and the refund is a new line');
  perform t.ok((select details ->> 'paise' from public.audit_logs where action = 'refund_call') = '1000', 'the refund is in the audit log');
  perform t.act(a);
  perform t.ok((select (kind, amount_paise) = ('refund', 1000) from public.my_wallet_entries(1)), 'the person sees the refund');

  -- The app cannot reach the machinery.
  perform t.fails(format('select public.bill_call(%L, %L)', cid, a), '%permission denied%', 'the app cannot run billing itself');
  perform t.fails(format('select public.settle_call(%L)', cid), '%permission denied%', 'or settle a call');
  perform t.fails(format('select public.call_money_left(%L, %L)', cid, b), '%permission denied%', 'or look into another wallet');
  perform t.fails('select * from public.call_settlements', '%permission denied%', 'or read settlements');
  perform t.fails('insert into public.call_rates (paise, per_seconds, starts_at) values (1, 600, now())', '%permission denied%', 'or set a price');
  perform t.sys();

  -- Nothing about the other person's money is ever in a poll.
  cid := t.paid_call(30, 1000, 77700);
  j := t.me_sync(a);
  perform t.ok(position('777' in j::text) = 0 and (select count(*) from jsonb_object_keys(j -> 'call') k where k like '%money%') = 1,
    'a poll holds only the person''s own time left');
end $$;

-- ------------------------------------------------------- Does it all add up?
do $$
declare bad text;
begin
  perform t.voice_fresh();
  select string_agg(what || ' ' || id, '; ') into bad from public.billing_problems();
  perform t.ok(bad is null, 'after every test so far the ledger, wallets and settlements agree (' || coalesce(bad, 'no problems') || ')');
  perform t.ok((select min(balance_paise) from public.wallets) >= 0, 'no wallet is below zero');

  update public.wallets set balance_paise = balance_paise + 1 where user_id = t.u(803);
  perform t.act(t.u(804), 'aal2');
  perform t.ok(jsonb_array_length(public.admin_billing() -> 'problems') = 1, 'a wallet changed behind the ledger''s back is found');
  perform t.sys();
  update public.wallets set balance_paise = balance_paise - 1 where user_id = t.u(803);
end $$;
