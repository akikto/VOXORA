-- VOXORA: matching and presence (phase P3).
--
-- What this file does (docs/VOXORA_MASTER.md, sections 02 and 09):
--   * Online / idle / searching / ringing / busy, kept fresh by heartbeats.
--   * A search request, and one receiver reserved per request at a time.
--     The unique index one_ringing_per_receiver makes double booking
--     impossible, not just unlikely.
--   * Hard rules: block, paused accounts, language, age, excluded gender,
--     role, and each receiver's own consent for sad/lonely calls and advice.
--   * Smart Matching widens only age and language, one at a time, and only
--     what the caller allowed. Mood, role, blocks and gender never widen.
--   * Continuous Search keeps going until cancelled, expired or unaffordable.
--   * A decline or a missed ring is never offered again to the same caller
--     for a while.
--
-- NOT done here: money (P5), the call itself (P4) and push notifications.
-- can_afford_call() below always says yes. P5 MUST replace it before any
-- real call or real money.
--
-- sweep_matching() must run every few seconds (Edge Function or pg_cron with
-- a seconds schedule). Without it, missed rings and dead searches linger.

-- ---------------------------------------------------------------- Settings

create table public.matching_config (
  key   text primary key,
  value int not null check (value > 0)
);
insert into public.matching_config (key, value) values
  ('ring_seconds', 20),
  ('step_seconds', 4),
  ('heartbeat_ttl_seconds', 30),
  ('request_ttl_seconds', 900),
  ('pair_cooldown_seconds', 600),
  ('recent_window_seconds', 3600);

create function public.cfg(k text) returns int
language sql stable security definer set search_path = '' as $$
  select value from public.matching_config where key = k;
$$;

