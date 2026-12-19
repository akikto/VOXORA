-- VOXORA: fixes the poll on a real Supabase project.
--
-- Supabase loads the "safeupdate" extension for every request that comes from
-- an app. It refuses each UPDATE or DELETE without a WHERE, also inside a
-- function. sweep_matching() had one, so every poll failed with "UPDATE
-- requires a WHERE clause" and the app said it could not reach the server. The
-- SQL Editor does not load the extension, so nothing looked wrong there.
--
-- Run after 0001 to 0006. It changes no data and can safely be run twice.

-- As 0004. Only the first UPDATE is different.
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
  return jsonb_build_object('missed_rings', missed, 'lost_callers', lost,
                            'expired', old, 'stopped_no_money', broke,
                            'lost_calls', dead);
end $$;
