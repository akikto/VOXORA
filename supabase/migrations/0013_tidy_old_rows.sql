-- VOXORA: old matching rows are deleted.
--
-- Every search left a row in match_requests, and every ring a row in
-- match_attempts. They held who looked for whom, with which mood and filters,
-- and were never deleted. The matching rules only look back 10 minutes
-- (pair_cooldown_seconds), so finished searches older than 7 days are removed,
-- with their rings. Also removed: recovery attempts older than a day and call
-- messages left over from calls that never ended cleanly.
--
-- Kept: calls (each person's History), wallet_ledger and call_settlements
-- (money), reports, blocks and audit_logs (safety).
--
-- The work runs at most once an hour, from the sweep the apps already start,
-- and deletes at most 5000 searches each time, so it never holds the matching
-- lock for long.
--
-- Run after 0001 to 0012. It can safely be run twice. It deletes only the rows
-- described above; nothing else changes.
--
-- To undo (the deleted rows do not come back):
--   run 0007's sweep_matching() again, then
--   drop function public.tidy_old_rows();
--   alter table public.matching_state drop column last_tidy;
--   delete from public.matching_config where key in
--     ('tidy_every_seconds', 'match_keep_days', 'tidy_batch');

alter table public.matching_state
  add column if not exists last_tidy timestamptz not null default 'epoch';

insert into public.matching_config (key, value) values
  ('tidy_every_seconds', 3600),
  ('match_keep_days', 7),
  ('tidy_batch', 5000)
  on conflict (key) do nothing;

create index if not exists match_requests_finished_idx
  on public.match_requests (created_at)
  where status not in ('searching', 'ringing');

create or replace function public.tidy_old_rows() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare searches int := 0; tries int := 0; signals int := 0;
begin
  update public.matching_state set last_tidy = now()
   where last_tidy < now() - make_interval(secs => public.cfg('tidy_every_seconds'));
  if not found then return null; end if;

  -- Their rings (match_attempts) and push rows go with them (on delete cascade).
  delete from public.match_requests
   where id in (select id from public.match_requests
                 where status not in ('searching', 'ringing')
                   and created_at < now() - make_interval(days => public.cfg('match_keep_days'))
                 order by created_at
                 limit public.cfg('tidy_batch'));
  get diagnostics searches = row_count;

  delete from public.recovery_attempts where at < now() - interval '1 day';
  get diagnostics tries = row_count;

  -- Normally cleared when the call ends; these are left from calls that
  -- did not end cleanly. They hold IP addresses.
  delete from public.call_signals where created_at < now() - interval '1 day';
  get diagnostics signals = row_count;

  return jsonb_build_object('searches', searches, 'recovery_attempts', tries,
                            'call_signals', signals);
end $$;

revoke all on function public.tidy_old_rows() from public, anon, authenticated;

-- As 0007. Only the call to tidy_old_rows() is new.
create or replace function public.sweep_matching() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare r record; missed int := 0; lost int := 0; old int := 0; broke int := 0;
        dead int := 0;
begin
  perform public.matching_lock();
  update public.matching_state set last_sweep = now() where last_sweep is not null;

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
  perform public.tidy_old_rows();
  return jsonb_build_object('missed_rings', missed, 'lost_callers', lost,
                            'expired', old, 'stopped_no_money', broke,
                            'lost_calls', dead);
end $$;

