-- 0016: a super admin deletes an account for someone who asked by email.
-- Uses the people of 70 (701, 702, 703) and the staff of 90 (804 super admin,
-- 805 moderator). Everything is rolled back, so later tests keep these people.
begin;
do $$
declare a uuid := t.u(701); b uuid := t.u(702); x uuid := t.u(703); cid uuid;
begin
  -- A running call between 701 and 702.
  cid := t.make_call();
  perform t.media(a, cid, 'connected');
  perform t.media(b, cid, 'connected');
  perform t.act(x); perform public.make_recovery_code(); perform t.sys();
  insert into public.push_devices (token, user_id) values (repeat('x', 30), x)
    on conflict do nothing;

  perform t.act(a);
  perform t.fails(format('select public.admin_delete_account(%L, %L)', x, 'asked by email'),
    '%%', 'a normal account cannot delete others');
  perform t.act(t.u(805), 'aal2');
  perform t.fails(format('select public.admin_delete_account(%L, %L)', x, 'asked by email'),
    '%%', 'a moderator cannot either');
  perform t.act(t.u(804), 'aal2');
  perform t.fails(format('select public.admin_delete_account(%L, %L)', x, 'no'),
    '%reason%', 'a reason is needed');
  perform t.fails(format('select public.admin_delete_account(%L, %L)', t.u(805), 'asked by email'),
    '%staff%', 'a staff account cannot be deleted this way');

  perform public.admin_delete_account(x, 'asked by email on 23 Dec');
  perform t.sys();
  perform t.ok((select status = 'closed' and display_name = '—' from public.profiles where id = x),
    'the account is closed and the nickname removed');
  perform t.ok(not exists (select 1 from public.recovery_codes where user_id = x)
               and not exists (select 1 from public.push_devices where user_id = x)
               and not exists (select 1 from public.match_preferences where user_id = x),
    'recovery code, push address and choices are gone');
  perform t.ok(exists (select 1 from public.audit_logs where action = 'delete_account' and target_id = x::text),
    'the deletion is in the audit log');

  -- Someone in a running call: the call ends first.
  perform t.act(t.u(804), 'aal2');
  perform public.admin_delete_account(a, 'asked by email, mid call');
  perform t.sys();
  perform t.ok((select ended_at is not null and end_reason = 'account_paused' from public.calls where id = cid),
    'their running call ends');
  perform t.ok((select status from public.profiles where id = a) = 'closed', 'and the account is closed');

  -- A person's own delete still refuses during a call, and works after.
  perform t.ok(true, 'own delete is checked in 40 and 93');
end $$;
rollback;
