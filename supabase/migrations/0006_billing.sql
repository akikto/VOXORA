-- VOXORA: charging for calls, with test credit only (phase P5).
--
-- Rules from docs/VOXORA_MASTER.md (section 03, decisions D3 to D9) that this
-- file enforces in the database:
--   * Both people pay for the same connected seconds, each from their own
--     wallet: floor(connected_seconds x rate), worked out once, at the end.
--   * The rate is a row in call_rates. A call keeps the rate it started with,
--     so a new rate never changes a call that is already running.
--   * A small reserve is taken from both wallets when a call is answered and is
--     topped up while they talk. When one wallet (or that person's daily limit)
--     cannot go on, the call ends for both. No balance ever goes below zero.
--   * Each call is settled exactly once, in the same transaction that ends it.
--   * Time counts only while BOTH phones have sound AND both keep answering.
--     A phone that goes silent stops the clock at its last sign of life.
--   * Only test credit exists. Nothing here accepts real money (D9).
--
-- Run after 0001 to 0005. Calls that are running while this is installed have
-- no rate, so they stay free.

-- ---------------------------------------------------------------- Settings

insert into public.matching_config (key, value) values
  ('beat_limit_seconds', 12);       -- a phone silent this long stops the clock

insert into public.wallet_config (key, value) values
  ('reserve_paise', 100),                  -- D3: taken at the start, then topped up
  ('test_credit_on', 1),                   -- 0 hides the button and refuses
  ('test_credit_daily_paise', 20000);      -- most one person may add in a day

-- ------------------------------------------------------------------- Rates

-- Versioned (D8). The newest row whose time has come is the rate for new calls.
create table public.call_rates (
  id          int generated always as identity primary key,
  paise       int not null check (paise between 1 and 100000),
  per_seconds int not null check (per_seconds between 60 and 3600 and per_seconds % 60 = 0),
  starts_at   timestamptz not null unique,
  created_by  uuid,
  created_at  timestamptz not null default now()
);
insert into public.call_rates (paise, per_seconds, starts_at)
values (1000, 600, 'epoch');              -- 10 rupees for 10 minutes

create function public.billing_block_change() returns trigger
language plpgsql set search_path = '' as $$
begin
  raise exception 'billing records cannot be changed or deleted' using errcode = '42501';
end $$;
create trigger call_rates_no_row_change before update or delete on public.call_rates
  for each row execute function public.billing_block_change();
create trigger call_rates_no_truncate before truncate on public.call_rates
  for each statement execute function public.billing_block_change();

create function public.current_rate() returns public.call_rates
language sql stable security definer set search_path = '' as $$
  select r from public.call_rates r where r.starts_at <= now()
   order by r.starts_at desc limit 1;
$$;

-- Whole numbers only, rounded down, so nobody pays for a part of a paisa (D7).
create function public.charge_for(seconds int, r public.call_rates) returns bigint
language sql immutable set search_path = '' as $$
  select greatest(seconds, 0)::bigint * r.paise / r.per_seconds;
$$;

-- How long this much money lasts.
create function public.seconds_for(money bigint, r public.call_rates) returns int
language sql immutable set search_path = '' as $$
  select least(greatest(money, 0) * r.per_seconds / r.paise, 2000000000)::int;
$$;

-- ------------------------------------------------------------------ Columns

alter table public.calls drop constraint if exists calls_end_reason_check;
alter table public.calls
  add constraint calls_end_reason_check
  check (end_reason in ('hangup', 'lost', 'not_connected', 'account_paused', 'no_money'));

alter table public.calls
  -- Null only for calls answered before billing existed. Those are free.
  add column rate_id int references public.call_rates (id),
  -- The last time each phone answered during this call.
  add column caller_beat timestamptz not null default now(),
  add column callee_beat timestamptz not null default now(),
  -- Whose money or daily limit ended the call. Each person is told only about
  -- themselves, never that the other one ran out.
  add column short_of_money uuid[] not null default '{}';

create index wallet_ledger_call_idx on public.wallet_ledger (call_id, user_id)
  where call_id is not null;

-- One row for each settled call. Never changed afterwards.
create table public.call_settlements (
  call_id             uuid primary key references public.calls (id),
  rate_id             int not null references public.call_rates (id),
  connected_seconds   int not null check (connected_seconds >= 0),
  caller_charge_paise bigint not null check (caller_charge_paise >= 0),
  callee_charge_paise bigint not null check (callee_charge_paise >= 0),
  settled_at          timestamptz not null default now()
);
create index call_settlements_time_idx on public.call_settlements (settled_at);
create trigger call_settlements_no_row_change before update or delete on public.call_settlements
  for each row execute function public.billing_block_change();
create trigger call_settlements_no_truncate before truncate on public.call_settlements
  for each statement execute function public.billing_block_change();

alter table public.call_rates       enable row level security;
alter table public.call_settlements enable row level security;
revoke all on public.call_rates, public.call_settlements from anon, authenticated;

-- ------------------------------------------------------------- Time and money

-- The seconds that count so far. When a phone has gone silent the running
-- stretch is counted only up to the last time it answered.
create function public.call_seconds_now(c public.calls) returns int
language sql stable security definer set search_path = '' as $$
  select c.connected_seconds + case
    when c.media_since is null then 0
    else greatest(0, floor(extract(epoch from
      case when least(c.caller_beat, c.callee_beat)
                  < now() - make_interval(secs => public.cfg('beat_limit_seconds'))
           then least(c.caller_beat, c.callee_beat)
           else now() end
      - c.media_since)))::int end;
$$;

-- What is held from this person for this call right now.
create function public.call_reserved(call uuid, uid uuid) returns bigint
language sql stable security definer set search_path = '' as $$
  select coalesce(-sum(l.amount_paise), 0)::bigint from public.wallet_ledger l
   where l.call_id = call and l.user_id = uid
     and l.kind in ('call_reserve', 'reserve_release');
$$;

-- What may still be taken for this call on top of the reserve: the balance, or
-- what is left of today's limit when that is less.
create function public.call_money_left(call uuid, uid uuid) returns bigint
language sql stable security definer set search_path = '' as $$
  select coalesce((
    select greatest(0, least(
      w.balance_paise,
      w.daily_limit_paise - public.spent_today_paise(uid) - public.call_reserved(call, uid)))
    from public.wallets w where w.user_id = uid), 0)::bigint;
$$;

-- How long this person can pay for this call, counted from its first second.
create function public.call_seconds_paid(c public.calls, uid uuid) returns int
language sql stable security definer set search_path = '' as $$
  select public.seconds_for(
    public.call_reserved(c.id, uid) + public.call_money_left(c.id, uid), r)
  from public.call_rates r where r.id = c.rate_id;
$$;

-- Both wallets are always locked in the same order, so two calls can never
-- wait for each other.
create function public.lock_wallets(a uuid, b uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform 1 from public.wallets where user_id in (a, b) order by user_id for update;
end $$;

-- Keeps a little more than is already owed in reserve. Takes what there is when
-- that is less; running out is noticed by bill_call().
create function public.reserve_for_call(c public.calls, uid uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  chunk bigint := (select value from public.wallet_config where key = 'reserve_paise');
  owed bigint; held bigint; take bigint; turn int;
begin
  select public.charge_for(public.call_seconds_now(c), r) into owed
    from public.call_rates r where r.id = c.rate_id;
  held := public.call_reserved(c.id, uid);
  if held - owed > chunk / 2 then return; end if;
  take := least(public.call_money_left(c.id, uid), greatest(chunk, owed - held + chunk));
  if take <= 0 then return; end if;
  select count(*) + 1 into turn from public.wallet_ledger l
   where l.call_id = c.id and l.user_id = uid and l.kind = 'call_reserve';
  perform public.post_ledger(uid, 'call_reserve', -take,
    'reserve:' || c.id || ':' || uid || ':' || turn, c.id);
end $$;

-- Gives the reserve back and takes the real charge. Called once, by
-- finish_call(), after the final seconds are written on the call.
create function public.settle_call(call uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare c public.calls; r public.call_rates; person uuid; held bigint; charge bigint;
begin
  select * into c from public.calls where id = call;
  if c.rate_id is null then return; end if;
  select * into r from public.call_rates where id = c.rate_id;
  charge := public.charge_for(c.connected_seconds, r);
  -- The primary key makes a second settlement of the same call impossible.
  insert into public.call_settlements
    (call_id, rate_id, connected_seconds, caller_charge_paise, callee_charge_paise)
  values (c.id, c.rate_id, c.connected_seconds, charge, charge);
  foreach person in array array[least(c.caller_id, c.callee_id), greatest(c.caller_id, c.callee_id)] loop
    held := public.call_reserved(c.id, person);
    if held > 0 then
      perform public.post_ledger(person, 'reserve_release', held,
        'release:' || c.id || ':' || person, c.id);
    end if;
    if charge > 0 then
      perform public.post_ledger(person, 'call_debit', -charge,
        'settlement:' || c.id || ':' || person, c.id);
    end if;
  end loop;
end $$;

-- ------------------------------------------------------------- Ending a call

-- As 0005, and now the time that counts is never more than both people can pay
-- for, and the call is settled before anything else happens.
create or replace function public.finish_call(call uuid, reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare c public.calls; secs int; a_paid int; b_paid int; broke uuid[] := '{}';
begin
  select * into c from public.calls where id = call and ended_at is null for update;
  if c.id is null then return; end if;
  secs := public.call_seconds_now(c);
  if c.rate_id is not null then
    perform public.lock_wallets(c.caller_id, c.callee_id);
    a_paid := public.call_seconds_paid(c, c.caller_id);
    b_paid := public.call_seconds_paid(c, c.callee_id);
    if secs >= least(a_paid, b_paid) then
      secs := least(a_paid, b_paid);
      if a_paid = secs then broke := broke || c.caller_id; end if;
      if b_paid = secs then broke := broke || c.callee_id; end if;
      if reason = 'hangup' then reason := 'no_money'; end if;
    end if;
  end if;
  update public.calls
     set ended_at = now(), end_reason = reason, connected_seconds = secs,
         media_since = null, short_of_money = broke
   where id = call;
  perform public.settle_call(call);
  update public.presence
     set activity = 'idle',
         available_since = case when online then now() else null end
   where user_id in (c.caller_id, c.callee_id) and activity = 'busy';
  perform public.dispatch_waiting();
end $$;

-- As 0005. The clock also needs both phones to be answering, and a phone that
-- reports lost sound after the clock was already stopped starts the 20 seconds.
create or replace function public.touch_call_media(call uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare c public.calls; both_hear boolean;
begin
  select * into c from public.calls where id = call and ended_at is null for update;
  if c.id is null then return; end if;
  both_hear := c.caller_media = 'connected' and c.callee_media = 'connected';
  if both_hear then
    if c.media_since is null and least(c.caller_beat, c.callee_beat)
         >= now() - make_interval(secs => public.cfg('beat_limit_seconds')) then
      update public.calls
         set media_since = now(), connected_at = coalesce(connected_at, now()),
             media_lost_at = null
       where id = call;
    end if;
  elsif c.media_since is not null then
    update public.calls
       set connected_seconds = public.call_seconds_now(c),
           media_since = null, media_lost_at = now()
     where id = call;
  elsif c.connected_at is not null and c.media_lost_at is null then
    update public.calls set media_lost_at = now() where id = call;
  end if;
end $$;

-- Runs each time one of the two phones answers: notes that it did, keeps the
-- reserve filled, and ends the call when the money is used up. The caller of
-- this function must hold matching_lock().
create function public.bill_call(call uuid, who uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare c public.calls; secs int;
begin
  select * into c from public.calls where id = call and ended_at is null for update;
  if c.id is null then return; end if;

  -- A phone was silent too long: keep the time up to its last answer and stop
  -- the clock. This must come before the new sign of life is written down.
  if c.media_since is not null and least(c.caller_beat, c.callee_beat)
       < now() - make_interval(secs => public.cfg('beat_limit_seconds')) then
    update public.calls
       set connected_seconds = public.call_seconds_now(c), media_since = null
     where id = call;
  end if;
  update public.calls
     set caller_beat = case when caller_id = who then greatest(caller_beat, now()) else caller_beat end,
         callee_beat = case when callee_id = who then greatest(callee_beat, now()) else callee_beat end
   where id = call;
  perform public.touch_call_media(call);

  select * into c from public.calls where id = call;
  if c.rate_id is null then return; end if;
  perform public.lock_wallets(c.caller_id, c.callee_id);
  secs := public.call_seconds_now(c);
  if secs >= least(public.call_seconds_paid(c, c.caller_id),
                   public.call_seconds_paid(c, c.callee_id)) then
    perform public.finish_call(call, 'no_money');
    return;
  end if;
  perform public.reserve_for_call(c, least(c.caller_id, c.callee_id));
  perform public.reserve_for_call(c, greatest(c.caller_id, c.callee_id));
end $$;

-- As 0005, plus the sign of life and the money.
create or replace function public.report_media(call uuid, state text) returns void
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
  perform public.bill_call(call, uid);
  -- A report that arrives after the call is over is harmless.
  if not exists (select 1 from public.calls where id = call and ended_at is null) then return; end if;
  if c.caller_id = uid then
    update public.calls set caller_media = state where id = call;
  else
    update public.calls set callee_media = state where id = call;
  end if;
  perform public.touch_call_media(call);
end $$;

-- As 0005, plus the lock. Pausing an account now also settles its call, and
-- that must not cross with a phone that is answering at the same moment.
create or replace function public.profiles_end_call_trigger() returns trigger
language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  perform public.matching_lock();
  for r in select id from public.calls
            where ended_at is null and (caller_id = new.id or callee_id = new.id) loop
    perform public.finish_call(r.id, 'account_paused');
  end loop;
  return new;
end $$;

-- ---------------------------------------------------------- Starting a call

-- As 0004, plus: the call gets today's rate and both wallets are reserved.
create or replace function public.respond_to_request(req uuid, accept boolean)
returns uuid language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); r public.match_requests; new_call public.calls;
begin
  perform public.matching_lock();
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  select * into r from public.match_requests
   where id = req and receiver_id = uid and status = 'ringing' for update;
  if r.id is null then return null; end if;

  if r.ring_expires_at <= now() then
    perform public.release_ringing(req, 'timeout');
    perform public.dispatch_waiting();
    return null;
  end if;

  if not accept then
    perform public.release_ringing(req, 'declined');
    perform public.dispatch_waiting();
    return null;
  end if;

  perform public.lock_wallets(r.caller_id, uid);
  if not (public.are_matchable(r.caller_id, uid)
          and public.can_afford_call(r.caller_id)
          and public.can_afford_call(uid)) then
    perform public.release_ringing(req, 'released');
    perform public.dispatch_waiting();
    return null;
  end if;

  insert into public.calls (caller_id, callee_id, rate_id)
  values (r.caller_id, uid, (public.current_rate()).id)
  returning * into new_call;
  perform public.reserve_for_call(new_call, least(r.caller_id, uid));
  perform public.reserve_for_call(new_call, greatest(r.caller_id, uid));
  update public.match_attempts
     set outcome = 'accepted', closed_at = now()
   where request_id = req and receiver_id = uid and outcome = 'ringing';
  update public.match_requests
     set status = 'matched', call_id = new_call.id, ring_expires_at = null
   where id = req;
  update public.presence set activity = 'busy' where user_id in (r.caller_id, uid);
  return new_call.id;
end $$;

-- -------------------------------------------------------------- The app's poll

-- As 0005, plus the money. During a call every poll is a sign of life, so it
-- takes its turn (matching_lock) before it changes anything. The answer tells a
-- person only about their own money.
create or replace function public.sync_matching() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  me public.presence;
  account text;
  mine uuid;
  rate public.call_rates := public.current_rate();
  search jsonb; ring jsonb; talk jsonb;
begin
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  select status into account from public.profiles where id = uid;
  if account is null then raise exception 'no profile yet'; end if;

  select c.id into mine from public.calls c
   where (c.caller_id = uid or c.callee_id = uid) and c.ended_at is null
   order by c.started_at desc limit 1;
  if mine is not null then
    perform public.matching_lock();
    perform public.bill_call(mine, uid);
  end if;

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
           'connected_seconds', public.call_seconds_now(c),
           -- Money (P5). All null for a free call.
           'rate_paise', cr.paise,
           'rate_seconds', cr.per_seconds,
           'money_seconds_left', case when cr.id is not null then
             greatest(0, public.call_seconds_paid(c, uid) - public.call_seconds_now(c)) end)
    into talk
    from public.calls c
    join public.profiles o
      on o.id = case when c.caller_id = uid then c.callee_id else c.caller_id end
    left join public.call_rates cr on cr.id = c.rate_id
   where (c.caller_id = uid or c.callee_id = uid) and c.ended_at is null
   order by c.started_at desc limit 1;

  return jsonb_build_object('account_status', account, 'online', me.online,
                            'search', search, 'incoming', ring, 'call', talk,
                            'rate', jsonb_build_object('paise', rate.paise,
                                                       'seconds', rate.per_seconds));
end $$;

-- ------------------------------------------------------------------- Reading

-- As 0003, plus the rate, and whether test credit can be added. Money held for
-- a running call still belongs to the person, so it is part of the balance.
create or replace function public.my_account() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := auth.uid(); p public.profiles; m public.match_preferences;
        w public.wallets; held bigint; rate public.call_rates := public.current_rate();
begin
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  select * into p from public.profiles where id = uid;
  if p.id is null then return jsonb_build_object('exists', false); end if;
  select * into m from public.match_preferences where user_id = uid;
  select * into w from public.wallets where user_id = uid;
  select coalesce(sum(public.call_reserved(c.id, uid)), 0) into held from public.calls c
   where (c.caller_id = uid or c.callee_id = uid) and c.ended_at is null;
  return jsonb_build_object(
    'exists', true,
    'display_name', p.display_name,
    'age_band', p.age_band,
    'status', p.status,
    'app_language', p.app_language,
    'preferences', jsonb_build_object(
      'languages',      coalesce(m.languages, array['bangla']),
      'gender',         coalesce(m.gender, 'unspecified'),
      'talk_role',      coalesce(m.talk_role, 'both'),
      'accepted_moods', coalesce(m.accepted_moods, array['fun', 'adda', 'heart']),
      'advice_gives',   coalesce(m.advice_gives, '{}'),
      'advice_takes',   coalesce(m.advice_takes, '{}')),
    'wallet', jsonb_build_object(
      'balance_paise',     coalesce(w.balance_paise, 0) + held,
      'daily_limit_paise', coalesce(w.daily_limit_paise, 5000),
      'spent_today_paise', public.spent_today_paise(uid),
      'rate_paise',        rate.paise,
      'rate_seconds',      rate.per_seconds,
      'test_credit',       (select value > 0 from public.wallet_config where key = 'test_credit_on')));
end $$;

-- As 0003, plus my_money_ended: the call stopped because THIS person's money or
-- daily limit was used up. Nothing is said about the other person's money.
drop function public.my_calls(int);
create function public.my_calls(max_rows int default 50)
returns table (call_id uuid, peer_id uuid, peer_name text, subject_kind text,
               subject text, started_at timestamptz, connected_seconds int,
               charge_paise bigint, my_money_ended boolean)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'sign in first' using errcode = '42501'; end if;
  return query
    select c.id,
           o.id, o.display_name, c.subject_kind, c.subject, c.started_at,
           c.connected_seconds,
           coalesce((select -sum(l.amount_paise) from public.wallet_ledger l
                      where l.call_id = c.id and l.user_id = auth.uid()
                        and l.kind = 'call_debit'), 0)::bigint,
           auth.uid() = any (c.short_of_money)
    from public.calls c
    join public.profiles o
      on o.id = case when c.caller_id = auth.uid() then c.callee_id else c.caller_id end
    where (c.caller_id = auth.uid() or c.callee_id = auth.uid())
      and c.ended_at is not null
    order by c.started_at desc
    limit least(greatest(max_rows, 1), 200);
end $$;

-- --------------------------------------------------------------- Test credit

-- Adds pretend money. p_request is made up by the app for each tap, so a tap
-- that is sent twice on a bad connection adds the money only once.
create function public.add_test_credit(p_paise int, p_request uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); key text; today bigint;
begin
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if not public.can_use_calls(uid) then raise exception 'calls are paused on this account'; end if;
  if (select value from public.wallet_config where wallet_config.key = 'test_credit_on') = 0 then
    raise exception 'test credit is turned off';
  end if;
  if p_request is null or p_paise is null or p_paise not in (5000, 10000, 20000) then
    raise exception 'that amount is not allowed' using errcode = '22023';
  end if;
  -- One at a time for each person, so two taps cannot both pass the limit.
  perform 1 from public.wallets where user_id = uid for update;
  key := 'topup:' || uid || ':' || p_request;
  if exists (select 1 from public.wallet_ledger l where l.idempotency_key = key) then return; end if;
  select coalesce(sum(l.amount_paise), 0) into today from public.wallet_ledger l
   where l.user_id = uid and l.kind = 'test_credit' and l.idempotency_key like 'topup:%'
     and l.created_at >= date_trunc('day', now() at time zone 'Asia/Kolkata')
                         at time zone 'Asia/Kolkata';
  if today + p_paise > (select value from public.wallet_config
                         where wallet_config.key = 'test_credit_daily_paise') then
    raise exception 'test credit limit for today';
  end if;
  perform public.post_ledger(uid, 'test_credit', p_paise, key);
end $$;

-- -------------------------------------------------------------------- Staff

-- Everything that does not add up. Empty when all is well.
create function public.billing_problems() returns table (what text, id text)
language sql stable security definer set search_path = '' as $$
  select 'balance differs from the ledger', w.user_id::text from public.wallets w
   where w.balance_paise <> (select coalesce(sum(l.amount_paise), 0)
                               from public.wallet_ledger l where l.user_id = w.user_id)
  union all
  select 'ended call is not settled', c.id::text from public.calls c
   where c.ended_at is not null and c.rate_id is not null
     and not exists (select 1 from public.call_settlements s where s.call_id = c.id)
  union all
  select 'reserve was not given back', c.id::text from public.calls c
   where c.ended_at is not null and c.rate_id is not null
     and (public.call_reserved(c.id, c.caller_id) <> 0
       or public.call_reserved(c.id, c.callee_id) <> 0)
  union all
  select 'charge differs from the time and the rate', s.call_id::text
    from public.call_settlements s
    join public.calls c on c.id = s.call_id
    join public.call_rates r on r.id = s.rate_id
   where s.connected_seconds <> c.connected_seconds
      or s.caller_charge_paise <> public.charge_for(s.connected_seconds, r)
      or s.callee_charge_paise <> public.charge_for(s.connected_seconds, r)
  union all
  select 'money taken differs from the settlement', s.call_id::text
    from public.call_settlements s join public.calls c on c.id = s.call_id
   where s.caller_charge_paise <> (select coalesce(-sum(l.amount_paise), 0) from public.wallet_ledger l
            where l.call_id = c.id and l.user_id = c.caller_id and l.kind = 'call_debit')
      or s.callee_charge_paise <> (select coalesce(-sum(l.amount_paise), 0) from public.wallet_ledger l
            where l.call_id = c.id and l.user_id = c.callee_id and l.kind = 'call_debit');
$$;

create function public.admin_billing() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare r public.call_rates := public.current_rate();
        day timestamptz := date_trunc('day', now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata';
begin
  perform public.require_admin('super_admin');
  return jsonb_build_object(
    'rate', jsonb_build_object('paise', r.paise, 'minutes', r.per_seconds / 60, 'since', r.starts_at),
    'next_rates', (select coalesce(jsonb_agg(jsonb_build_object(
                     'paise', n.paise, 'minutes', n.per_seconds / 60, 'from', n.starts_at)
                     order by n.starts_at), '[]'::jsonb)
                   from public.call_rates n where n.starts_at > now()),
    'calls_today',   (select count(*) from public.call_settlements where settled_at >= day),
    'seconds_today', (select coalesce(sum(connected_seconds), 0) from public.call_settlements where settled_at >= day),
    'charged_today_paise', (select coalesce(sum(caller_charge_paise + callee_charge_paise), 0)
                              from public.call_settlements where settled_at >= day),
    'wallets_total_paise', (select coalesce(sum(balance_paise), 0) from public.wallets),
    'problems', (select coalesce(jsonb_agg(jsonb_build_object('what', b.what, 'id', b.id)), '[]'::jsonb)
                   from (select * from public.billing_problems() limit 50) b));
end $$;

-- A new rate. It can never start in the past, and calls already running keep
-- the rate they began with.
create function public.admin_set_call_rate(
  p_paise int, p_minutes int, reason text, p_starts_at timestamptz default null)
returns void language plpgsql security definer set search_path = '' as $$
declare starts timestamptz := greatest(coalesce(p_starts_at, now()), now()); new_id int;
begin
  perform public.require_admin('super_admin');
  perform public.require_reason(reason);
  if p_paise is null or p_paise not between 1 and 100000
     or p_minutes is null or p_minutes not between 1 and 60 then
    raise exception 'that rate is not allowed' using errcode = '22023';
  end if;
  if p_starts_at < now() - interval '1 minute' then
    raise exception 'a rate cannot start in the past' using errcode = '22023';
  end if;
  insert into public.call_rates (paise, per_seconds, starts_at, created_by)
  values (p_paise, p_minutes * 60, starts, auth.uid()) returning id into new_id;
  insert into public.audit_logs (actor_id, action, target_type, target_id, reason, details)
  values (auth.uid(), 'set_call_rate', 'call_rate', new_id::text, reason,
          jsonb_build_object('paise', p_paise, 'minutes', p_minutes, 'starts_at', starts));
end $$;

-- What one person paid for their latest calls. Shows neither whom they talked
-- to nor what about.
create function public.admin_user_charges(target uuid, max_rows int default 20)
returns table (call_id uuid, started_at timestamptz, connected_seconds int,
               end_reason text, charge_paise bigint, refunded_paise bigint)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.require_admin('super_admin');
  return query
    select c.id, c.started_at, c.connected_seconds, c.end_reason,
           case when c.caller_id = target then s.caller_charge_paise else s.callee_charge_paise end,
           (select coalesce(sum(l.amount_paise), 0) from public.wallet_ledger l
             where l.call_id = c.id and l.user_id = target and l.kind = 'refund')::bigint
    from public.calls c join public.call_settlements s on s.call_id = c.id
    where c.caller_id = target or c.callee_id = target
    order by c.started_at desc
    limit least(greatest(max_rows, 1), 100);
end $$;

-- Gives one person back what one call cost them. Once for each person and call.
-- The old entries stay; the refund is a new line in the ledger.
create function public.admin_refund_call(call uuid, target uuid, reason text)
returns bigint language plpgsql security definer set search_path = '' as $$
declare paid bigint;
begin
  perform public.require_admin('super_admin');
  perform public.require_reason(reason);
  select case when c.caller_id = target then s.caller_charge_paise
              when c.callee_id = target then s.callee_charge_paise end into paid
    from public.calls c join public.call_settlements s on s.call_id = c.id
   where c.id = call;
  if paid is null then raise exception 'this person has no settled call with that id'; end if;
  if paid = 0 then raise exception 'this call cost nothing'; end if;
  if exists (select 1 from public.profiles p where p.id = target and p.status = 'closed') then
    raise exception 'this account is closed';
  end if;
  if not public.post_ledger(target, 'refund', paid, 'refund:' || call || ':' || target, call) then
    raise exception 'this call was already refunded';
  end if;
  insert into public.audit_logs (actor_id, action, target_type, target_id, reason, details)
  values (auth.uid(), 'refund_call', 'profile', target::text, reason,
          jsonb_build_object('call_id', call, 'paise', paid));
  return paid;
end $$;

-- ------------------------------------------------------------------- Access

revoke all on function
  public.billing_block_change(), public.current_rate(),
  public.charge_for(int, public.call_rates), public.seconds_for(bigint, public.call_rates),
  public.call_seconds_now(public.calls), public.call_reserved(uuid, uuid),
  public.call_money_left(uuid, uuid), public.call_seconds_paid(public.calls, uuid),
  public.lock_wallets(uuid, uuid), public.reserve_for_call(public.calls, uuid),
  public.settle_call(uuid), public.bill_call(uuid, uuid), public.billing_problems(),
  public.my_calls(int), public.add_test_credit(int, uuid),
  public.admin_billing(), public.admin_set_call_rate(int, int, text, timestamptz),
  public.admin_user_charges(uuid, int), public.admin_refund_call(uuid, uuid, text)
  from public, anon, authenticated;
grant execute on function
  public.my_calls(int), public.add_test_credit(int, uuid),
  public.admin_billing(), public.admin_set_call_rate(int, int, text, timestamptz),
  public.admin_user_charges(uuid, int), public.admin_refund_call(uuid, uuid, text)
  to authenticated;
