-- Tests for 0014: sound that keeps going and coming back ends the call, and
-- audio heard while a phone claims silence puts the call on call_flags.
-- Uses the people of 70 (701 Caller, 702 Receiver, 703 Outsider) and the super
-- admin 804 and moderator 805 of 90.

create function t.audio(uid uuid, call uuid, sent bigint, received bigint, ago int default 0)
returns void language plpgsql as $$
begin
  -- Pretends the previous report was this many seconds ago.
  if ago > 0 then
    update public.calls
       set caller_audio_at = case when caller_id = uid then now() - make_interval(secs => ago) else caller_audio_at end,
           callee_audio_at = case when callee_id = uid then now() - make_interval(secs => ago) else callee_audio_at end
     where id = call;
  end if;
  perform t.act(uid); perform public.report_audio(call, sent, received); perform t.sys();
end $$;

do $$
declare a uuid := t.u(701); b uuid := t.u(702); x uuid := t.u(703);
        cid uuid; c public.calls; i int; f public.call_flags;
begin
  -- 1. Sound that keeps going and coming back.
  cid := t.make_call();
  perform t.media(a, cid, 'connected');
  perform t.media(b, cid, 'connected');
  update public.calls set connected_at = now() - interval '2 minutes' where id = cid;
  for i in 1..10 loop
    perform t.media(a, cid, 'reconnecting');
    perform t.media(a, cid, 'connected');
  end loop;
  select * into c from public.calls where id = cid;
  perform t.ok(c.ended_at is null and c.media_flaps = 10,
    'ten losses in a call two minutes old are allowed (8 + 1 a minute)');
  perform t.media(a, cid, 'reconnecting');
  select * into c from public.calls where id = cid;
  perform t.ok(c.ended_at is not null and c.end_reason = 'unstable',
    'the eleventh ends the call as unstable');
  select * into f from public.call_flags where call_id = cid and reason = 'unstable';
  perform t.ok(f.suspect_id = a, 'the phone that kept losing the sound is noted');
  perform t.ok((select count(*) from public.presence where user_id in (a, b) and activity = 'busy') = 0,
    'both people are free again');

  -- 2. One phone receives the other's voice while the other says it hears nothing.
  cid := t.make_call();
  perform t.media(a, cid, 'connected');
  perform t.media(b, cid, 'connected');
  perform t.audio(a, cid, 100, 100);
  perform t.audio(a, cid, 600, 600, 10);
  perform t.ok((select heard_unbilled_seconds from public.calls where id = cid) = 0,
    'nothing is counted while both phones hear each other');
  perform t.media(b, cid, 'reconnecting');
  perform t.audio(a, cid, 1100, 1100, 10);
  perform t.ok((select heard_unbilled_seconds from public.calls where id = cid) = 10,
    'ten seconds of voice from a phone that says it hears nothing are counted');
  perform t.ok(not exists (select 1 from public.call_flags where call_id = cid),
    'not flagged yet: an honest one-way sound ends within 20 seconds');
  perform t.audio(a, cid, 1130, 1130, 10);
  perform t.ok((select heard_unbilled_seconds from public.calls where id = cid) = 10,
    'a trickle of packets (3 a second) is not talking');
  perform t.audio(a, cid, 1600, 1600, 10);
  perform t.audio(a, cid, 2100, 2100, 10);
  select * into f from public.call_flags where call_id = cid and reason = 'heard_while_silent';
  perform t.ok(f.suspect_id = b and f.heard_seconds = 30,
    'past 30 seconds the call is flagged, with the phone that claimed silence');
  perform t.audio(a, cid, 0, 0, 10);
  perform t.ok((select heard_unbilled_seconds from public.calls where id = cid) = 30,
    'counts that start again after the sound was rebuilt count nothing');
  perform t.audio(a, cid, 500, 500, 600);
  perform t.ok((select heard_unbilled_seconds from public.calls where id = cid) = 60,
    'a long gap between reports counts at most 30 seconds');

  -- 3. A phone that receives voice while saying it hears nothing is its own suspect.
  perform t.media(b, cid, 'reconnecting');
  perform t.audio(b, cid, 100, 100);
  perform t.audio(b, cid, 600, 600, 10);
  select * into f from public.call_flags where call_id = cid and reason = 'heard_while_silent';
  perform t.ok(f.heard_seconds = 70, 'its own reports count too');
  perform t.ok((select caller_tx from public.calls where id = cid) = 500
               and (select callee_rx from public.calls where id = cid) = 600,
    'the latest counts of both phones are kept');

  -- 4. Who may report and see.
  perform t.act(x);
  perform t.fails(format('select public.report_audio(%L, 1, 1)', cid), '%no such call%',
    'somebody outside the call cannot report');
  perform t.act(a);
  perform t.fails(format('select public.report_audio(%L, -1, 1)', cid), '%bad audio counts%',
    'counts below zero are refused');
  perform t.fails('select count(*) from public.call_flags', '%permission denied%',
    'the app cannot read the flags');
  perform t.fails('select * from public.admin_flagged_calls()', '%%',
    'a normal account cannot list flagged calls');
  perform t.act(t.u(805), 'aal2');
  perform t.fails('select * from public.admin_flagged_calls()', '%%',
    'a moderator cannot either');
  perform t.act(t.u(804), 'aal2');
  perform t.ok((select count(*) from public.admin_flagged_calls() where call_id = cid) = 1,
    'the super admin sees the flagged call');
  perform t.ok((select suspect_flags from public.admin_flagged_calls() where call_id = cid) >= 1,
    'with how often that person was flagged');
  perform t.sys();

  -- 5. A report after the call ended changes nothing.
  perform t.act(a); perform public.end_call(cid); perform t.sys();
  perform t.audio(a, cid, 9000, 9000, 10);
  perform t.ok((select caller_rx from public.calls where id = cid) = 500,
    'a late report is ignored');
end $$;
