-- 0013: old matching rows are deleted, everything else stays.
begin;
insert into auth.users (id) select ('96000000-0000-0000-0000-00000000000' || i)::uuid from generate_series(1, 2) i;
do $$
declare
  a uuid := '96000000-0000-0000-0000-000000000001';
  b uuid := '96000000-0000-0000-0000-000000000002';
  old_done uuid := gen_random_uuid();
  new_done uuid := gen_random_uuid();
  old_live uuid := gen_random_uuid();
  c uuid;
  got jsonb;
begin
  perform t.act(a);
  perform public.create_profile('Aa', '26-35', true, 'v1');
  perform t.act(b);
  perform public.create_profile('Bb', '26-35', true, 'v1');
  perform t.sys();

  insert into public.match_requests (id, caller_id, mood, status, created_at, expires_at, next_step_at) values
    (old_done, a, 'fun', 'matched',   now() - interval '8 days', now(), now()),
    (new_done, a, 'fun', 'cancelled', now() - interval '6 days', now(), now()),
    (old_live, b, 'fun', 'searching', now() - interval '9 days', now() + interval '1 hour', now());
  insert into public.match_attempts (request_id, caller_id, receiver_id, outcome, closed_at)
    values (old_done, a, b, 'accepted', now() - interval '8 days'),
           (new_done, a, b, 'declined', now() - interval '6 days');
  insert into public.calls (caller_id, callee_id) values (a, b) returning id into c;
  update public.match_requests set call_id = c where id = old_done;
  insert into public.call_signals (call_id, sender_id, kind, payload, created_at)
    values (c, a, 'candidate', '{}', now() - interval '2 days'),
           (c, a, 'candidate', '{}', now());
  insert into public.recovery_attempts (asker, ok, at)
    values (a, false, now() - interval '2 days'), (a, false, now());

  update public.matching_state set last_tidy = 'epoch' where true;
  got := public.tidy_old_rows();
  perform t.ok((got ->> 'searches')::int = 1, 'one finished search older than 7 days is deleted');
  perform t.ok(not exists (select 1 from public.match_requests where id = old_done), 'the old search is gone');
  perform t.ok(not exists (select 1 from public.match_attempts where request_id = old_done), 'its rings go with it');
  perform t.ok(exists (select 1 from public.match_requests where id = new_done), 'a search from 6 days ago stays');
  perform t.ok(exists (select 1 from public.match_attempts where request_id = new_done), 'and its rings stay');
  perform t.ok(exists (select 1 from public.match_requests where id = old_live), 'a search still running is never deleted');
  perform t.ok(exists (select 1 from public.calls where id = c), 'the call stays in History');
  perform t.ok((select count(*) from public.call_signals where call_id = c) = 1, 'only the day-old call message is deleted');
  perform t.ok((select count(*) from public.recovery_attempts where asker = a) = 1, 'only the day-old recovery try is deleted');

  perform t.ok(public.tidy_old_rows() is null, 'it runs at most once an hour');

  update public.matching_state set last_tidy = 'epoch' where true;
  update public.matching_config set value = 1 where key = 'tidy_batch';
  insert into public.match_requests (caller_id, mood, status, created_at, expires_at, next_step_at)
    select a, 'fun', 'expired', now() - interval '10 days', now(), now() from generate_series(1, 3);
  got := public.tidy_old_rows();
  perform t.ok((got ->> 'searches')::int = 1, 'one run deletes at most tidy_batch searches');

  update public.matching_state set last_tidy = 'epoch' where true;
  perform public.sweep_matching();
  perform t.ok((select last_tidy > now() - interval '1 minute' from public.matching_state), 'the normal sweep starts the tidy');
end $$;
rollback;
