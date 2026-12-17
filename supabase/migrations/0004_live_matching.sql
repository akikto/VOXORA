-- VOXORA: live matching for the app (phase P3).
--
-- 0002 built matching inside the database. This file makes it usable by real
-- phones (docs/VOXORA_MASTER.md, sections 02, 09 and Part 2, 3 and 4):
--   * sync_matching(): the one function the app polls. It is the heartbeat,
--     and it answers "am I ringing, searching, or in a call?" in one reply.
--   * The sweeper runs by itself: whenever any app polls and the last sweep is
--     old, that poll sweeps. No scheduled job has to be set up.
--   * can_afford_call() now looks at the real wallet and the daily limit.
--     (Calls still cost nothing until P5 adds settlement.)
--   * call_favourite(): rings one person, only when both have added the other.
--   * Push: a person whose app is closed can still ring. The message carries
--     only the request id, never a name or a mood.
--   * A call whose two phones stopped answering is closed, so nobody stays
--     "busy" for ever.
--
-- Run after 0001, 0002 and 0003.

-- ---------------------------------------------------------------- Settings

insert into public.matching_config (key, value) values
  ('push_ring_seconds', 35),      -- longer ring when the app must first open
  ('push_reach_seconds', 14400),  -- how long a closed app still counts as online
  ('push_miss_limit', 3),         -- missed rings before going offline by itself
  ('favourite_ring_limit', 3),    -- rings to the same favourite per cooldown
  ('call_lost_seconds', 60),      -- a call ends when a phone is silent this long
  ('sweep_every_seconds', 4);

-- ------------------------------------------------------------------ Columns

alter table public.calls
  add column end_reason text check (end_reason in ('hangup', 'lost'));
alter table public.presence
  add column missed_rings int not null default 0;
alter table public.match_requests
  -- True for a favourite's call: it rings one person and is never passed on.
  add column direct boolean not null default false;

-- ------------------------------------------------------------------- Tables

create table public.push_devices (
  token      text primary key check (char_length(token) between 20 and 4096),
  user_id    uuid not null references public.profiles (id) on delete cascade,
  platform   text not null default 'android' check (platform in ('android', 'ios', 'web')),
  updated_at timestamptz not null default now()
);
create index push_devices_user_idx on public.push_devices (user_id, updated_at desc);

-- Written in the same transaction as the ring, sent afterwards by the
-- push-incoming Edge Function.
create table public.push_outbox (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references public.profiles (id) on delete cascade,
  request_id uuid not null references public.match_requests (id) on delete cascade,
  created_at timestamptz not null default now(),
  claimed_at timestamptz
);
create index push_outbox_waiting_idx on public.push_outbox (id) where claimed_at is null;

-- One row. Remembers when the sweeper last ran.
create table public.matching_state (
  only_row   boolean primary key default true check (only_row),
  last_sweep timestamptz not null default 'epoch'
);
insert into public.matching_state default values;

alter table public.push_devices   enable row level security;
alter table public.push_outbox    enable row level security;
alter table public.matching_state enable row level security;
revoke all on public.push_devices, public.push_outbox, public.matching_state
  from anon, authenticated;
revoke all on sequence public.push_outbox_id_seq from anon, authenticated;

-- -------------------------------------------------------------------- Money

create function public.spent_today_paise(uid uuid) returns bigint
language sql stable security definer set search_path = '' as $$
  select coalesce(-sum(amount_paise), 0)::bigint from public.wallet_ledger
   where user_id = uid and kind = 'call_debit'
     and created_at >= date_trunc('day', now() at time zone 'Asia/Kolkata')
                       at time zone 'Asia/Kolkata';
$$;

-- Both the balance and what is left of today's limit must cover the minimum
-- (D5). No wallet means no calls.
create or replace function public.can_afford_call(uid uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.wallets w
    cross join (select value from public.wallet_config where key = 'minimum_paise') m
    where w.user_id = uid
      and w.balance_paise >= m.value
      and w.daily_limit_paise - public.spent_today_paise(uid) >= m.value);
