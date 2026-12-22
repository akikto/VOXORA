-- Tests for 0011: a block ends a running call. Uses the people of 70:
-- 701 Caller, 702 Receiver, 703 Outsider.

do $$
declare a uuid := t.u(701); b uuid := t.u(702); x uuid := t.u(703);
        cid uuid; c public.calls; blocker uuid;
begin
  foreach blocker in array array[a, b] loop
    cid := t.make_call();
    perform t.media(a, cid, 'connected');
    perform t.media(b, cid, 'connected');
    perform t.go_on(cid, 30);

    perform t.act(blocker); perform public.block_user(x); perform t.sys();
    perform t.ok((select ended_at is null from public.calls where id = cid),
      'blocking somebody else leaves the call running');

    perform t.act(blocker);
    perform public.block_user(case when blocker = a then b else a end);
    perform t.sys();
    select * into c from public.calls where id = cid;
    perform t.ok(c.ended_at is not null and c.end_reason = 'hangup',
      'a block ends the running call as a normal hang-up');
    perform t.ok(c.connected_seconds = 30, 'the time up to the block is kept');
    perform t.ok((select count(*) from public.presence
                   where user_id in (a, b) and activity = 'busy') = 0,
      'both people are free again');

    delete from public.blocks where blocker_id = blocker;
  end loop;
end $$;
