#!/usr/bin/env bash
# Twenty phones poll, search, answer, cancel, hang up and go on and offline at
# the same time, at random. Nobody may end up in two calls, stay stuck, or hit
# a deadlock. Takes the database name as the first argument.
set -euo pipefail
DB="$1"
PEOPLE=20
ROUNDS=150
FIRST=601
LAST=$((FIRST + PEOPLE - 1))

psql -q -v ON_ERROR_STOP=1 -d "$DB" <<SQL
select t.live_fresh() \g /dev/null
-- Short waits, so that rings time out and searches widen during the test.
update public.matching_config set value = 1
 where key in ('ring_seconds', 'step_seconds', 'sweep_every_seconds', 'pair_cooldown_seconds');
create table t.problems (what text);
create table t.counts (what text);
grant insert on t.problems, t.counts to authenticated;
insert into auth.users (id) select t.u(i) from generate_series($FIRST, $LAST) i;
insert into public.profiles (id, display_name, age_band)
  select t.u(i), 'Stress ' || i, '26-35' from generate_series($FIRST, $LAST) i;
insert into public.match_preferences (user_id) select t.u(i) from generate_series($FIRST, $LAST) i;
select t.fund(array(select t.u(i) from generate_series($FIRST, $LAST) i)) \g /dev/null

-- One phone. Every step is its own transaction, as it is for the real app.
create procedure t.play(me uuid, rounds int) language plpgsql as \$\$
declare s jsonb; dice float;
begin
  for i in 1..rounds loop
    begin
      perform t.act(me);
      s := public.sync_matching();
    exception when others then
      insert into t.problems values ('poll: ' || sqlstate || ' ' || sqlerrm);
    end;
    commit;
    begin
      perform t.act(me);
      dice := random();
      if s -> 'call' <> 'null' then
        if dice < 0.4 then perform public.end_call((s #>> '{call,id}')::uuid); end if;
      elsif s -> 'incoming' <> 'null' then
        if dice < 0.6 then
          if public.respond_to_request((s #>> '{incoming,request_id}')::uuid, true) is not null then
            insert into t.counts values ('answered');
          end if;
        elsif dice < 0.8 then
          perform public.respond_to_request((s #>> '{incoming,request_id}')::uuid, false);
        end if;
      elsif s #>> '{search,status}' in ('searching', 'ringing') then
        if dice < 0.15 then perform public.cancel_search(); end if;
      elsif dice < 0.4 then
        perform public.start_search(p_mood => 'fun', p_role => 'both');
      elsif dice < 0.9 then
        perform public.set_presence(true);
      else
        perform public.set_presence(false);
      end if;
    exception when others then
      -- Pressing search in the moment a ring arrives is refused politely.
      if sqlerrm not like '%already searching or on a call%' then
        insert into t.problems values (sqlstate || ' ' || sqlerrm);
      end if;
    end;
    commit;
    perform pg_sleep(random() * 0.02);
  end loop;
end \$\$;
SQL

export DB
seq "$FIRST" "$LAST" | xargs -P "$PEOPLE" -I{} \
  psql -q -v ON_ERROR_STOP=1 -d "$DB" -c "call t.play(t.u({}), $ROUNDS)"

psql -q -v ON_ERROR_STOP=1 -d "$DB" <<SQL
do \$\$
declare n int; calls int; first_problem text;
begin
  select count(*), min(what) into n, first_problem from t.problems;
  if n > 0 then raise exception 'FAILED: % unexpected errors, for example: %', n, first_problem; end if;
  select count(*) into calls from t.counts;
  if calls < 20 then raise exception 'FAILED: only % calls were answered, the test did too little', calls; end if;

  select count(*) into n from (
    select person from public.calls c, lateral (values (c.caller_id), (c.callee_id)) v(person)
     where c.ended_at is null group by person having count(*) > 1) twice;
  if n > 0 then raise exception 'FAILED: % people are in two calls', n; end if;

  -- What presence says must be true.
  select count(*) into n from public.presence p
   where p.user_id between t.u($FIRST) and t.u($LAST)
     and p.activity is distinct from (case
       when exists (select 1 from public.calls c where c.ended_at is null
                     and p.user_id in (c.caller_id, c.callee_id)) then 'busy'
       when exists (select 1 from public.match_requests r where r.caller_id = p.user_id
                     and r.status in ('searching', 'ringing')) then 'searching'
       when exists (select 1 from public.match_requests r where r.receiver_id = p.user_id
                     and r.status = 'ringing') then 'ringing'
       else 'idle' end);
  if n > 0 then raise exception 'FAILED: % people have the wrong state', n; end if;

  -- Everyone puts the phone down. Nothing may stay behind.
  update public.presence set last_heartbeat = now() - interval '5 minutes';
  update public.match_requests set ring_expires_at = now() - interval '1 second' where status = 'ringing';
  perform public.sweep_matching();
  select count(*) into n from public.presence where activity <> 'idle';
  if n > 0 then raise exception 'FAILED: % people are stuck', n; end if;
  raise notice 'ok - $PEOPLE phones did $((PEOPLE * ROUNDS)) random things at once, % calls answered, nobody stuck', calls;
end \$\$;
SQL
