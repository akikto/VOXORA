#!/usr/bin/env bash
# Many callers search at the same moment. No receiver may ring for two of
# them, and nobody may be left half-booked. Needs a running PostgreSQL and
# the database name as the first argument (run.sh passes it).
set -euo pipefail
DB="$1"
RECEIVERS=5
CALLERS=40
FIRST=201
LAST=$((FIRST + RECEIVERS + CALLERS - 1))
uuid() { printf '00000000-0000-0000-0000-%012d' "$1"; }

psql -q -v ON_ERROR_STOP=1 -d "$DB" <<SQL
-- Start from a quiet system: nobody left over from earlier tests is online.
delete from public.match_attempts;
delete from public.match_requests;
update public.presence set online = false, activity = 'idle';
insert into auth.users (id)
  select ('00000000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid
  from generate_series($FIRST, $LAST) i;
insert into public.profiles (id, display_name, age_band)
  select ('00000000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'Load ' || i, '26-35'
  from generate_series($FIRST, $LAST) i;
select t.fund(array(select id from public.profiles
  where id between '$(uuid $FIRST)' and '$(uuid $LAST)')) \g /dev/null
insert into public.match_preferences (user_id)
  select id from public.profiles
  where id between '$(uuid $FIRST)' and '$(uuid $LAST)';
insert into public.presence (user_id, online, available_since)
  select ('00000000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, true,
         now() - (i || ' seconds')::interval
  from generate_series($FIRST, $((FIRST + RECEIVERS - 1))) i;
SQL

search_as() {
  psql -q -At -v ON_ERROR_STOP=1 -d "$DB" >/dev/null <<SQL
begin;
select set_config('request.jwt.claims',
  json_build_object('sub', '$(uuid "$1")', 'aal', 'aal1')::text, true);
set local role authenticated;
select public.start_search(p_mood => 'heart');
commit;
SQL
}
export -f search_as uuid
export DB

seq $((FIRST + RECEIVERS)) "$LAST" | xargs -P 16 -I{} bash -c 'search_as {}'

psql -q -v ON_ERROR_STOP=1 -d "$DB" <<SQL
do \$\$
declare ringing int; receivers int; busiest int; searching int; marked int;
begin
  select count(*), count(distinct receiver_id) into ringing, receivers
    from public.match_requests
   where status = 'ringing' and caller_id between '$(uuid $((FIRST + RECEIVERS)))' and '$(uuid $LAST)';
  select max(n) into busiest from (
    select count(*) n from public.match_requests
     where status = 'ringing' group by receiver_id) q;
  select count(*) into searching from public.match_requests
   where status = 'searching' and caller_id between '$(uuid $((FIRST + RECEIVERS)))' and '$(uuid $LAST)';
  select count(*) into marked from public.presence
   where activity = 'ringing' and user_id between '$(uuid $FIRST)' and '$(uuid $((FIRST + RECEIVERS - 1)))';
  if ringing <> $RECEIVERS or receivers <> $RECEIVERS then
    raise exception 'FAILED: % requests ringing for % receivers, expected $RECEIVERS', ringing, receivers;
  end if;
  if busiest <> 1 then raise exception 'FAILED: a receiver rings for % callers', busiest; end if;
  if searching <> $CALLERS - $RECEIVERS then
    raise exception 'FAILED: % callers still searching, expected %', searching, $CALLERS - $RECEIVERS;
  end if;
  if marked <> $RECEIVERS then raise exception 'FAILED: % receivers marked ringing', marked; end if;
  raise notice 'ok - % callers searched at once, % receivers each rang for exactly one', $CALLERS, $RECEIVERS;
end \$\$;
SQL
