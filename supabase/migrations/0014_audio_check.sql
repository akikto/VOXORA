-- VOXORA: billed time is checked against what the phones actually heard.
--
-- The clock runs only while both phones say they hear each other. A changed
-- app could say "I hear nothing" for most of a call while talking, and only
-- pay for the moments it admits. Two checks make that hard:
--
--   1. Sound that keeps going and coming back. Each time a running clock stops,
--      media_flaps goes up. A call may lose its sound flap_free (8) times plus
--      flap_per_minute (1) for every minute since it first had sound; past that
--      it ends with end_reason 'unstable'. A bad train journey stays well
--      under; "1 second on, 19 seconds off" goes over within minutes.
--
--   2. The two phones are compared. Every few seconds each phone sends how many
--      audio packets it has sent and received (report_audio). When a phone
--      keeps receiving audio while either phone says there is no sound, those
--      seconds are counted in heard_unbilled_seconds. An honest call with
--      one-way sound ends within 20 seconds (media_grace_seconds), so past
--      flag_heard_seconds (30) the call is put on call_flags with the phone
--      that claimed silence. Nothing is charged or refunded by this; an admin
--      looks at it (admin_flagged_calls).
--
-- Two changed apps working together can still hide a call. Checking against
-- the TURN provider's own byte counts (Cloudflare, per-call credentials) is the
-- next step, see HANDOFF.
--
-- Run after 0001 to 0013. It can safely be run twice. It deletes nothing.
--
-- To undo:
--   run 0006's touch_call_media() again, then
--   drop function public.report_audio(uuid, bigint, bigint), public.admin_flagged_calls(int),
--     public.flag_call(uuid, text, uuid);
--   drop table public.call_flags;
--   alter table public.calls drop column media_flaps, drop column heard_unbilled_seconds,
--     drop column caller_rx, drop column caller_tx, drop column caller_audio_at,
--     drop column callee_rx, drop column callee_tx, drop column callee_audio_at;
--   (and put back 0006's calls_end_reason_check)

alter table public.calls
  add column if not exists media_flaps int not null default 0,
  add column if not exists heard_unbilled_seconds int not null default 0,
  add column if not exists caller_rx bigint,
  add column if not exists caller_tx bigint,
  add column if not exists caller_audio_at timestamptz,
  add column if not exists callee_rx bigint,
  add column if not exists callee_tx bigint,
  add column if not exists callee_audio_at timestamptz;

alter table public.calls drop constraint if exists calls_end_reason_check;
alter table public.calls
  add constraint calls_end_reason_check
  check (end_reason in ('hangup', 'lost', 'not_connected', 'account_paused',
                        'no_money', 'unstable'));

insert into public.matching_config (key, value) values
  ('flap_free', 8),
  ('flap_per_minute', 1),
  ('audio_packets_per_second', 10),  -- less than this is not "talking"
  ('flag_heard_seconds', 30)
  on conflict (key) do nothing;

create table if not exists public.call_flags (
  call_id       uuid not null references public.calls (id) on delete cascade,
  reason        text not null check (reason in ('heard_while_silent', 'unstable')),
  suspect_id    uuid references public.profiles (id) on delete set null,
  heard_seconds int not null default 0,
  flagged_at    timestamptz not null default now(),
  primary key (call_id, reason)
);
create index if not exists call_flags_suspect_idx on public.call_flags (suspect_id, flagged_at);
alter table public.call_flags enable row level security;
revoke all on public.call_flags from public, anon, authenticated;

create or replace function public.flag_call(call uuid, why text, suspect uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into public.call_flags (call_id, reason, suspect_id, heard_seconds)
  select call, why, suspect, c.heard_unbilled_seconds from public.calls c where c.id = call
  on conflict (call_id, reason) do update set heard_seconds = excluded.heard_seconds;
end $$;

-- As 0006, plus the count of lost sound and the end of a call that keeps
-- losing it.
create or replace function public.touch_call_media(call uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare c public.calls; both_hear boolean; allowed int;
begin
  select * into c from public.calls where id = call and ended_at is null for update;
  if c.id is null then return; end if;
  both_hear := c.caller_media = 'connected' and c.callee_media = 'connected';
  if both_hear then
    if c.media_since is null and least(c.caller_beat, c.callee_beat)
         >= now() - make_interval(secs => public.cfg('beat_limit_seconds')) then
      update public.calls
         set media_since = now(), connected_at = coalesce(connected_at, now()),
             media_lost_at = null
       where id = call;
    end if;
  elsif c.media_since is not null then
    update public.calls
       set connected_seconds = public.call_seconds_now(c),
           media_since = null, media_lost_at = now(), media_flaps = media_flaps + 1
     where id = call;
    allowed := public.cfg('flap_free') + public.cfg('flap_per_minute')
               * floor(extract(epoch from now() - c.connected_at) / 60)::int;
    if c.media_flaps + 1 > allowed then
      perform public.flag_call(call, 'unstable',
        case when c.caller_media <> 'connected' then c.caller_id else c.callee_id end);
      perform public.finish_call(call, 'unstable');
    end if;
  elsif c.connected_at is not null and c.media_lost_at is null then
    update public.calls set media_lost_at = now() where id = call;
  end if;
end $$;

-- From the app every few seconds during a call: the audio packets this phone
-- has sent and received since the call's sound started (numbers only grow,
-- except after the sound is rebuilt).
create or replace function public.report_audio(call uuid, sent bigint, received bigint)
returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); c public.calls; me_caller boolean;
        prev_rx bigint; prev_at timestamptz; mine text; theirs text;
        secs int; got bigint; suspect uuid;
begin
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if sent is null or received is null or sent < 0 or received < 0
     or sent > 1000000000 or received > 1000000000 then
    raise exception 'bad audio counts' using errcode = '22023';
  end if;
  select * into c from public.calls
   where id = call and (caller_id = uid or callee_id = uid) for update;
  if c.id is null then raise exception 'no such call' using errcode = '42501'; end if;
  if c.ended_at is not null then return; end if;

  me_caller := c.caller_id = uid;
  if me_caller then
    prev_rx := c.caller_rx; prev_at := c.caller_audio_at; mine := c.caller_media; theirs := c.callee_media;
    update public.calls set caller_rx = received, caller_tx = sent, caller_audio_at = now() where id = call;
  else
    prev_rx := c.callee_rx; prev_at := c.callee_audio_at; mine := c.callee_media; theirs := c.caller_media;
    update public.calls set callee_rx = received, callee_tx = sent, callee_audio_at = now() where id = call;
  end if;

  if prev_at is null or c.connected_at is null or received < prev_rx then return; end if;
  secs := least(floor(extract(epoch from now() - prev_at))::int, 30);
  got := received - prev_rx;
  if secs < 1 or got < secs * public.cfg('audio_packets_per_second') then return; end if;
  if mine = 'connected' and theirs = 'connected' then return; end if;

  -- This phone receives the other's voice, yet one of the two says there is
  -- no sound. The one claiming silence is the suspect: myself when I say it
  -- while receiving, otherwise the other phone.
  suspect := case when mine <> 'connected' then uid
                  when me_caller then c.callee_id else c.caller_id end;
  update public.calls set heard_unbilled_seconds = heard_unbilled_seconds + secs
   where id = call returning * into c;
  if c.heard_unbilled_seconds >= public.cfg('flag_heard_seconds') then
    perform public.flag_call(call, 'heard_while_silent', suspect);
  end if;
end $$;

-- Calls put on call_flags, newest first, with how often the same person was
-- flagged. Shows neither the other person nor anything said.
create or replace function public.admin_flagged_calls(max_rows int default 50)
returns table (call_id uuid, reason text, suspect_id uuid, suspect_name text,
               suspect_flags bigint, heard_seconds int, billed_seconds int,
               started_at timestamptz, flagged_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.require_admin('super_admin');
  return query
    select f.call_id, f.reason, f.suspect_id, p.display_name,
           (select count(*) from public.call_flags g where g.suspect_id = f.suspect_id),
           f.heard_seconds, c.connected_seconds, c.started_at, f.flagged_at
      from public.call_flags f
      join public.calls c on c.id = f.call_id
      left join public.profiles p on p.id = f.suspect_id
     order by f.flagged_at desc
     limit least(greatest(max_rows, 1), 200);
end $$;

revoke all on function public.flag_call(uuid, text, uuid),
  public.report_audio(uuid, bigint, bigint), public.admin_flagged_calls(int)
  from public, anon;
revoke all on function public.flag_call(uuid, text, uuid) from authenticated;
grant execute on function public.report_audio(uuid, bigint, bigint),
  public.admin_flagged_calls(int) to authenticated;
