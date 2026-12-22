-- 0012: recovery codes.
begin;
insert into auth.users (id) select ('95000000-0000-0000-0000-00000000000' || i)::uuid from generate_series(1, 4) i;
do $$
declare
  owner uuid := '95000000-0000-0000-0000-000000000001';
  newphone uuid := '95000000-0000-0000-0000-000000000002';
  guesser uuid := '95000000-0000-0000-0000-000000000003';
  closed uuid := '95000000-0000-0000-0000-000000000004';
  code text; code2 text; got uuid;
begin
  perform t.act(owner);
  perform public.create_profile('Owner', '26-35', true, 'v1');
  code := public.make_recovery_code();
  perform t.ok(code ~ '^VOX-[2-9A-HJ-NP-Z]{4}-[2-9A-HJ-NP-Z]{4}-[2-9A-HJ-NP-Z]{4}$', 'a code looks like VOX-XXXX-XXXX-XXXX');
  perform t.sys();
  perform t.ok((select code_hash from public.recovery_codes where user_id = owner) <> code, 'only a hash is kept');
  insert into public.push_devices (token, user_id) values (repeat('t', 30), owner);
  insert into public.presence (user_id, online) values (owner, true);

  perform t.act(owner);
  perform t.fails('select count(*) from public.recovery_codes', '%permission denied%', 'nobody reads the codes');
  perform t.fails(format('select public.claim_recovery(%L, %L)', code, owner), '%permission denied%', 'the app cannot claim directly');

  perform t.sys();
  got := public.claim_recovery(lower(replace(code, '-', ' ')), newphone);
  perform t.ok(got = owner, 'a code typed small and with spaces finds the account');
  perform t.ok(not exists (select 1 from public.push_devices where user_id = owner), 'the old phone gets no more rings');
  perform t.ok(not exists (select 1 from public.presence where user_id = owner), 'the old phone is no longer online');

  perform t.act(owner);
  code2 := public.make_recovery_code();
  perform t.sys();
  perform t.ok(public.claim_recovery(code, newphone) is null, 'a replaced code stops working');
  perform t.ok(public.claim_recovery(code2, newphone) = owner, 'the new code works');

  for i in 1..5 loop
    perform t.ok(public.claim_recovery('VOX-AAAA-AAAA-AAA' || i, guesser) is null, 'a wrong code finds nothing');
  end loop;
  perform t.fails(format('select public.claim_recovery(%L, %L)', code2, guesser), '%too many tries%',
    'after five wrong codes even the right one waits');

  perform t.act(closed);
  perform public.create_profile('Gone', '26-35', true, 'v1');
  code := public.make_recovery_code();
  perform public.delete_my_account();
  perform t.fails('select public.make_recovery_code()', '%no account%', 'a closed account makes no code');
  perform t.sys();
  perform t.ok(public.claim_recovery(code, newphone) is null, 'a closed account cannot be taken back');
end $$;
rollback;
