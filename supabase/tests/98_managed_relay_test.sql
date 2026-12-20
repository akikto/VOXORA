-- 0010: who may have a password for the managed relay.
begin;
insert into auth.users (id) select ('98000000-0000-0000-0000-00000000000' || i)::uuid from generate_series(1, 3) i;
do $$
declare
  a uuid := '98000000-0000-0000-0000-000000000001'; b uuid := '98000000-0000-0000-0000-000000000002';
  stranger uuid := '98000000-0000-0000-0000-000000000003'; p uuid; cid uuid; j jsonb;
begin
  foreach p in array array[a, b, stranger] loop
    perform t.act(p); perform public.create_profile('Person', '26-35', true, 'v1');
  end loop;
  perform t.sys();
  insert into public.calls (caller_id, callee_id) values (a, b) returning id into cid;

  perform t.act(a);
  perform t.fails(format('select public.relay_ticket(%L)', cid), '%not set up%', 'no ticket while the relay is off');
  perform t.sys();
  update public.call_config set value = 'cloudflare' where key = 'relay_provider';
  update public.call_config set value = 'stun:s.example.org:3478' where key = 'stun_urls';

  perform t.act(a); j := public.ice_servers(cid);
  perform t.ok((j ->> 'managed')::boolean and (j ->> 'relay_only')::boolean and jsonb_array_length(j -> 'servers') = 0,
    'with the managed relay on, the phone is sent to it and gets no other server');
  j := public.relay_ticket(cid);
  perform t.ok((j ->> 'ttl')::int = 21600 and (j ->> 'relay_only')::boolean, 'the caller gets a ticket');
  perform t.act(b); j := public.relay_ticket(cid);
  perform t.ok(j ? 'ttl', 'the one who was called gets a ticket');
  perform t.act(stranger);
  perform t.fails(format('select public.relay_ticket(%L)', cid), '%no such call%', 'a stranger gets no ticket');
  perform t.sys();
  perform t.ok((select relay_tickets from public.calls where id = cid) = 2, 'only tickets that were given are counted');

  update public.matching_config set value = 3 where key = 'relay_tickets_per_call';
  perform t.act(a); perform public.relay_ticket(cid);
  perform t.fails(format('select public.relay_ticket(%L)', cid), '%too many tries%', 'tickets of one call run out');
  perform t.sys();
  update public.calls set ended_at = now() where id = cid;
  perform t.act(a);
  perform t.fails(format('select public.relay_ticket(%L)', cid), '%has ended%', 'no ticket for a finished call');
  perform t.sys();
  perform t.ok(not has_function_privilege('anon', 'public.relay_ticket(uuid)', 'execute'), 'not without a sign-in');
end $$;
rollback;