-- P5 replaces this with a real balance and daily-limit check.
create function public.can_afford_call(uid uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select true;
$$;

-- ------------------------------------------------------------------ Tables

create table public.match_preferences (
  user_id        uuid primary key references public.profiles (id) on delete cascade,
  languages      text[] not null default array['bangla']
                 check (languages <@ array['bangla', 'hindi', 'english']
                        and cardinality(languages) >= 1),
  gender         text not null default 'unspecified'
                 check (gender in ('female', 'male', 'unspecified')),
  talk_role      text not null default 'both'
                 check (talk_role in ('talk', 'listen', 'both')),
  -- Sad and lonely calls are opt-in, so they are not in the default.
  accepted_moods text[] not null default array['fun', 'adda', 'heart']
                 check (accepted_moods <@ array['fun', 'adda', 'heart', 'sad', 'lonely']),
  advice_gives   text[] not null default '{}'
                 check (advice_gives <@ array['social', 'family']),
  advice_takes   text[] not null default '{}'
                 check (advice_takes <@ array['social', 'family'])
);

create table public.presence (
  user_id         uuid primary key references public.profiles (id) on delete cascade,
  online          boolean not null default false,
  activity        text not null default 'idle'
                  check (activity in ('idle', 'searching', 'ringing', 'busy')),
  available_since timestamptz,
  last_heartbeat  timestamptz not null default now()
);

create table public.match_requests (
  id              uuid primary key default gen_random_uuid(),
  caller_id       uuid not null references public.profiles (id) on delete cascade,
  mood            text check (mood in ('fun', 'adda', 'heart', 'sad', 'lonely', 'any')),
  advice_topic    text check (advice_topic in ('social', 'family')),
  advice_side     text check (advice_side in ('take', 'give')),
  role            text not null default 'talk' check (role in ('talk', 'listen', 'both')),
  languages       text[] not null default array['bangla']
                  check (languages <@ array['bangla', 'hindi', 'english']
                         and cardinality(languages) >= 1),
  age             text not null default 'all'
                  check (age in ('all', '18-25', '26-35', '36+')),
  partner         text not null default 'any' check (partner in ('any', 'female', 'male')),
  smart_matching  boolean not null default false,
  allowed_expansions text[] not null default '{}'
                  check (allowed_expansions <@ array['age', 'language']),
  widened         text[] not null default '{}',
  continuous      boolean not null default true,
  status          text not null default 'searching'
                  check (status in ('searching', 'ringing', 'matched',
                                    'cancelled', 'expired', 'stopped')),
  receiver_id     uuid references public.profiles (id) on delete set null,
  ring_expires_at timestamptz,
  call_id         uuid references public.calls (id),
  created_at      timestamptz not null default now(),
  expires_at      timestamptz not null,
  next_step_at    timestamptz not null,
  -- A request is either about a mood or about advice, never both.
  check ((mood is not null) <> (advice_topic is not null)),
  check (advice_topic is null or advice_side is not null),
  check ((status = 'ringing') = (receiver_id is not null and ring_expires_at is not null))
);
create unique index one_active_request_per_caller
  on public.match_requests (caller_id) where status in ('searching', 'ringing');
create unique index one_ringing_per_receiver
  on public.match_requests (receiver_id) where status = 'ringing';
create index match_requests_waiting_idx
  on public.match_requests (created_at) where status = 'searching';

create table public.match_attempts (
  id          bigserial primary key,
  request_id  uuid not null references public.match_requests (id) on delete cascade,
  caller_id   uuid not null references public.profiles (id) on delete cascade,
  receiver_id uuid not null references public.profiles (id) on delete cascade,
  outcome     text not null default 'ringing'
              check (outcome in ('ringing', 'accepted', 'declined', 'timeout',
                                 'cancelled', 'released')),
  created_at  timestamptz not null default now(),
  closed_at   timestamptz
);
create index match_attempts_pair_idx on public.match_attempts (caller_id, receiver_id, closed_at);
create index match_attempts_request_idx on public.match_attempts (request_id);

alter table public.matching_config   enable row level security;
alter table public.match_preferences enable row level security;
alter table public.presence          enable row level security;
alter table public.match_requests    enable row level security;
alter table public.match_attempts    enable row level security;
revoke all on public.matching_config, public.match_preferences, public.presence,
  public.match_requests, public.match_attempts from anon, authenticated;
revoke all on sequence public.match_attempts_id_seq from anon, authenticated;

-- ------------------------------------------------------------ Pure helpers

-- A talker needs a listener and the other way round. "both" fits anyone.
create function public.role_matches(a text, b text) returns boolean
language sql immutable set search_path = '' as $$
  select a = 'both' or b = 'both' or a <> b;
$$;

-- The next thing Smart Matching may widen for this request, or null. Steps
-- that would change nothing are skipped. The order is fixed: age, language.
create function public.next_expansion(r public.match_requests) returns text
language sql stable set search_path = '' as $$
  select s.step
  from unnest(array['age', 'language']) with ordinality as s(step, ord)
  where r.smart_matching
    and s.step = any (r.allowed_expansions)
    and not s.step = any (r.widened)
    and case s.step when 'age' then r.age <> 'all'
                    else cardinality(r.languages) < 3 end
  order by s.ord
  limit 1;
$$;

-- ---------------------------------------------------------- Core: matching

-- Picks and locks the best free receiver for a request, or returns null.
-- "for update skip locked" means two searches at the same moment can never
-- take the same person.
create function public.pick_receiver(r public.match_requests) returns uuid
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
    and p.last_heartbeat > now() - make_interval(secs => public.cfg('heartbeat_ttl_seconds'))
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

-- Gives one waiting request its next chance: find someone, or widen with the
-- caller's permission, or stop if the search was not continuous.
create function public.dispatch_request(req uuid) returns void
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
     set status = 'ringing', receiver_id = pick,
         ring_expires_at = now() + make_interval(secs => public.cfg('ring_seconds'))
   where id = r.id;
  insert into public.match_attempts (request_id, caller_id, receiver_id)
  values (r.id, r.caller_id, pick);
end $$;

create function public.dispatch_waiting() returns void
language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  for r in select id from public.match_requests
            where status = 'searching' order by created_at loop
    perform public.dispatch_request(r.id);
  end loop;
end $$;

-- Takes the receiver off a ringing request and sends the request back to
-- searching. The caller decides what happens to the request after that.
create function public.release_ringing(req uuid, result text) returns void
language plpgsql security definer set search_path = '' as $$
declare r public.match_requests;
begin
  select * into r from public.match_requests
   where id = req and status = 'ringing' for update;
  if r.id is null then return; end if;
  update public.match_attempts a
     set outcome = result, closed_at = now()
   where a.request_id = req and a.receiver_id = r.receiver_id and a.outcome = 'ringing';
  update public.presence set activity = 'idle'
   where user_id = r.receiver_id and activity = 'ringing';
  update public.match_requests
     set status = 'searching', receiver_id = null, ring_expires_at = null
   where id = req;
end $$;

-- Turns someone's calling off: used when an account is paused.
create function public.pause_matching(uid uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare r record;
begin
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

create function public.profiles_pause_trigger() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform public.pause_matching(new.id);
  return new;
end $$;
create trigger profiles_pause after update of status on public.profiles
  for each row
  when (new.status is distinct from old.status and new.status <> 'active')
  execute function public.profiles_pause_trigger();

-- A new block ends any ring between the two people at once.
create function public.blocks_release_trigger() returns trigger
language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  for r in select id from public.match_requests
            where status = 'ringing'
              and ((caller_id = new.blocker_id and receiver_id = new.blocked_id)
                or (caller_id = new.blocked_id and receiver_id = new.blocker_id)) loop
    perform public.release_ringing(r.id, 'released');
  end loop;
  perform public.dispatch_waiting();
  return new;
end $$;
create trigger blocks_release after insert on public.blocks
  for each row execute function public.blocks_release_trigger();

-- ------------------------------------------------------ People: preferences

create function public.set_match_preferences(
  p_languages text[] default null, p_gender text default null,
  p_talk_role text default null, p_accepted_moods text[] default null,
  p_advice_gives text[] default null, p_advice_takes text[] default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'sign in first' using errcode = '42501'; end if;
  insert into public.match_preferences (user_id) values (auth.uid())
  on conflict do nothing;
  update public.match_preferences set
    languages      = coalesce(p_languages, languages),
    gender         = coalesce(p_gender, gender),
    talk_role      = coalesce(p_talk_role, talk_role),
    accepted_moods = coalesce(p_accepted_moods, accepted_moods),
    advice_gives   = coalesce(p_advice_gives, advice_gives),
    advice_takes   = coalesce(p_advice_takes, advice_takes)
  where user_id = auth.uid();
end $$;

-- ---------------------------------------------------------- People: presence

create function public.set_presence(go_online boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); r record;
begin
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

create function public.heartbeat() returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'sign in first' using errcode = '42501'; end if;
  update public.presence set last_heartbeat = now() where user_id = auth.uid();
end $$;

-- ------------------------------------------------------ People: search, ring

create function public.start_search(
  p_mood text default null, p_advice_topic text default null,
  p_advice_side text default null, p_role text default 'talk',
  p_languages text[] default array['bangla'], p_age text default 'all',
  p_partner text default 'any', p_smart boolean default false,
  p_expansions text[] default array['age', 'language'],
  p_continuous boolean default true)
returns uuid language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); new_id uuid; act text;
begin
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

create function public.cancel_search() returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); r record;
begin
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  for r in select id from public.match_requests
            where caller_id = uid and status in ('searching', 'ringing') loop
    perform public.release_ringing(r.id, 'cancelled');
    update public.match_requests set status = 'cancelled' where id = r.id;
  end loop;
  update public.presence set activity = 'idle'
   where user_id = uid and activity = 'searching';
  perform public.dispatch_waiting();
end $$;

-- Returns the call id when the receiver accepts. Returns null when the ring
-- is over, was declined, or can no longer go ahead.
create function public.respond_to_request(req uuid, accept boolean)
returns uuid language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); r public.match_requests; new_call uuid;
begin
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

