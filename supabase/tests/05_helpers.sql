-- Small helpers shared by the test files.

create schema t;
grant usage on schema t to authenticated, anon;

create function t.ok(cond boolean, name text) returns void language plpgsql as $$
begin
  if cond is not true then raise exception 'FAILED: %', name; end if;
  raise notice 'ok - %', name;
end $$;

-- Acts as a signed-in person. aal2 means they passed multi-factor sign-in.
create function t.act(uid uuid, aal text default 'aal1') returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', uid, 'aal', aal)::text, true);
  execute 'set local role authenticated';
end $$;

-- Back to the server's own rights, as the matching service would have.
create function t.sys() returns void language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
end $$;

create function t.fails(stmt text, pattern text, name text) returns void language plpgsql as $$
begin
  begin
    execute stmt;
  exception when others then
    if sqlerrm ilike pattern then
      raise notice 'ok - %', name;
      return;
    end if;
    raise exception 'FAILED: % (wrong error: %)', name, sqlerrm;
  end;
  raise exception 'FAILED: % (no error)', name;
end $$;


-- Gives people a wallet with test money, as create_profile() would. Matching
-- needs one since 0004 looks at the real balance.
create function t.fund(ids uuid[], paise bigint default 10000) returns void
language plpgsql as $$
begin
  insert into public.wallets (user_id, daily_limit_paise)
  select unnest(ids), 5000 on conflict do nothing;
  perform public.post_ledger(i, 'test_credit', paise, 'test:' || i)
     from unnest(ids) i;
end $$;

-- Ends every running call the way the server does, so that reserves are given
-- back (P5), and moves old calls out of the "recent calls" window.
create function t.end_calls() returns void language plpgsql as $$
declare r record;
begin
  for r in select id from public.calls where ended_at is null loop
    perform public.finish_call(r.id, 'hangup');
  end loop;
  update public.calls set started_at = started_at - interval '1 day';
end $$;
