-- VOXORA: accounts, test wallet, history and favourites (phase P2).
--
-- Rules from docs/VOXORA_MASTER.md that this file enforces in the database:
--   * Sign-in needs no phone number. The app signs in with Supabase's
--     anonymous sign-in, and create_profile() turns that session into a
--     VOXORA account. No column or function here holds a phone number.
--   * 18+ is declared and the terms version is recorded when the profile is
--     made (D1: self-declaration is for testing only; real 18+ checking is a
--     gate before real money).
--   * Money is integer paise only. Every change to a balance is one ledger
--     row that can never be edited or deleted (section 03.5, D9). Only test
--     credit exists; there is no way to add real money here.
--   * People see other people only by display name, and only through the
--     functions below (call history, favourites, blocked list).
--
-- Run after 0001 and 0002. Nothing here changes what those files do.
-- can_afford_call() is still the P2/P3 placeholder that always says yes. P5
-- replaces it with a real balance check. Do not turn on real calls or real
-- money before then.

-- ------------------------------------------------------------ Profile columns

alter table public.profiles
  add column app_language      text not null default 'bn'
                               check (app_language in ('bn', 'hi', 'en')),
  add column adult_declared_at timestamptz,
  add column terms_version     text,
  add column terms_accepted_at timestamptz;

-- ----------------------------------------------------------- Call history info

-- What a call was about, and (filled in by P4) how long it was really
-- connected. connected_seconds counts only confirmed media time (D6, D7).
alter table public.calls
  add column subject_kind      text check (subject_kind in ('mood', 'advice')),
  add column subject           text,
  add column connected_seconds int not null default 0
                               check (connected_seconds >= 0);

-- respond_to_request() (0002) creates the call and then points the request at
-- it. This copies the request's subject onto the call at that moment, so 0002
-- does not need to be rewritten.
create function public.calls_copy_subject() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update public.calls c
     set subject_kind = case when new.advice_topic is not null then 'advice' else 'mood' end,
         subject      = coalesce(new.advice_topic, new.mood)
   where c.id = new.call_id and c.subject is null;
  return new;
end $$;

create trigger match_requests_copy_subject
  after update of call_id on public.match_requests
  for each row when (new.call_id is not null and old.call_id is distinct from new.call_id)
  execute function public.calls_copy_subject();

-- ------------------------------------------------------------------- Wallet

create table public.wallet_config (
  key   text primary key,
  value int not null check (value >= 0)
);
insert into public.wallet_config (key, value) values
  ('signup_test_credit_paise', 10000),   -- test credit only (D9)
  ('default_daily_limit_paise', 5000),
  ('minimum_paise', 100);                 -- D5; used by P5

create table public.wallets (
  user_id           uuid primary key references public.profiles (id),
  balance_paise     bigint not null default 0 check (balance_paise >= 0),
  daily_limit_paise int not null check (daily_limit_paise between 1000 and 100000
                                        and daily_limit_paise % 100 = 0)
);

create table public.wallet_ledger (
  id              bigint generated always as identity primary key,
  user_id         uuid not null references public.profiles (id),
  kind            text not null check (kind in (
                    'test_credit', 'topup_credit', 'call_reserve',
                    'reserve_release', 'call_debit', 'refund',
                    'admin_adjustment', 'payment_reversal', 'account_closure')),
  amount_paise    bigint not null check (amount_paise <> 0),
  call_id         uuid references public.calls (id),
  idempotency_key text not null unique,
  created_at      timestamptz not null default now(),
  -- Money in has a plus sign, money out a minus sign. Only an admin
  -- adjustment may go either way.
  check (case
           when kind in ('test_credit', 'topup_credit', 'reserve_release', 'refund')
             then amount_paise > 0
           when kind in ('call_reserve', 'call_debit', 'payment_reversal', 'account_closure')
             then amount_paise < 0
           else true end)
);
create index wallet_ledger_user_idx on public.wallet_ledger (user_id, id desc);