create function public.end_call(call uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); c record;
begin
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  update public.calls set ended_at = now()
   where id = call and ended_at is null and (caller_id = uid or callee_id = uid)
  returning caller_id, callee_id into c;
  if c.caller_id is null then return; end if;
  update public.presence
     set activity = 'idle',
         available_since = case when online then now() else null end
   where user_id in (c.caller_id, c.callee_id) and activity = 'busy';
  perform public.dispatch_waiting();
end $$;

-- What the receiver sees while their phone rings. Never any phone number.
create function public.my_incoming()
returns table (request_id uuid, caller_id uuid, caller_name text, mood text,
               advice_topic text, advice_side text, caller_role text,
               ring_expires_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'sign in first' using errcode = '42501'; end if;
  return query
    select r.id, r.caller_id, p.display_name, r.mood, r.advice_topic,
           r.advice_side, r.role, r.ring_expires_at
    from public.match_requests r join public.profiles p on p.id = r.caller_id
    where r.receiver_id = auth.uid() and r.status = 'ringing'
      and r.ring_expires_at > now();
end $$;

-- What the caller sees about their own latest search.
create function public.my_search()
returns table (id uuid, status text, widened text[], call_id uuid,
               next_step_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'sign in first' using errcode = '42501'; end if;
  return query
    select r.id, r.status, r.widened, r.call_id, r.next_step_at
    from public.match_requests r where r.caller_id = auth.uid()
    order by r.created_at desc limit 1;
end $$;

-- ------------------------------------------------------------------ Sweeper

-- Run every few seconds by the server. Ends missed rings and dead searches
-- and gives waiting searches their next chance.
create function public.sweep_matching() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare r record; missed int := 0; lost int := 0; old int := 0; broke int := 0;
begin
  for r in select id from public.match_requests
            where status = 'ringing' and ring_expires_at <= now() loop
    perform public.release_ringing(r.id, 'timeout');
    missed := missed + 1;
  end loop;

  -- The caller's app stopped sending heartbeats: end their search.
  for r in select q.id, q.caller_id from public.match_requests q
            join public.presence p on p.user_id = q.caller_id
           where q.status in ('searching', 'ringing')
             and p.last_heartbeat < now() - make_interval(secs => public.cfg('heartbeat_ttl_seconds')) loop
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

  perform public.dispatch_waiting();
  return jsonb_build_object('missed_rings', missed, 'lost_callers', lost,
                            'expired', old, 'stopped_no_money', broke);
end $$;

-- ------------------------------------------------------------------- Access

revoke all on function
  public.cfg(text), public.can_afford_call(uuid),
  public.role_matches(text, text), public.next_expansion(public.match_requests),
  public.pick_receiver(public.match_requests), public.dispatch_request(uuid),
  public.dispatch_waiting(), public.release_ringing(uuid, text),
  public.pause_matching(uuid), public.profiles_pause_trigger(),
  public.blocks_release_trigger(), public.sweep_matching(),
  public.set_match_preferences(text[], text, text, text[], text[], text[]),
  public.set_presence(boolean), public.heartbeat(),
  public.start_search(text, text, text, text, text[], text, text, boolean, text[], boolean),
  public.cancel_search(), public.respond_to_request(uuid, boolean),
  public.end_call(uuid), public.my_incoming(), public.my_search()
  from public, anon, authenticated;

grant execute on function
  public.set_match_preferences(text[], text, text, text[], text[], text[]),
  public.set_presence(boolean), public.heartbeat(),
  public.start_search(text, text, text, text, text[], text, text, boolean, text[], boolean),
  public.cancel_search(), public.respond_to_request(uuid, boolean),
  public.end_call(uuid), public.my_incoming(), public.my_search()
  to authenticated;

-- The server's own role runs the sweeper. (Absent in plain Postgres.)
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    grant execute on function public.sweep_matching() to service_role;
  end if;
end $$;
