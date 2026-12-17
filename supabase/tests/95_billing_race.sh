#!/usr/bin/env bash
# Sixteen phones call each other for real seconds at a very high price, with
# little money: they poll, report sound, go silent, hang up twice at once and
# add credit, all at random. Afterwards every paisa must be accounted for.
# Takes the database name as the first argument.
set -euo pipefail
DB="$1"
PEOPLE=16
ROUNDS=220
FIRST=901
LAST=$((FIRST + PEOPLE - 1))

psql -q -v ON_ERROR_STOP=1 -d "$DB" <<SQL
select t.voice_fresh() \g /dev/null
update public.matching_config set value = 1
 where key in ('ring_seconds', 'step_seconds', 'sweep_every_seconds', 'pair_cooldown_seconds', 'beat_limit_seconds');
update public.wallet_config set value = 2000000 where key = 'test_credit_daily_paise';
-- 1000 rupees a minute: every second costs 1666 paise.
insert into public.call_rates (paise, per_seconds, starts_at) values (100000, 60, now());
create table if not exists t.money_problems (what text);
grant insert on t.money_problems to authenticated;
insert into auth.users (id) select t.u(i) from generate_series($FIRST, $LAST) i;
insert into public.profiles (id, display_name, age_band)
  select t.u(i), 'Race ' || i, '26-35' from generate_series($FIRST, $LAST) i;
insert into public.match_preferences (user_id) select t.u(i) from generate_series($FIRST, $LAST) i;
select t.fund(array(select t.u(i) from generate_series($FIRST, $LAST) i), 6000) \g /dev/null
update public.wallets set daily_limit_paise = 100000 where user_id between t.u($FIRST) and t.u($LAST);

create or replace procedure t.pay_play(me uuid, rounds int) language plpgsql as \$\$
declare s jsonb; dice float; last_call uuid;
begin
  for i in 1..rounds loop
    begin
      perform t.act(me);
      s := public.sync_matching();
    exception when others then
      insert into t.money_problems values ('poll: ' || sqlstate || ' ' || sqlerrm);
    end;
    commit;
    begin
      perform t.act(me);
      dice := random();
      if s -> 'call' <> 'null' then
        last_call := (s #>> '{call,id}')::uuid;
        if dice < 0.90 then perform public.report_media(last_call, 'connected');
        elsif dice < 0.93 then perform public.report_media(last_call, 'reconnecting');
        elsif dice < 0.94 then perform public.end_call(last_call);
        end if;
      elsif last_call is not null and dice < 0.1 then
        perform public.end_call(last_call);   -- again, after it is over
      elsif s -> 'incoming' <> 'null' then
        perform public.respond_to_request((s #>> '{incoming,request_id}')::uuid, dice < 0.95);
      elsif s #>> '{search,status}' in ('searching', 'ringing') then
        if dice < 0.1 then perform public.cancel_search(); end if;
      elsif dice < 0.2 then
        perform public.add_test_credit(5000, gen_random_uuid());
      elsif dice < 0.6 and (public.my_account() #>> '{wallet,balance_paise}')::int >= 100 then
        perform public.start_search(p_mood => 'fun', p_role => 'both');
      else
        perform public.set_presence(true);
      end if;
    exception when others then
      -- Being out of money or just matched is normal here. Anything else is not.
      if sqlerrm not like '%not enough balance%' and sqlerrm not like '%already searching%'
         and sqlerrm not like '%limit for today%' then
        insert into t.money_problems values (sqlstate || ' ' || sqlerrm);
      end if;
    end;
    commit;
    perform pg_sleep(case when random() < 0.02 then 1.3 else random() * 0.1 end);
    commit;
  end loop;
end \$\$;
SQL

for i in $(seq "$FIRST" "$LAST"); do
  psql -q -d "$DB" -c "call t.pay_play(t.u($i), $ROUNDS)" &
done
wait

psql -q -v ON_ERROR_STOP=1 -d "$DB" <<SQL
do \$\$
declare bad text; n int; broke int; paid bigint; lowest bigint;
begin
  select string_agg(distinct what, '; ') into bad from t.money_problems;
  if bad is not null then raise exception 'FAILED: errors while paying at once: %', bad; end if;
  perform t.end_calls();
  select string_agg(what || ' ' || id, '; ') into bad from public.billing_problems();
  if bad is not null then raise exception 'FAILED: the money does not add up: %', bad; end if;
  select count(*), count(*) filter (where c.end_reason = 'no_money'), coalesce(sum(s.caller_charge_paise + s.callee_charge_paise), 0)
    into n, broke, paid
    from public.call_settlements s join public.calls c on c.id = s.call_id
   where c.caller_id between t.u($FIRST) and t.u($LAST);
  select min(balance_paise) into lowest from public.wallets;
  if lowest < 0 then raise exception 'FAILED: a wallet is below zero'; end if;
  if exists (select 1 from public.wallets w where public.spent_today_paise(w.user_id) > w.daily_limit_paise
              and w.user_id between t.u($FIRST) and t.u($LAST)) then
    raise exception 'FAILED: someone spent more than their daily limit';
  end if;
  if n < 20 or broke < 1 or paid = 0 then
    raise exception 'FAILED: the test was too quiet to prove anything (% calls, % out of money, % paise)', n, broke, paid;
  end if;
  raise notice 'ok - $PEOPLE phones paid at the same time: % calls, % ended by an empty wallet or limit, % paise, every paisa accounted for', n, broke, paid;
end \$\$;
SQL
