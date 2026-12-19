-- Acceptance tests for docs/VOXORA_MASTER.md sections 04, 07 and 09.
-- Run with tests/run.sh. Any failed check stops the run with an error.

-- ------------------------------------------------------------- Sample people
do $$
begin
  insert into auth.users (id) select ('00000000-0000-0000-0000-00000000000' || n)::uuid
    from generate_series(1, 6) n;
  insert into public.profiles (id, display_name, age_band) values
    ('00000000-0000-0000-0000-000000000001', 'নদী', '18-25'),
    ('00000000-0000-0000-0000-000000000002', 'Riya', '26-35'),
    ('00000000-0000-0000-0000-000000000003', 'Arjun', '36+'),
    ('00000000-0000-0000-0000-000000000004', 'Mod', '26-35'),
    ('00000000-0000-0000-0000-000000000005', 'Super', '36+'),
    ('00000000-0000-0000-0000-000000000006', 'Percent%name', '18-25');
  insert into public.admin_users (user_id, role) values
    ('00000000-0000-0000-0000-000000000004', 'moderator'),
    ('00000000-0000-0000-0000-000000000005', 'super_admin');
  insert into public.calls (id, caller_id, callee_id, ended_at) values
    ('aaaaaaaa-0000-0000-0000-000000000001',
     '00000000-0000-0000-0000-000000000001',
     '00000000-0000-0000-0000-000000000002', now());
  insert into public.calls (id, caller_id, callee_id) values
    ('aaaaaaaa-0000-0000-0000-000000000002',
     '00000000-0000-0000-0000-000000000001',
     '00000000-0000-0000-0000-000000000003');
end $$;

-- ----------------------------------------------------------------- Privacy
do $$
begin
  perform t.ok(not exists (
    select 1 from information_schema.columns
    where table_schema = 'public'
      and column_name ~* '(phone|mobile|msisdn|whatsapp|contact_no)'),
    'no phone number column in any table');
  perform t.ok(not exists (
    select 1 from information_schema.parameters
    where specific_schema = 'public'
      and parameter_name ~* '(phone|mobile|msisdn|whatsapp|contact_no)'),
    'no phone number in any function input or output');
end $$;

-- ---------------------------------------------------------------- Matching
do $$
declare
  u1 uuid := '00000000-0000-0000-0000-000000000001';
  u2 uuid := '00000000-0000-0000-0000-000000000002';
  u3 uuid := '00000000-0000-0000-0000-000000000003';
  s text;
begin
  perform t.ok(public.are_matchable(u1, u2), 'two active people can match');
  perform t.ok(not public.are_matchable(u1, u1), 'nobody matches themselves');

  perform t.act(u1);
  perform public.block_user(u2);
  perform public.block_user(u2);  -- a second tap changes nothing
  perform t.fails(format('select public.block_user(%L)', u1),
    '%yourself%', 'you cannot block yourself');
  perform t.sys();
  perform t.ok(not public.are_matchable(u1, u2), 'a blocked person never matches (blocker first)');
  perform t.ok(not public.are_matchable(u2, u1), 'a blocked person never matches (blocked first)');
  perform t.ok(public.are_matchable(u1, u3), 'blocking one person leaves others alone');

  perform t.act(u1);
  perform public.unblock_user(u2);
  perform t.sys();
  perform t.ok(public.are_matchable(u1, u2), 'unblocking allows matching again');

  -- Restricted, suspended and closed people cannot search, receive or call.
  perform t.ok(public.can_use_calls(u3), 'an active person can use calls');
  for s in select unnest(array['restricted', 'suspended', 'closed']) loop
    update public.profiles set status = s where id = u3;
    perform t.ok(not public.can_use_calls(u3), s || ' people cannot use calls');
    perform t.ok(not public.are_matchable(u1, u3), s || ' people never match');
    perform t.ok(not public.are_matchable(u3, u1), s || ' people never match (reverse)');
  end loop;
  update public.profiles set status = 'active' where id = u3;
end $$;

-- ----------------------------------------------------------------- Reports
do $$
declare
  u1 uuid := '00000000-0000-0000-0000-000000000001';
  u2 uuid := '00000000-0000-0000-0000-000000000002';
  u3 uuid := '00000000-0000-0000-0000-000000000003';
  rid uuid;