-- The balance is kept in step by the database itself, in the same transaction
-- as the ledger row. If it would go below zero the whole insert fails.
create function public.ledger_apply() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update public.wallets set balance_paise = balance_paise + new.amount_paise
   where user_id = new.user_id;
  if not found then
    raise exception 'this person has no wallet';
  end if;
  return new;
end $$;

create trigger wallet_ledger_apply after insert on public.wallet_ledger
  for each row execute function public.ledger_apply();

create function public.ledger_block_change() returns trigger
language plpgsql set search_path = '' as $$
begin
  raise exception 'the wallet ledger cannot be changed or deleted'
    using errcode = '42501';
end $$;

create trigger wallet_ledger_no_row_change before update or delete on public.wallet_ledger
  for each row execute function public.ledger_block_change();
create trigger wallet_ledger_no_truncate before truncate on public.wallet_ledger
  for each statement execute function public.ledger_block_change();

-- The one place that adds ledger rows. Not callable from the app.
create function public.post_ledger(
  p_uid uuid, p_kind text, p_amount bigint, p_key text,
  p_call uuid default null)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  insert into public.wallet_ledger (user_id, kind, amount_paise, call_id, idempotency_key)
  values (p_uid, p_kind, p_amount, p_call, p_key)
  on conflict (idempotency_key) do nothing;
  -- False means this exact posting was already made, so nothing changed.
  return found;
end $$;

-- ---------------------------------------------------------------- Favourites

create table public.favourites (
  user_id    uuid not null references public.profiles (id) on delete cascade,
  peer_id    uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, peer_id),
  check (user_id <> peer_id)
);

-- ------------------------------------------------------------------ Security

alter table public.wallet_config enable row level security;
alter table public.wallets       enable row level security;
alter table public.wallet_ledger enable row level security;
alter table public.favourites    enable row level security;
-- No policies and no grants: all access goes through the functions below.
revoke all on public.wallet_config, public.wallets, public.wallet_ledger,
  public.favourites from anon, authenticated;
revoke all on sequence public.wallet_ledger_id_seq from anon, authenticated;

-- ------------------------------------------------------------- Create account

-- Called once, right after the anonymous sign-in. Safe to call again: if the
-- profile already exists nothing changes (so a retry never gives credit twice).
create function public.create_profile(
  p_display_name text, p_age_band text, p_adult boolean,
  p_terms_version text, p_app_language text default 'bn')
returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); name text := btrim(coalesce(p_display_name, ''));
begin
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if exists (select 1 from public.profiles where id = uid) then return; end if;
  if p_adult is not true then
    raise exception 'you must confirm that you are 18 or older' using errcode = '22023';
  end if;
  if coalesce(btrim(p_terms_version), '') = '' then
    raise exception 'the terms version is required' using errcode = '22023';
  end if;
  if char_length(name) not between 1 and 40 then
    raise exception 'the nickname must be 1 to 40 characters' using errcode = '22023';
  end if;
  if p_age_band is null or p_age_band not in ('18-25', '26-35', '36+') then
    raise exception 'choose an age range' using errcode = '22023';
  end if;
  if coalesce(p_app_language, '') not in ('bn', 'hi', 'en') then
    raise exception 'unknown app language' using errcode = '22023';
  end if;

  insert into public.profiles
    (id, display_name, age_band, app_language,
     adult_declared_at, terms_version, terms_accepted_at)
  values (uid, name, p_age_band, p_app_language, now(), btrim(p_terms_version), now());

  insert into public.match_preferences (user_id) values (uid) on conflict do nothing;

  insert into public.wallets (user_id, daily_limit_paise)
  values (uid, (select value from public.wallet_config where key = 'default_daily_limit_paise'));
  perform public.post_ledger(
    uid, 'test_credit',
    (select value from public.wallet_config where key = 'signup_test_credit_paise'),
    'signup:' || uid);
