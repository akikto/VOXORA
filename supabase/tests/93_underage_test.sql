-- 0015: "seems to be under 18" is a report reason, and always urgent; deleting
-- an account also removes its push address, recovery code and old searches.
begin;
insert into auth.users (id) select ('93000000-0000-0000-0000-00000000000' || i)::uuid from generate_series(1, 2) i;
do $$
declare a uuid := '93000000-0000-0000-0000-000000000001';
        b uuid := '93000000-0000-0000-0000-000000000002'; rid uuid;
begin
  perform t.act(a); perform public.create_profile('Aa', '26-35', true, 'v1');
  perform t.act(b); perform public.create_profile('Bb', '18-25', true, 'v1');
  perform t.act(a);
  rid := public.report_user(b, 'underage');
  perform t.sys();
  perform t.ok((select category = 'underage' and priority = 'urgent' from public.reports where id = rid),
    'a report that someone seems under 18 is accepted and urgent');
  perform t.act(a);
  rid := public.report_user(b, 'abuse');
  perform t.sys();
  perform t.ok((select priority = 'normal' from public.reports where id = rid),
    'other reports stay normal');
  perform t.act(a);
  perform t.fails(format('select public.report_user(%L, %L)', b, 'nonsense'), '%violates check constraint%',
    'an unknown reason is still refused');

  perform t.act(b); perform public.make_recovery_code(); perform t.sys();
  insert into public.push_devices (token, user_id) values (repeat('u', 30), b);
  insert into public.match_requests (caller_id, mood, status, expires_at, next_step_at)
    values (b, 'fun', 'expired', now(), now());
  perform t.act(b); perform public.delete_my_account(); perform t.sys();
  perform t.ok(not exists (select 1 from public.push_devices where user_id = b), 'deleting removes the push address');
  perform t.ok(not exists (select 1 from public.recovery_codes where user_id = b), 'and the recovery code');
  perform t.ok(not exists (select 1 from public.match_requests where caller_id = b), 'and the old searches');
  perform t.ok(exists (select 1 from public.reports where reported_id = b), 'reports about the account stay');
end $$;
rollback;