$$;

-- ---------------------------------------------------------------- Reachable

-- The app is open and answering right now.
create function public.is_fresh(p public.presence) returns boolean
language sql stable security definer set search_path = '' as $$
  select p.last_heartbeat > now() - make_interval(secs => public.cfg('heartbeat_ttl_seconds'));
$$;

-- Open app, or a closed app on a phone that can be woken by a push message.
create function public.is_reachable(p public.presence) returns boolean
language sql stable security definer set search_path = '' as $$
  select p.online and (
    public.is_fresh(p)
    or (p.last_heartbeat > now() - make_interval(secs => public.cfg('push_reach_seconds'))
        and exists (select 1 from public.push_devices d where d.user_id = p.user_id)));
$$;

-- ----------------------------------------------------- Core, as 0002 + push

-- Same rules as 0002. New: a closed app with push also counts, after the
-- people whose app is open.
create or replace function public.pick_receiver(r public.match_requests) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  pick uuid;
  wanted text[] := case when 'language' = any (r.widened)
                        then array['bangla', 'hindi', 'english']
                        else r.languages end;
begin
  select p.user_id into pick
  from public.presence p
  join public.profiles pr on pr.id = p.user_id
  join public.match_preferences mp on mp.user_id = p.user_id
  where p.online
    and p.activity = 'idle'
    and public.is_reachable(p)
    and public.are_matchable(r.caller_id, p.user_id)
    and public.can_afford_call(p.user_id)
    and mp.languages && wanted
    and ('age' = any (r.widened) or r.age = 'all' or pr.age_band = r.age)
    and (r.partner = 'any' or mp.gender = r.partner)
    and (r.advice_topic is not null or public.role_matches(mp.talk_role, r.role))
    and case
          when r.advice_topic is not null then
            case r.advice_side
              when 'take' then r.advice_topic = any (mp.advice_gives)
              else r.advice_topic = any (mp.advice_takes)
            end
          when r.mood = 'any' then cardinality(mp.accepted_moods) > 0
          else r.mood = any (mp.accepted_moods)
        end
    -- Never offer this request to the same person twice.
    and not exists (select 1 from public.match_attempts a
                    where a.request_id = r.id and a.receiver_id = p.user_id)
    -- A decline or a missed ring is not repeated for the same caller soon.
    and not exists (select 1 from public.match_attempts a
                    where a.caller_id = r.caller_id and a.receiver_id = p.user_id
                      and a.outcome in ('declined', 'timeout')
                      and a.closed_at > now() - make_interval(secs => public.cfg('pair_cooldown_seconds')))
  order by
    public.is_fresh(p) desc,
    p.available_since nulls last,
    (select count(*) from public.calls c
      where c.callee_id = p.user_id
        and c.started_at > now() - make_interval(secs => public.cfg('recent_window_seconds'))),
    cardinality(array(select unnest(mp.languages) intersect select unnest(wanted))) desc,
    p.user_id
  limit 1
  for update of p skip locked;
  return pick;
end $$;

-- How long this person's phone should ring.
create function public.ring_until(receiver uuid) returns timestamptz
language sql stable security definer set search_path = '' as $$
  select now() + make_interval(secs => public.cfg(
    case when public.is_fresh(p) then 'ring_seconds' else 'push_ring_seconds' end))
  from public.presence p where p.user_id = receiver;
$$;

