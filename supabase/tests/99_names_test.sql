-- 0009: nicknames, and the indexes that keep a search fast.
begin;
insert into auth.users (id) select ('99000000-0000-0000-0000-00000000000' || i)::uuid from generate_series(1, 5) i;
do $$
declare
  a uuid := '99000000-0000-0000-0000-000000000001'; b uuid := '99000000-0000-0000-0000-000000000002';
  bad text; shown text;
begin
  perform t.act(a);
  foreach bad in array array['9876543210', '98765 43210', '৯৮৭৬৫৪৩২১০', '९८७६५४३२१०', 'call 98-76-54'] loop
    perform t.fails(format('select public.create_profile(%L, ''26-35'', true, ''v1'')', bad),
      '%phone number%', 'a nickname cannot be ' || bad);
  end loop;
  perform t.fails(format('select public.create_profile(%L, ''26-35'', true, ''v1'')', U&'\200B\200B'),
    '%1 to 40%', 'a nickname nobody can see is refused');
  perform t.fails(format('select public.create_profile(%L, ''26-35'', true, ''v1'')', U&'\200D'),
    '%1 to 40%', 'a joiner alone is not a nickname');
  perform t.fails($q$select public.create_profile('V O X ORA Support', '26-35', true, 'v1')$q$,
    '%not allowed%', 'nobody can call themselves VOXORA');
  perform public.create_profile(U&'Ri\200Bya\202E 2001', '26-35', true, 'v1');
  select display_name into shown from public.profiles;
  perform t.ok(shown = 'Riya 2001', 'hidden characters are taken out, a year is fine');
  perform public.update_profile(p_display_name => U&'\09B0\200D\09CD\09AF\09BE\09AC');
  select display_name into shown from public.profiles;
  perform t.ok(shown = U&'\09B0\200D\09CD\09AF\09BE\09AC', 'the joiner inside a Bangla name stays');
  perform t.fails($q$select public.update_profile(p_display_name => '9876543210')$q$,
    '%phone number%', 'a later change is checked too');

  perform t.act(b);
  perform public.create_profile('Mira', '26-35', true, 'v1');
  perform public.delete_my_account();
  perform t.fails(format('update public.profiles set display_name = ''Support'' where id = %L', b),
    '%permission denied%', 'a closed account cannot rename itself');
  perform public.update_profile(p_display_name => 'Support');
  perform t.sys();
  perform t.ok((select display_name from public.profiles where id = b) = '—', 'a closed account stays nameless');

  perform t.ok((select count(*) from pg_indexes where schemaname = 'public'
                 and indexname in ('calls_caller_time_idx', 'calls_callee_time_idx', 'reports_reporter_idx')) = 3,
    'calls and reports can be looked up by person');
end $$;
rollback;