begin
  perform t.act(u1);
  rid := public.report_user(u2, 'abuse', 'rude words', 'aaaaaaaa-0000-0000-0000-000000000001');
  perform t.sys();
  perform t.ok((select priority from public.reports where id = rid) = 'normal',
    'an ordinary report is normal priority');

  perform t.act(u1);
  rid := public.report_user(u3, 'self_harm');
  perform t.sys();
  perform t.ok((select priority from public.reports where id = rid) = 'urgent',
    'a self-harm worry is urgent');

  perform t.act(u1);
  perform t.fails(format('select public.report_user(%L, ''abuse'')', u1),
    '%yourself%', 'you cannot report yourself');
  perform t.fails(format('select public.report_user(%L, ''nonsense'')', u2),
    '%check constraint%', 'only the listed categories are accepted');
  perform t.fails(format('select public.report_user(%L, ''money'', null, %L)', u2,
    'aaaaaaaa-0000-0000-0000-000000000002'),
    '%was not between%', 'a report cannot point at someone else''s call');
  perform t.fails(format('select public.report_user(%L, ''abuse'')',
    'ffffffff-0000-0000-0000-000000000000'),
    '%no such person%', 'you cannot report someone who does not exist');
  perform t.fails(format('select public.report_user(%L, ''abuse'', %L)', u2, repeat('x', 501)),
    '%check constraint%', 'a description is at most 500 characters');

  -- Two reports are already in. Eight more make ten in the hour.
  for i in 1..8 loop
    perform public.report_user(u2, 'fraud');
  end loop;
  perform t.fails(format('select public.report_user(%L, ''fraud'')', u2),
    '%too many reports%', 'the 11th report in an hour is refused');
  perform t.sys();
end $$;

-- ------------------------------------------------- One person cannot see another
do $$
declare
  u1 uuid := '00000000-0000-0000-0000-000000000001';
  u2 uuid := '00000000-0000-0000-0000-000000000002';
  u3 uuid := '00000000-0000-0000-0000-000000000003';
  n int;
begin
  perform t.act(u2);
  select count(*) into n from public.profiles;
  perform t.ok(n = 1, 'a person sees only their own profile');
  perform public.block_user(u3);
  perform t.fails('select * from public.reports', '%permission denied%', 'reports cannot be read directly');
  perform t.fails('select * from public.audit_logs', '%permission denied%', 'the audit log cannot be read directly');
  perform t.fails('select * from public.admin_users', '%permission denied%', 'the staff list cannot be read directly');
  perform t.fails('select * from public.calls', '%permission denied%', 'calls cannot be read directly');
  perform t.fails(format('insert into public.reports (reporter_id, reported_id, category) values (%L, %L, ''abuse'')', u2, u1),
    '%permission denied%', 'reports cannot be written directly');
  perform t.fails(format('update public.profiles set status = ''active'' where id = %L', u2),
    '%permission denied%', 'nobody can change their own status');
  perform t.fails(format('insert into public.profiles (id, display_name, age_band) values (%L, ''x'', ''36+'')', u2),
    '%permission denied%', 'profiles cannot be created directly');
  perform public.update_profile(p_display_name => 'Riya D');
  select count(*) into n from public.profiles where display_name = 'Riya D';
  perform t.ok(n = 1, 'a person can change their own display name');
  select count(*) into n from public.blocks;
  perform t.ok(n = 1, 'a person sees their own blocks');

  perform t.act(u1);
  select count(*) into n from public.blocks;
  perform t.ok(n = 0, 'a person cannot see someone else''s blocks');
  perform t.fails(format('update public.profiles set display_name = ''hacked'' where id = %L', u2),
    '%permission denied%', 'nobody writes to profiles directly');
  perform t.sys();
  perform t.ok((select display_name from public.profiles where id = u2) = 'Riya D',
    'a person cannot change someone else''s name');

  -- Ordinary people, even with MFA, cannot use admin functions.
  perform t.act(u1, 'aal2');
  perform t.fails('select public.admin_dashboard()', '%not allowed%', 'ordinary people cannot open the dashboard');
  perform t.fails('select * from public.admin_list_reports()', '%not allowed%', 'ordinary people cannot list reports');
  perform t.fails('select * from public.admin_find_users(''Riya'')', '%not allowed%', 'ordinary people cannot search people');
  perform t.fails('select * from public.admin_audit_log()', '%not allowed%', 'ordinary people cannot read the audit log');
  perform t.fails(format('select public.admin_set_user_status(%L, ''suspended'', ''just because'')', u2),
    '%not allowed%', 'ordinary people cannot suspend others');
  perform t.sys();

  -- Internal helpers would leak who blocked whom, so people cannot call them.
  perform t.act(u1);
  perform t.fails(format('select public.are_matchable(%L, %L)', u1, u2),
    '%permission denied%', 'people cannot ask whether someone blocked them');
  perform t.fails(format('select public.can_use_calls(%L)', u2),
    '%permission denied%', 'people cannot ask whether someone is suspended');
  perform t.sys();
