-- Acceptance tests for accounts, the test wallet, history and favourites (P2).
-- Uses t.u() from 20_matching_test.sql. People: 301 Nadi, 302 Arjun, 303 Mira,
-- 304 Dev. Nobody here is made with a direct insert: all go through
-- create_profile(), exactly as the app does.

do $$
begin
  insert into auth.users (id) select t.u(i) from generate_series(301, 305) i;
end $$;

-- --------------------------------------------------------- Creating accounts
do $$
declare a uuid := t.u(301); n int;
begin
  perform t.fails($q$select public.create_profile('Nadi', '18-25', true, 'v1', 'bn')$q$,
    '%sign in first%', 'a signed-out visitor cannot create a profile');

  perform t.act(a);
  perform t.fails($q$select public.create_profile('Nadi', '18-25', false, 'v1', 'bn')$q$,
    '%18 or older%', 'the 18+ box must be ticked');
  perform t.fails($q$select public.create_profile('Nadi', '18-25', null, 'v1', 'bn')$q$,
    '%18 or older%', 'an unanswered 18+ question is a no');
  perform t.fails($q$select public.create_profile('Nadi', '18-25', true, '', 'bn')$q$,
    '%terms version%', 'the terms version must be recorded');
  perform t.fails($q$select public.create_profile('   ', '18-25', true, 'v1', 'bn')$q$,
    '%nickname%', 'a blank nickname is refused');
  perform t.fails(format($q$select public.create_profile(%L, '18-25', true, 'v1', 'bn')$q$, repeat('x', 41)),
    '%nickname%', 'a nickname over 40 characters is refused');
  perform t.fails($q$select public.create_profile('Nadi', '17-25', true, 'v1', 'bn')$q$,
    '%age range%', 'only the 18+ age ranges exist');
  perform t.fails($q$select public.create_profile('Nadi', null, true, 'v1', 'bn')$q$,
    '%age range%', 'an age range is required');
  perform t.fails($q$select public.create_profile('Nadi', '18-25', true, 'v1', 'fr')$q$,
    '%language%', 'only the three app languages are accepted');
  perform t.ok((select (public.my_account() ->> 'exists')::boolean) = false,
    'before create_profile the account does not exist yet');
  perform t.sys();
  perform t.ok(not exists (select 1 from public.profiles where id = a),
    'every refused attempt left nothing behind');

  perform t.act(a);
  perform public.create_profile('  Nadi  ', '18-25', true, 'v1', 'bn');
  perform t.sys();
  perform t.ok((select display_name from public.profiles where id = a) = 'Nadi',
    'the nickname is trimmed');
  perform t.ok((select adult_declared_at is not null and terms_accepted_at is not null
                       and terms_version = 'v1' from public.profiles where id = a),
    '18+ declaration and terms version are recorded');
  perform t.ok((select balance_paise from public.wallets where user_id = a) = 10000,
    'a new account gets the test credit');
  perform t.ok((select count(*) from public.wallet_ledger where user_id = a) = 1,
    'the test credit is one ledger row');
  perform t.ok(exists (select 1 from public.match_preferences where user_id = a),
    'default match preferences exist');

  -- A retry (for example after a dropped connection) changes nothing.
  perform t.act(a);
  perform public.create_profile('Other name', '36+', true, 'v2', 'en');
  perform t.sys();
  perform t.ok((select display_name from public.profiles where id = a) = 'Nadi',
    'calling create_profile again does not overwrite the profile');
  perform t.ok((select balance_paise from public.wallets where user_id = a) = 10000
           and (select count(*) from public.wallet_ledger where user_id = a) = 1,
    'calling create_profile again does not give credit twice');
end $$;