end $$;

create function public.update_profile(
  p_display_name text default null, p_age_band text default null,
  p_app_language text default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if p_age_band is not null and p_age_band not in ('18-25', '26-35', '36+') then
    raise exception 'choose an age range' using errcode = '22023';
  end if;
  if p_app_language is not null and p_app_language not in ('bn', 'hi', 'en') then
    raise exception 'unknown app language' using errcode = '22023';
  end if;
  update public.profiles set
    display_name = coalesce(nullif(btrim(p_display_name), ''), display_name),
    age_band     = coalesce(p_age_band, age_band),
    app_language = coalesce(p_app_language, app_language)
  where id = auth.uid() and status <> 'closed';
end $$;

-- ------------------------------------------------------------------- Reading

-- One call at app start. exists = false means "signed in but no profile yet".
create function public.my_account() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := auth.uid(); p public.profiles; m public.match_preferences;
        w public.wallets; spent bigint;
begin
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  select * into p from public.profiles where id = uid;
  if p.id is null then return jsonb_build_object('exists', false); end if;
  select * into m from public.match_preferences where user_id = uid;
  select * into w from public.wallets where user_id = uid;
  select coalesce(-sum(amount_paise), 0) into spent from public.wallet_ledger
   where user_id = uid and kind = 'call_debit'
     and created_at >= date_trunc('day', now() at time zone 'Asia/Kolkata')
                       at time zone 'Asia/Kolkata';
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
      'balance_paise',     coalesce(w.balance_paise, 0),
      'daily_limit_paise', coalesce(w.daily_limit_paise, 5000),
      'spent_today_paise', spent));
end $$;

-- Newest first. peer_name is the other person's display name, nothing more.
create function public.my_calls(max_rows int default 50)
returns table (call_id uuid, peer_id uuid, peer_name text, subject_kind text,
               subject text, started_at timestamptz, connected_seconds int,
               charge_paise bigint)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'sign in first' using errcode = '42501'; end if;
  return query
    select c.id,
           o.id, o.display_name, c.subject_kind, c.subject, c.started_at,
           c.connected_seconds,
           coalesce((select -sum(l.amount_paise) from public.wallet_ledger l
                      where l.call_id = c.id and l.user_id = auth.uid()
                        and l.kind = 'call_debit'), 0)::bigint
    from public.calls c
    join public.profiles o
      on o.id = case when c.caller_id = auth.uid() then c.callee_id else c.caller_id end
    where (c.caller_id = auth.uid() or c.callee_id = auth.uid())
      and c.ended_at is not null
    order by c.started_at desc
    limit least(greatest(max_rows, 1), 200);
end $$;

-- Wallet entries, newest first. Only money that really moved is listed: a
-- call_reserve and its reserve_release are bookkeeping and stay hidden.
create function public.my_wallet_entries(max_rows int default 50)
returns table (id bigint, kind text, amount_paise bigint, created_at timestamptz,
               peer_name text)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'sign in first' using errcode = '42501'; end if;
  return query
    select l.id, l.kind, l.amount_paise, l.created_at, o.display_name
    from public.wallet_ledger l
    left join public.calls c on c.id = l.call_id
    left join public.profiles o
      on o.id = case when c.caller_id = auth.uid() then c.callee_id else c.caller_id end
    where l.user_id = auth.uid()
      and l.kind not in ('call_reserve', 'reserve_release')
    order by l.id desc
    limit least(greatest(max_rows, 1), 200);
end $$;

create function public.my_blocks()
returns table (peer_id uuid, peer_name text)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'sign in first' using errcode = '42501'; end if;
  return query
    select p.id, p.display_name
    from public.blocks b join public.profiles p on p.id = b.blocked_id
    where b.blocker_id = auth.uid()
    order by b.created_at desc;
end $$;

-- ----------------------------------------------------------------- Favourites