end $$;

-- --------------------------------------------------------------- Staff access
do $$
declare
  u4 uuid := '00000000-0000-0000-0000-000000000004';
  d jsonb;
begin
  -- One call in progress for the count. (Suspending someone ends their call,
  -- so the earlier sample call no longer counts.)
  update public.calls set ended_at = now() where ended_at is null;
  insert into public.calls (caller_id, callee_id)
  values ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002');
  perform t.act(u4, 'aal1');
  perform t.fails('select public.admin_dashboard()', '%not allowed%',
    'staff without multi-factor sign-in are refused');
  perform t.act(u4, 'aal2');
  d := public.admin_dashboard();
  perform t.ok((d ->> 'reports_open')::int >= 10, 'the dashboard counts open reports');
  perform t.ok((d ->> 'reports_urgent')::int = 1, 'the dashboard counts urgent reports');
  perform t.ok((d ->> 'calls_in_progress')::int = 1, 'the dashboard counts calls in progress');
  perform t.ok(not exists (select 1 from jsonb_object_keys(d) k where k ~* 'phone|mobile'),
    'the dashboard shows no phone data');
  perform t.sys();
end $$;

-- -------------------------------------------------------------- Staff actions
do $$
declare
  u2 uuid := '00000000-0000-0000-0000-000000000002';
  u3 uuid := '00000000-0000-0000-0000-000000000003';
  u4 uuid := '00000000-0000-0000-0000-000000000004';
  u5 uuid := '00000000-0000-0000-0000-000000000005';
  u6 uuid := '00000000-0000-0000-0000-000000000006';
  first_report uuid;
  n int;