do $$
declare acct jsonb;
begin
  perform t.act(t.u(301));
  acct := public.my_account();
  perform t.ok((acct ->> 'exists')::boolean, 'my_account says the account exists');
  perform t.ok(acct ->> 'display_name' = 'Nadi' and acct ->> 'age_band' = '18-25'
           and acct ->> 'status' = 'active' and acct ->> 'app_language' = 'bn',
    'my_account returns the profile');
  perform t.ok((acct #>> '{wallet,balance_paise}')::int = 10000
           and (acct #>> '{wallet,daily_limit_paise}')::int = 5000
           and (acct #>> '{wallet,spent_today_paise}')::int = 0,
    'my_account returns the wallet');
  perform t.ok(acct #>> '{preferences,languages}' = '["bangla"]'
           and acct #>> '{preferences,talk_role}' = 'both',
    'my_account returns the preferences');
  perform t.ok(acct::text !~* '(phone|mobile|msisdn)', 'my_account holds no phone number');
  perform t.sys();
end $$;

do $$
declare b uuid := t.u(302); c uuid := t.u(303); d uuid := t.u(304);
begin
  perform t.act(b); perform public.create_profile('Arjun', '36+', true, 'v1', 'en');
  perform t.act(c); perform public.create_profile('Mira', '26-35', true, 'v1', 'hi');
  perform t.act(d); perform public.create_profile('Dev', '18-25', true, 'v1', 'bn');
  perform t.sys();
  perform t.ok((select count(*) from public.wallets where user_id in (b, c, d)) = 3,
    'every new account has a wallet');

  perform t.act(b);
  perform public.update_profile(p_display_name => 'Arjun K', p_app_language => 'hi');
  perform t.sys();
  perform t.ok((select display_name || app_language from public.profiles where id = b) = 'Arjun Khi',
    'update_profile changes the nickname and language');
  perform t.act(b);
  perform t.fails($q$select public.update_profile(p_age_band => '10-12')$q$,
    '%age range%', 'update_profile refuses a bad age range');
  perform t.sys();
end $$;

-- ------------------------------------------------------------- Wallet rules
do $$
declare a uuid := t.u(301); bal bigint;
begin
  perform t.ok((select sum(amount_paise) from public.wallet_ledger where user_id = a)
             = (select balance_paise from public.wallets where user_id = a),
    'the balance equals the sum of the ledger');

  perform t.ok(public.post_ledger(a, 'call_debit', -450, 'k1'), 'a debit is posted');
  perform t.ok(not public.post_ledger(a, 'call_debit', -450, 'k1'),
    'posting the same key again does nothing');
  perform t.ok((select balance_paise from public.wallets where user_id = a) = 9550,
    'the repeated posting did not charge twice');

  perform t.fails($q$select public.post_ledger('00000000-0000-0000-0000-000000000301', 'call_debit', -999999, 'k2')$q$,
    '%violates check constraint%', 'a balance can never go below zero');
  perform t.ok((select balance_paise from public.wallets where user_id = a) = 9550,
    'the refused debit changed nothing');
  perform t.fails($q$select public.post_ledger('00000000-0000-0000-0000-000000000301', 'test_credit', -5, 'k3')$q$,
    '%violates check constraint%', 'credit kinds cannot take money out');
  perform t.fails($q$select public.post_ledger('00000000-0000-0000-0000-000000000301', 'call_debit', 5, 'k4')$q$,
    '%violates check constraint%', 'debit kinds cannot put money in');
  perform t.fails($q$select public.post_ledger('00000000-0000-0000-0000-000000000301', 'bonus', 5, 'k5')$q$,
    '%violates check constraint%', 'unknown ledger kinds are refused');
  perform t.fails($q$select public.post_ledger('00000000-0000-0000-0000-000000000301', 'test_credit', 0, 'k6')$q$,
    '%violates check constraint%', 'a zero amount is refused');

  perform t.fails($q$update public.wallet_ledger set amount_paise = 1$q$,
    '%cannot be changed%', 'ledger rows cannot be edited, even by the server');
  perform t.fails($q$delete from public.wallet_ledger$q$,
    '%cannot be changed%', 'ledger rows cannot be deleted, even by the server');
  perform t.fails($q$truncate public.wallet_ledger$q$,
    '%cannot be changed%', 'the ledger cannot be truncated');

  perform t.ok((select sum(amount_paise) from public.wallet_ledger where user_id = a)
             = (select balance_paise from public.wallets where user_id = a),
    'the balance still equals the sum of the ledger');

  perform t.act(a);
  perform t.fails($q$select public.post_ledger('00000000-0000-0000-0000-000000000301', 'test_credit', 999999, 'hack')$q$,
    '%permission denied%', 'the app cannot post to the ledger');
  perform t.fails($q$insert into public.wallet_ledger (user_id, kind, amount_paise, idempotency_key)
                      values ('00000000-0000-0000-0000-000000000301', 'test_credit', 999999, 'hack2')$q$,
    '%permission denied%', 'the app cannot insert ledger rows');
  perform t.fails($q$update public.wallets set balance_paise = 999999$q$,
    '%permission denied%', 'the app cannot edit its own balance');
  perform t.fails($q$select * from public.wallets$q$,
    '%permission denied%', 'wallets are read only through my_account');
  perform t.fails($q$select * from public.wallet_ledger$q$,
    '%permission denied%', 'the ledger is read only through my_wallet_entries');
  perform t.fails($q$select * from public.favourites$q$,
    '%permission denied%', 'favourites are read only through my_favourites');
  perform t.sys();
end $$;

do $$
declare a uuid := t.u(301); n int;
begin
  perform t.act(a);
  perform t.ok((select count(*) from public.my_wallet_entries()) = 2,
    'my_wallet_entries lists the credit and the debit');
  perform t.ok((select amount_paise from public.my_wallet_entries() limit 1) = -450,
    'the newest entry is first');
  perform public.set_daily_limit(10000);
  perform t.ok((public.my_account() #>> '{wallet,daily_limit_paise}')::int = 10000,
    'the daily limit can be changed');
  perform t.fails($q$select public.set_daily_limit(50)$q$,
    '%not allowed%', 'a daily limit under 10 rupees is refused');
  perform t.fails($q$select public.set_daily_limit(1050)$q$,
    '%not allowed%', 'a daily limit that is not whole rupees is refused');
  perform t.fails($q$select public.set_daily_limit(999900)$q$,
    '%not allowed%', 'a daily limit over 1000 rupees is refused');
  perform t.sys();
  -- Other people's entries never show up.
  perform t.act(t.u(303));
  perform t.ok((select count(*) from public.my_wallet_entries()) = 1,
    'someone else sees only their own entries');
  perform t.sys();
end $$;

-- ----------------------------------------- A real call, history and favourites
do $$
declare a uuid := t.u(301); b uuid := t.u(302); req uuid; got uuid; r record;
begin
  -- Earlier test files left other people online. Only Arjun may take this call.
  perform t.sys();
  update public.presence set online = false, activity = 'idle', available_since = null
   where user_id <> b;
  delete from public.match_requests where status in ('searching', 'ringing');
  perform t.act(b);
  perform public.set_presence(true);
  perform public.heartbeat();
  perform t.act(a);
  req := public.start_search(p_mood => 'adda', p_role => 'talk',
                             p_languages => array['bangla', 'english']);
  perform t.act(b);
  perform t.ok((select count(*) from public.my_incoming()) = 1, 'Arjun is ringing');
  got := public.respond_to_request(req, true);
  perform t.ok(got is not null, 'Arjun accepts and a call is made');
  perform t.sys();
  perform t.ok((select subject_kind || ':' || subject from public.calls where id = got) = 'mood:adda',
    'the call remembers what it was about');
  update public.calls set connected_seconds = 270 where id = got;
  perform public.finish_call(got, 'hangup');

  perform t.act(a);
  select * into r from public.my_calls() limit 1;
  perform t.ok(r.peer_name = 'Arjun K' and r.subject = 'adda' and r.connected_seconds = 270
           and r.charge_paise = 450 and r.peer_id = b,
    'the caller sees the other person, the subject, the seconds and their own charge');
  perform t.ok(exists (select 1 from public.my_wallet_entries() where peer_name = 'Arjun K' and amount_paise = -450),
    'the wallet entry names the other person');
  perform t.act(b);
  select * into r from public.my_calls() limit 1;
  perform t.ok(r.peer_name = 'Nadi' and r.charge_paise = 450 and r.peer_id = a,
    'the receiver sees the caller and their own charge');
  perform t.act(t.u(303));
  perform t.ok((select count(*) from public.my_calls()) = 0,
    'a stranger sees no calls');
  perform t.sys();
  perform t.ok((select balance_paise from public.wallets where user_id = a)
             = (select sum(amount_paise) from public.wallet_ledger where user_id = a),
    'balance still equals the ledger after a call');
end $$;

do $$
declare a uuid := t.u(301); b uuid := t.u(302); c uuid := t.u(303);
begin
  perform t.act(a);
  perform t.fails(format('select public.set_favourite(%L, true)', c),
    '%talked to%', 'only someone you talked to can be added');
  perform t.fails(format('select public.set_favourite(%L, true)', a),
    '%yourself%', 'you cannot add yourself');
  perform public.set_favourite(b, true);
  perform public.set_favourite(b, true);
  perform t.ok((select count(*) from public.my_favourites()) = 1
           and (select peer_name from public.my_favourites()) = 'Arjun K'
           and not (select mutual from public.my_favourites()),
    'a favourite is listed, once, and not yet mutual');
  perform t.act(b);
  perform t.ok((select count(*) from public.my_favourites()) = 0,
    'the other person is not told');
  perform public.set_favourite(a, true);
  perform t.ok((select mutual from public.my_favourites()),
    'once both have added each other it is mutual');
  perform t.act(a);
  perform t.ok((select mutual from public.my_favourites()), 'and both see it');

  perform public.block_user(b);
  perform t.ok((select count(*) from public.my_favourites()) = 0,
    'a blocked person disappears from favourites');
  perform t.fails(format('select public.set_favourite(%L, true)', b),
    '%cannot be added%', 'a blocked person cannot be added');
  perform t.ok((select count(*) from public.my_blocks()) = 1
           and (select peer_name from public.my_blocks()) = 'Arjun K',
    'my_blocks lists the blocked person by name');
  perform public.unblock_user(b);
  perform t.ok((select count(*) from public.my_blocks()) = 0, 'unblocking empties the list');
  perform public.set_favourite(b, false);
  perform t.ok((select count(*) from public.my_favourites()) = 0, 'a favourite can be removed');
  perform t.sys();
end $$;

-- ----------------------------------------------------------- Delete account
do $$
declare a uuid := t.u(301); b uuid := t.u(302); open_call uuid; left_over bigint;
begin
  perform t.act(a);
  perform public.set_favourite(b, true);
  perform t.act(b);
  perform public.set_favourite(a, true);
  perform public.set_presence(true);
  perform t.sys();

  insert into public.calls (caller_id, callee_id) values (a, b) returning id into open_call;
  perform t.act(a);
  perform t.fails('select public.delete_my_account()', '%finish your call%',
    'an account cannot be deleted during a call');
  perform t.sys();
  update public.calls set ended_at = now() where id = open_call;

  select balance_paise into left_over from public.wallets where user_id = a;
  perform t.act(a);
  perform public.delete_my_account();
  perform t.sys();
  perform t.ok((select status from public.profiles where id = a) = 'closed',
    'the account is closed');
  perform t.ok((select display_name from public.profiles where id = a) = '—',
    'the nickname is erased');
  perform t.ok(not exists (select 1 from public.match_preferences where user_id = a)
           and not exists (select 1 from public.presence where user_id = a),
    'preferences and presence are erased');
  perform t.ok(not exists (select 1 from public.favourites where user_id = a or peer_id = a),
    'favourites in both directions are erased');
  perform t.ok((select balance_paise from public.wallets where user_id = a) = 0
           and exists (select 1 from public.wallet_ledger
                        where user_id = a and kind = 'account_closure'
                          and amount_paise = -left_over),
    'the remaining balance is closed out through the ledger');
  perform t.ok((select balance_paise from public.wallets where user_id = a)
             = (select sum(amount_paise) from public.wallet_ledger where user_id = a),
    'balance still equals the ledger after closing');
  perform t.ok(not public.are_matchable(a, b) and not public.can_use_calls(a),
    'a closed account never matches or calls');

  perform t.act(a);
  perform public.delete_my_account();
  perform public.create_profile('Again', '18-25', true, 'v1', 'bn');
  perform public.update_profile(p_display_name => 'Back');
  perform t.fails($q$select public.set_presence(true)$q$, '%paused%',
    'a closed account cannot go online');
  perform t.sys();
  perform t.ok((select count(*) from public.wallet_ledger
                 where user_id = a and kind in ('account_closure', 'test_credit')) = 2
           and (select display_name from public.profiles where id = a) = '—',
    'deleting again, or creating again, or renaming, changes nothing');

  perform t.act(b);
  perform t.ok((select count(*) from public.my_favourites()) = 0,
    'nobody is left listing the deleted account');
  perform t.sys();
end $$;

-- ------------------------------------------------------------------ Privacy
do $$
begin
  perform t.ok(not exists (
    select 1 from information_schema.columns
    where table_schema = 'public'
      and column_name ~* '(phone|mobile|msisdn|whatsapp|contact_no)'),
    'still no phone number column anywhere after accounts were added');
  perform t.ok(not exists (
    select 1 from information_schema.parameters
    where specific_schema = 'public'
      and parameter_name ~* '(phone|mobile|msisdn|whatsapp|contact_no)'),
    'no phone number in any account function');
  perform t.ok(not exists (
    select 1 from information_schema.routine_privileges
    where specific_schema = 'public' and grantee in ('anon', 'PUBLIC')
      and routine_name in ('create_profile', 'update_profile', 'my_account', 'my_calls',
        'my_wallet_entries', 'my_blocks', 'set_favourite', 'my_favourites',
        'set_daily_limit', 'delete_my_account', 'post_ledger')),
    'signed-out visitors can run none of the account functions');
  perform t.ok(not exists (
    select 1 from information_schema.routine_privileges
    where specific_schema = 'public' and grantee = 'authenticated'
      and routine_name in ('post_ledger', 'ledger_apply', 'calls_copy_subject')),
    'the app cannot run the internal money functions');
end $$;