-- As 0002, except that the length of the ring comes from ring_until().
create or replace function public.dispatch_request(req uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare r public.match_requests; pick uuid; step text;
begin
  select * into r from public.match_requests
   where id = req and status = 'searching' for update skip locked;
  if r.id is null then return; end if;

  pick := public.pick_receiver(r);

  if pick is null and r.next_step_at <= now() then
    step := public.next_expansion(r);
    if step is not null then
      update public.match_requests
         set widened = widened || step,
             next_step_at = now() + make_interval(secs => public.cfg('step_seconds'))
       where id = r.id returning * into r;
      pick := public.pick_receiver(r);
    end if;
  end if;

  if pick is null then
    if not r.continuous and r.next_step_at <= now()
       and public.next_expansion(r) is null then
      update public.match_requests set status = 'stopped' where id = r.id;
      update public.presence set activity = 'idle'
       where user_id = r.caller_id and activity = 'searching';
    end if;
    return;
  end if;

  update public.presence set activity = 'ringing' where user_id = pick;
  update public.match_requests
     set status = 'ringing', receiver_id = pick, ring_expires_at = public.ring_until(pick)
   where id = r.id;
  insert into public.match_attempts (request_id, caller_id, receiver_id)
  values (r.id, r.caller_id, pick);
end $$;

-- As 0002, with two additions: a favourite's call stops instead of going on
-- to strangers, and someone who keeps missing rings with a closed app is
-- taken offline, so callers do not wait for a phone nobody is looking at.
create or replace function public.release_ringing(req uuid, result text) returns void
language plpgsql security definer set search_path = '' as $$
declare r public.match_requests;
begin
  select * into r from public.match_requests
   where id = req and status = 'ringing' for update;
  if r.id is null then return; end if;
  update public.match_attempts a
     set outcome = result, closed_at = now()
   where a.request_id = req and a.receiver_id = r.receiver_id and a.outcome = 'ringing';
  update public.presence p
     set activity = 'idle',
         missed_rings = case when result = 'timeout' and not public.is_fresh(p)
                             then p.missed_rings + 1 else p.missed_rings end
   where p.user_id = r.receiver_id and p.activity = 'ringing';
  update public.presence
     set online = false, available_since = null, missed_rings = 0
   where user_id = r.receiver_id and online
     and missed_rings >= public.cfg('push_miss_limit');
  update public.match_requests
     set status = case when r.direct then 'stopped' else 'searching' end,
         receiver_id = null, ring_expires_at = null
   where id = req;
  if r.direct then
    update public.presence set activity = 'idle'
     where user_id = r.caller_id and activity = 'searching';
  end if;
end $$;

-- -------------------------------------------------------------- One at a time

-- Searching, ringing, answering and hanging up each touch two people. Two of
-- these running at once could wait for each other and fail (a deadlock), so
-- they take turns. Each takes a few milliseconds. This lock must come before
-- any row is changed. When one database is no longer fast enough for this, it
-- is time for the separate matching service in Part 2 of the master document.
create function public.matching_lock() returns void
language sql set search_path = '' as $$
  select pg_advisory_xact_lock(7440124);
$$;

-- These four are exactly as in 0002, plus the lock.
create or replace function public.start_search(
  p_mood text default null, p_advice_topic text default null,
  p_advice_side text default null, p_role text default 'talk',
  p_languages text[] default array['bangla'], p_age text default 'all',
  p_partner text default 'any', p_smart boolean default false,
  p_expansions text[] default array['age', 'language'],
  p_continuous boolean default true)
returns uuid language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); new_id uuid; act text;
begin
  perform public.matching_lock();
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if not public.can_use_calls(uid) then raise exception 'calls are paused on this account'; end if;
  if not public.can_afford_call(uid) then raise exception 'not enough balance for a call'; end if;
  insert into public.presence (user_id) values (uid) on conflict do nothing;
  insert into public.match_preferences (user_id) values (uid) on conflict do nothing;
  select activity into act from public.presence where user_id = uid for update;
  if act <> 'idle' then raise exception 'you are already searching or on a call'; end if;
  update public.presence set activity = 'searching', last_heartbeat = now()
   where user_id = uid;
  insert into public.match_requests
    (caller_id, mood, advice_topic, advice_side, role, languages, age, partner,
     smart_matching, allowed_expansions, continuous, expires_at, next_step_at)
  values
    (uid, p_mood, p_advice_topic, p_advice_side, p_role, p_languages, p_age, p_partner,
     p_smart, p_expansions, p_continuous,
     now() + make_interval(secs => public.cfg('request_ttl_seconds')),
     now() + make_interval(secs => public.cfg('step_seconds')))
  returning id into new_id;
  perform public.dispatch_request(new_id);
  return new_id;