begin
  perform t.act(u4, 'aal2');
  select r.id into first_report from public.admin_list_reports() r limit 1;
  perform t.ok((select priority from public.admin_list_reports() limit 1) = 'urgent',
    'urgent reports come first');

  perform t.fails(format('select public.admin_set_user_status(%L, ''suspended'', null)', u2),
    '%reason%', 'a status change needs a reason');
  perform t.fails(format('select public.admin_set_user_status(%L, ''suspended'', ''abc'')', u2),
    '%reason%', 'a very short reason is refused');
  perform t.fails(format('select public.admin_set_user_status(%L, ''banned'', ''long enough reason'')', u2),
    '%unknown status%', 'only known statuses are accepted');
  perform public.admin_set_user_status(u2, 'suspended', 'repeated abuse reports');
  perform t.sys();
  perform t.ok((select status from public.profiles where id = u2) = 'suspended', 'the person is suspended');
  perform t.ok(not public.can_use_calls(u2), 'a suspended person cannot use calls');
  perform t.ok(exists (
    select 1 from public.audit_logs
    where action = 'set_user_status' and actor_id = u4 and target_id = u2::text
      and details = '{"from": "active", "to": "suspended"}'::jsonb
      and reason = 'repeated abuse reports'),
    'the status change is in the audit log with who, why, from and to');

  perform t.act(u4, 'aal2');
  perform t.fails(format('select public.admin_set_user_status(%L, ''closed'', ''account closure'')', u3),
    '%super admin%', 'a moderator cannot close an account');
  perform t.fails(format('select public.admin_set_user_status(%L, ''suspended'', ''staff action'')', u5),
    '%super admin%', 'a moderator cannot act on another staff member');
  perform t.fails(format('select public.admin_set_user_status(%L, ''suspended'', ''my own account'')', u4),
    '%your own account%', 'staff cannot change their own account');
  perform public.admin_set_user_status(u2, 'active', 'appeal accepted');
  perform t.sys();
  perform t.ok(public.can_use_calls(u2), 'reinstating works');

  perform t.act(u5, 'aal2');
  perform public.admin_set_user_status(u3, 'closed', 'closed on request');
  perform t.fails(format('select public.admin_set_user_status(%L, ''active'', ''undo closure'')', u3),
    '%closed accounts%', 'a closed account stays closed');
  perform t.sys();

  -- Reports
  perform t.act(u4, 'aal2');
  perform t.fails(format('select public.admin_resolve_report(%L, ''dismissed'', '''')', first_report),
    '%reason%', 'closing a report needs a reason');
  perform t.fails(format('select public.admin_resolve_report(%L, ''maybe'', ''long enough reason'')', first_report),
    '%outcome%', 'a report ends as actioned or dismissed');
  perform public.admin_resolve_report(first_report, 'actioned', 'spoke to the person');
  perform t.fails(format('select public.admin_resolve_report(%L, ''dismissed'', ''second try here'')', first_report),
    '%already closed%', 'a closed report cannot be closed again');
  perform t.sys();
  perform t.ok((select status from public.reports where id = first_report) = 'actioned', 'the report is closed');
  perform t.ok(exists (select 1 from public.audit_logs where action = 'report_actioned' and target_id = first_report::text),
    'closing a report is in the audit log');

  -- Searching people: % and _ are plain letters, never wildcards.
  perform t.act(u4, 'aal2');
  select count(*) into n from public.admin_find_users('%%');
  perform t.ok(n = 0, 'searching for % does not list everyone');
  select count(*) into n from public.admin_find_users('Pe%');
  perform t.ok(n = 0, 'a % in a search is not a wildcard');
  select count(*) into n from public.admin_find_users('nt%na');
  perform t.ok(n = 1, 'a real % in a name can be found');
  select count(*) into n from public.admin_find_users('a');
  perform t.ok(n = 0, 'one letter is too short to search');
  select count(*) into n from public.admin_find_users(u6::text);
  perform t.ok(n = 1, 'a person can be found by their opaque id');
  perform t.sys();
end $$;

-- ----------------------------------------------------------------- Audit log
do $$
declare
  u4 uuid := '00000000-0000-0000-0000-000000000004';
  u5 uuid := '00000000-0000-0000-0000-000000000005';
  n int;
  intact_after_tamper boolean;
begin
  perform t.act(u4, 'aal2');
  perform t.fails('select * from public.admin_audit_log()', '%not allowed%',
    'a moderator cannot read the audit log');
  perform t.act(u5, 'aal2');
  select count(*) into n from public.admin_audit_log();
  perform t.ok(n = 4, 'a super admin can read all 4 audit records');
  perform t.ok(public.verify_audit_chain(), 'the audit chain is intact');
  perform t.sys();

  perform t.fails('update public.audit_logs set reason = ''changed text''', '%cannot be changed%',
    'audit records cannot be edited');
  perform t.fails('delete from public.audit_logs', '%cannot be changed%',
    'audit records cannot be deleted');
  perform t.fails('truncate public.audit_logs', '%cannot be changed%',
    'the audit log cannot be emptied');

  -- Someone with database owner rights switches the guard off and edits a row.
  -- The chain must notice. Everything is rolled back afterwards.
  perform set_config('request.jwt.claims',
    json_build_object('sub', u5, 'aal', 'aal2')::text, true);
  begin
    alter table public.audit_logs disable trigger audit_no_row_change;
    update public.audit_logs set reason = 'tampered reason'
     where id = (select min(id) from public.audit_logs);
    intact_after_tamper := public.verify_audit_chain();
    raise exception 'rollback-sentinel';
  exception when others then
    if sqlerrm <> 'rollback-sentinel' then raise; end if;
  end;
  perform t.ok(intact_after_tamper is false, 'an edited audit record is detected');

  begin
    alter table public.audit_logs disable trigger audit_no_row_change;
    delete from public.audit_logs where id = (select min(id) from public.audit_logs);
    intact_after_tamper := public.verify_audit_chain();
    raise exception 'rollback-sentinel';
  exception when others then
    if sqlerrm <> 'rollback-sentinel' then raise; end if;
  end;
  perform t.ok(intact_after_tamper is false, 'a removed audit record is detected');
  perform t.ok(public.verify_audit_chain(), 'the chain is intact again after the rollback');
end $$;
