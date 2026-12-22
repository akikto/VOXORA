-- VOXORA: blocking someone during a call ends the call.
--
-- Until now a new block ended only a ring between the two people. A call that
-- was already answered went on. Now it ends too, for whichever of the two
-- blocked. It ends as a normal hang-up, so the other person is not told about
-- the block, and the time up to that moment is settled as usual.
--
-- Run after 0001 to 0010. It can safely be run twice. No data is changed.
--
-- To undo: run the blocks_release_trigger() definition from
-- 0004_live_matching.sql again.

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
  for r in select id from public.calls
            where ended_at is null
              and ((caller_id = new.blocker_id and callee_id = new.blocked_id)
                or (caller_id = new.blocked_id and callee_id = new.blocker_id)) loop
    perform public.finish_call(r.id, 'hangup');
  end loop;
  perform public.dispatch_waiting();
  return new;
end $$;