end $$;

create or replace function public.respond_to_request(req uuid, accept boolean)
returns uuid language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); r public.match_requests; new_call uuid;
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

  if not (public.are_matchable(r.caller_id, uid)
          and public.can_afford_call(r.caller_id)
          and public.can_afford_call(uid)) then
    perform public.release_ringing(req, 'released');
    perform public.dispatch_waiting();
    return null;
  end if;

  insert into public.calls (caller_id, callee_id) values (r.caller_id, uid)
  returning id into new_call;
  update public.match_attempts
     set outcome = 'accepted', closed_at = now()
   where request_id = req and receiver_id = uid and outcome = 'ringing';
  update public.match_requests
     set status = 'matched', call_id = new_call, ring_expires_at = null
   where id = req;
  update public.presence set activity = 'busy' where user_id in (r.caller_id, uid);
  return new_call;
end $$;

create or replace function public.set_presence(go_online boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); r record;
begin
  perform public.matching_lock();
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if go_online and not public.can_use_calls(uid) then
    raise exception 'calls are paused on this account';
  end if;
  insert into public.match_preferences (user_id) values (uid) on conflict do nothing;
  insert into public.presence (user_id) values (uid) on conflict do nothing;
  if go_online then
    update public.presence
       set available_since = case when online then available_since else now() end,
           online = true, last_heartbeat = now()
     where user_id = uid;
  else
    for r in select id from public.match_requests
              where receiver_id = uid and status = 'ringing' loop
      perform public.release_ringing(r.id, 'released');
    end loop;
    update public.presence
       set online = false, available_since = null, last_heartbeat = now()
     where user_id = uid;
  end if;
  perform public.dispatch_waiting();
end $$;

create or replace function public.blocks_release_trigger() returns trigger
language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  perform public.matching_lock();
  for r in select id from public.match_requests
            where status = 'ringing'
              and ((caller_id = new.blocker_id and receiver_id = new.blocked_id)
                or (caller_id = new.blocked_id and receiver_id = new.blocker_id)) loop
    perform public.release_ringing(r.id, 'released');
  end loop;
  perform public.dispatch_waiting();
  return new;
end $$;

-- --------------------------------------------------------------- Call ending