-- Only someone you have already spoken to can be added, so ids cannot be
-- guessed. A blocked person cannot be added.
create function public.set_favourite(target uuid, on_list boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if not on_list then
    delete from public.favourites where user_id = uid and peer_id = target;
    return;
  end if;
  if target = uid then raise exception 'you cannot add yourself'; end if;
  if not exists (select 1 from public.calls c
                  where (c.caller_id = uid and c.callee_id = target)
                     or (c.callee_id = uid and c.caller_id = target)) then
    raise exception 'you can add only someone you have talked to';
  end if;
  if not public.are_matchable(uid, target) then
    raise exception 'this person cannot be added';
  end if;
  insert into public.favourites (user_id, peer_id) values (uid, target)
  on conflict do nothing;
end $$;

-- mutual is true only for people you added who also added you. The other
-- person never learns that you added them until they have added you too.
create function public.my_favourites()
returns table (peer_id uuid, peer_name text, mutual boolean)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'sign in first' using errcode = '42501'; end if;
  return query
    select p.id, p.display_name,
           exists (select 1 from public.favourites f2
                    where f2.user_id = p.id and f2.peer_id = auth.uid())
    from public.favourites f join public.profiles p on p.id = f.peer_id
    where f.user_id = auth.uid() and p.status <> 'closed'
      and public.are_matchable(auth.uid(), p.id)
    order by f.created_at desc;
end $$;

-- ------------------------------------------------------------------ Wallet use

-- The three limits the app offers today are 30, 50 and 100 rupees.
create function public.set_daily_limit(p_paise int) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if p_paise not between 1000 and 100000 or p_paise % 100 <> 0 then
    raise exception 'that daily limit is not allowed' using errcode = '22023';
  end if;
  update public.wallets set daily_limit_paise = p_paise where user_id = auth.uid();
end $$;

-- ------------------------------------------------------------- Delete account

-- Closes the account. The nickname, preferences, favourites and presence are
-- erased and matching stops at once. Calls, reports and the ledger stay
-- because safety and money records are kept; the nickname on them is gone.
-- Any money left in the wallet is given up (the app warns about this first).
-- The sign-in itself is dropped by the app signing out.
create function public.delete_my_account() returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); left_over bigint;
begin
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if not exists (select 1 from public.profiles where id = uid) then return; end if;
  if exists (select 1 from public.calls
              where (caller_id = uid or callee_id = uid) and ended_at is null) then
    raise exception 'finish your call first';
  end if;

  -- The status change cancels searches and rings (see 0002).
  update public.profiles set status = 'closed', display_name = '—' where id = uid;

  delete from public.presence          where user_id = uid;
  delete from public.match_preferences where user_id = uid;
  delete from public.favourites        where user_id = uid or peer_id = uid;
  delete from public.blocks            where blocker_id = uid;

  select balance_paise into left_over from public.wallets where user_id = uid;
  if left_over > 0 then
    perform public.post_ledger(uid, 'account_closure', -left_over, 'closure:' || uid);
  end if;
end $$;

-- ------------------------------------------------------------------- Access

revoke all on function
  public.calls_copy_subject(), public.ledger_apply(), public.ledger_block_change(),
  public.post_ledger(uuid, text, bigint, text, uuid),
  public.create_profile(text, text, boolean, text, text),
  public.update_profile(text, text, text),
  public.my_account(), public.my_calls(int), public.my_wallet_entries(int),
  public.my_blocks(), public.set_favourite(uuid, boolean), public.my_favourites(),
  public.set_daily_limit(int), public.delete_my_account()
  from public, anon, authenticated;

grant execute on function
  public.create_profile(text, text, boolean, text, text),
  public.update_profile(text, text, text),
  public.my_account(), public.my_calls(int), public.my_wallet_entries(int),
  public.my_blocks(), public.set_favourite(uuid, boolean), public.my_favourites(),
  public.set_daily_limit(int), public.delete_my_account()
  to authenticated;