-- The one place that closes a call. P5 adds settlement here.
create function public.finish_call(call uuid, reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare c record;
begin
  update public.calls set ended_at = now(), end_reason = reason
   where id = call and ended_at is null
  returning caller_id, callee_id into c;
  if c.caller_id is null then return; end if;
  update public.presence
     set activity = 'idle',
         available_since = case when online then now() else null end
   where user_id in (c.caller_id, c.callee_id) and activity = 'busy';
  perform public.dispatch_waiting();
end $$;

create or replace function public.end_call(call uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  perform public.matching_lock();
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if exists (select 1 from public.calls c
              where c.id = call and (c.caller_id = uid or c.callee_id = uid)) then
    perform public.finish_call(call, 'hangup');
  end if;
end $$;

-- As 0002. Also closes a call that was answered in the same moment as the
-- caller pressed cancel, so nobody is pulled into a call they had given up.
-- The app never calls this while it is showing a call.
create or replace function public.cancel_search() returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); r record;
begin
  perform public.matching_lock();
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  for r in select id from public.match_requests
            where caller_id = uid and status in ('searching', 'ringing') loop
    perform public.release_ringing(r.id, 'cancelled');
    update public.match_requests set status = 'cancelled' where id = r.id;
  end loop;
  for r in select id from public.calls where caller_id = uid and ended_at is null loop
    perform public.finish_call(r.id, 'hangup');
  end loop;
  update public.presence set activity = 'idle'
   where user_id = uid and activity = 'searching';
  perform public.dispatch_waiting();
end $$;

-- As 0002, plus the lock.
create or replace function public.pause_matching(uid uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  perform public.matching_lock();
  for r in select id from public.match_requests
            where caller_id = uid and status in ('searching', 'ringing') loop
    perform public.release_ringing(r.id, 'cancelled');
    update public.match_requests set status = 'cancelled' where id = r.id;
  end loop;
  for r in select id from public.match_requests
            where receiver_id = uid and status = 'ringing' loop
    perform public.release_ringing(r.id, 'released');
  end loop;
  update public.presence
     set online = false, available_since = null,
         activity = case when activity = 'busy' then 'busy' else 'idle' end
   where user_id = uid;
  perform public.dispatch_waiting();
end $$;

-- --------------------------------------------------------- Calling a favourite

-- Rings one favourite. Returns null when the person cannot take a call now.
-- The reason is deliberately not given: offline, busy, declined a moment ago
-- and blocked must all look the same to the caller.
create function public.call_favourite(target uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); act text; pick uuid; new_id uuid;
  since timestamptz := now() - make_interval(secs => public.cfg('pair_cooldown_seconds'));
begin
  perform public.matching_lock();
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if not public.can_use_calls(uid) then raise exception 'calls are paused on this account'; end if;
  if not public.can_afford_call(uid) then raise exception 'not enough balance for a call'; end if;
  if not exists (select 1 from public.favourites where user_id = uid and peer_id = target)
     or not exists (select 1 from public.favourites where user_id = target and peer_id = uid) then
    return null;
  end if;
  insert into public.presence (user_id) values (uid) on conflict do nothing;
  insert into public.match_preferences (user_id) values (uid) on conflict do nothing;
  select activity into act from public.presence where user_id = uid for update;
  if act <> 'idle' then raise exception 'you are already searching or on a call'; end if;

  select p.user_id into pick from public.presence p
   where p.user_id = target
     and p.activity = 'idle'
     and public.is_reachable(p)
     and public.are_matchable(uid, target)
     and public.can_afford_call(target)
     and not exists (select 1 from public.match_attempts a
                      where a.caller_id = uid and a.receiver_id = target
                        and a.outcome = 'declined' and a.closed_at > since)
     and (select count(*) from public.match_attempts a
           where a.caller_id = uid and a.receiver_id = target
             and a.created_at > since) < public.cfg('favourite_ring_limit')
   for update of p;
  if pick is null then return null; end if;

  update public.presence set activity = 'searching', last_heartbeat = now()
   where user_id = uid;
  update public.presence set activity = 'ringing' where user_id = pick;
  insert into public.match_requests
    (caller_id, mood, role, languages, continuous, direct, status,
     receiver_id, ring_expires_at, expires_at, next_step_at)
  values
    (uid, 'adda', 'both',
     (select languages from public.match_preferences where user_id = uid),
     false, true, 'ringing', pick, public.ring_until(pick),
     now() + make_interval(secs => public.cfg('request_ttl_seconds')), now())
  returning id into new_id;
  insert into public.match_attempts (request_id, caller_id, receiver_id)
  values (new_id, uid, pick);
  return new_id;
end $$;

-- Free, busy or offline, only for people who have added each other.
create function public.my_favourite_states()
returns table (peer_id uuid, state text)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'sign in first' using errcode = '42501'; end if;
  return query
    select f.peer_id,
           case when p.user_id is null then 'offline'
                when p.activity = 'busy' then 'busy'
                when p.activity <> 'idle' and public.is_fresh(p) then 'busy'
                when public.is_reachable(p) and public.can_afford_call(f.peer_id) then 'free'
                else 'offline' end
    from public.favourites f
    join public.favourites g on g.user_id = f.peer_id and g.peer_id = f.user_id
    left join public.presence p on p.user_id = f.peer_id
    where f.user_id = auth.uid() and public.are_matchable(f.user_id, f.peer_id);
end $$;

-- --------------------------------------------------------------------- Push

create function public.register_push_device(p_token text, p_platform text default 'android')
returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if not public.can_use_calls(uid) then return; end if;
  -- A phone belongs to whoever signed in on it last.
  insert into public.push_devices (token, user_id, platform)
  values (p_token, uid, p_platform)
  on conflict (token) do update
    set user_id = excluded.user_id, platform = excluded.platform, updated_at = now();
  delete from public.push_devices d
   where d.user_id = uid and d.token not in (
     select k.token from public.push_devices k
      where k.user_id = uid order by k.updated_at desc, k.token limit 3);
end $$;

create function public.unregister_push_device(p_token text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'sign in first' using errcode = '42501'; end if;
  delete from public.push_devices where token = p_token and user_id = auth.uid();
end $$;

-- Every ring to a person with a registered phone queues one message. If the
-- app is open the phone shows nothing extra; the app just refreshes sooner.
create function public.queue_push() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.push_devices where user_id = new.receiver_id) then
    insert into public.push_outbox (user_id, request_id) values (new.receiver_id, new.id);
  end if;
  return new;
end $$;
create trigger match_requests_push_insert after insert on public.match_requests
  for each row when (new.status = 'ringing') execute function public.queue_push();
create trigger match_requests_push_update after update of status on public.match_requests
  for each row when (new.status = 'ringing' and old.status is distinct from 'ringing')
  execute function public.queue_push();

-- For the Edge Function only. Takes waiting messages so that no two runs send
-- the same one. Rings that are already over are dropped, not sent late.
create function public.claim_push_jobs(max_rows int default 20)
returns table (request_id uuid, app_language text, seconds_left int, tokens text[])
language plpgsql security definer set search_path = '' as $$
begin
  return query
    with taken as (
      update public.push_outbox o set claimed_at = now()
       where o.id in (select w.id from public.push_outbox w
                       where w.claimed_at is null order by w.id
                       limit least(greatest(max_rows, 1), 100)
                       for update skip locked)
      returning o.user_id, o.request_id)
    select t.request_id, pr.app_language,
           ceil(extract(epoch from r.ring_expires_at - now()))::int,
           array(select d.token from public.push_devices d
                  where d.user_id = t.user_id order by d.updated_at desc)
    from taken t
    join public.match_requests r on r.id = t.request_id
    join public.profiles pr on pr.id = t.user_id
    where r.status = 'ringing' and r.receiver_id = t.user_id
      and r.ring_expires_at > now()
      and exists (select 1 from public.push_devices d where d.user_id = t.user_id);
end $$;

-- The push service said these phones no longer have the app.
create function public.drop_push_tokens(p_tokens text[]) returns void
language sql security definer set search_path = '' as $$
  delete from public.push_devices where token = any (p_tokens);
$$;

-- A closed account keeps no phone.
create function public.profiles_drop_devices() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.push_devices where user_id = new.id;
  return new;
end $$;
create trigger profiles_closed_devices after update of status on public.profiles
  for each row when (new.status = 'closed' and old.status <> 'closed')
  execute function public.profiles_drop_devices();

-- ------------------------------------------------------------------ Sweeper

-- As 0002, plus lost calls and old push rows.
create or replace function public.sweep_matching() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare r record; missed int := 0; lost int := 0; old int := 0; broke int := 0;
        dead int := 0;
begin
  perform public.matching_lock();
  update public.matching_state set last_sweep = now();

  for r in select id from public.match_requests
            where status = 'ringing' and ring_expires_at <= now() loop
    perform public.release_ringing(r.id, 'timeout');
    missed := missed + 1;
  end loop;

  -- The caller's app stopped sending heartbeats: end their search.
  for r in select q.id, q.caller_id from public.match_requests q
            join public.presence p on p.user_id = q.caller_id
           where q.status in ('searching', 'ringing') and not public.is_fresh(p) loop
    perform public.release_ringing(r.id, 'cancelled');
    update public.match_requests set status = 'cancelled' where id = r.id;
    update public.presence set activity = 'idle'
     where user_id = r.caller_id and activity = 'searching';
    lost := lost + 1;
  end loop;

  for r in select id, caller_id from public.match_requests
            where status = 'searching' and expires_at <= now() loop
    update public.match_requests set status = 'expired' where id = r.id;
    update public.presence set activity = 'idle'
     where user_id = r.caller_id and activity = 'searching';
    old := old + 1;
  end loop;

  -- A continuous search also ends when the caller can no longer pay.
  for r in select id, caller_id from public.match_requests
            where status = 'searching' loop
    if not public.can_afford_call(r.caller_id) then
      update public.match_requests set status = 'stopped' where id = r.id;
      update public.presence set activity = 'idle'
       where user_id = r.caller_id and activity = 'searching';
      broke := broke + 1;
    end if;
  end loop;

  -- One of the two phones has gone silent for too long.
  for r in select c.id from public.calls c
            where c.ended_at is null
              and exists (select 1 from public.presence p
                           where p.user_id in (c.caller_id, c.callee_id)
                             and p.activity = 'busy'
                             and p.last_heartbeat < now()
                                 - make_interval(secs => public.cfg('call_lost_seconds'))) loop
    perform public.finish_call(r.id, 'lost');
    dead := dead + 1;
  end loop;

  delete from public.push_outbox where created_at < now() - interval '1 day';

  perform public.dispatch_waiting();
  return jsonb_build_object('missed_rings', missed, 'lost_callers', lost,
                            'expired', old, 'stopped_no_money', broke,
                            'lost_calls', dead);
end $$;

-- --------------------------------------------------------------- The app's poll

-- The app calls this every few seconds while it is open. It keeps the person
-- "here", keeps matching moving, and returns everything the screens need.
-- Other people appear only as an id and a display name.
create function public.sync_matching() returns jsonb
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
           'seconds', floor(extract(epoch from now() - c.started_at))::int)
    into talk
    from public.calls c
    join public.profiles o
      on o.id = case when c.caller_id = uid then c.callee_id else c.caller_id end
   where (c.caller_id = uid or c.callee_id = uid) and c.ended_at is null
   order by c.started_at desc limit 1;

  return jsonb_build_object('account_status', account, 'online', me.online,
                            'search', search, 'incoming', ring, 'call', talk);
end $$;

-- A running call is looked up on every poll.
create index calls_open_caller_idx on public.calls (caller_id) where ended_at is null;
create index calls_open_callee_idx on public.calls (callee_id) where ended_at is null;
create index match_requests_caller_idx on public.match_requests (caller_id, created_at desc);

-- ------------------------------------------------------------------- Access

revoke all on function
  public.spent_today_paise(uuid), public.is_fresh(public.presence),
  public.is_reachable(public.presence), public.ring_until(uuid),
  public.matching_lock(), public.finish_call(uuid, text), public.queue_push(), public.profiles_drop_devices(),
  public.claim_push_jobs(int), public.drop_push_tokens(text[]),
  public.call_favourite(uuid), public.my_favourite_states(),
  public.register_push_device(text, text), public.unregister_push_device(text),
  public.sync_matching(),
  -- Harmless helpers that 0001 left open.
  public.audit_hash(text, uuid, text, text, text, text, jsonb, uuid, timestamptz),
  public.audit_before_insert(), public.audit_block_change()
  from public, anon, authenticated;

grant execute on function
  public.call_favourite(uuid), public.my_favourite_states(),
  public.register_push_device(text, text), public.unregister_push_device(text),
  public.sync_matching()
  to authenticated;

-- The Edge Function signs in as the server. (Absent in plain Postgres.)
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    grant execute on function public.claim_push_jobs(int),
      public.drop_push_tokens(text[]) to service_role;
  end if;
end $$;
