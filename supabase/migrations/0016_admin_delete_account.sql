-- VOXORA: staff can delete an account for a person who asks by email.
--
-- The delete-account page lets people ask by email when they no longer have
-- the app. admin_set_user_status(..., 'closed') only closes an account; it
-- leaves the nickname, choices, push address and recovery code. This adds
-- admin_delete_account(), which does exactly what the person's own
-- "Delete account" does, ends a running call first, and writes it to the
-- audit log. Super admins only; never for staff accounts.
--
-- Both paths now share erase_account(), so they cannot drift apart.
-- It can also be used on an account an admin closed earlier, to remove what
-- that left behind.
--
-- Run after 0001 to 0015. It can safely be run twice. Nothing is deleted when
-- it runs; only when the new function is used.
--
-- To undo:
--   run 0015's delete_my_account() again, then
--   drop function public.admin_delete_account(uuid, text), public.erase_account(uuid);

-- Closes the account and removes what Privacy Policy section 4 says is
-- removed. Returns the wallet balance that was closed.
create or replace function public.erase_account(uid uuid) returns bigint
language plpgsql security definer set search_path = '' as $$
declare left_over bigint;
begin
  -- The status change cancels searches and rings (0002) and ends a running
  -- call (0005).
  update public.profiles set status = 'closed', display_name = '—' where id = uid;

  delete from public.presence          where user_id = uid;
  delete from public.match_preferences where user_id = uid;
  delete from public.favourites        where user_id = uid or peer_id = uid;
  delete from public.blocks            where blocker_id = uid;
  delete from public.push_devices      where user_id = uid;
  delete from public.recovery_codes    where user_id = uid;
  delete from public.match_requests    where caller_id = uid and status not in ('searching', 'ringing');

  select balance_paise into left_over from public.wallets where user_id = uid;
  if left_over > 0 then
    perform public.post_ledger(uid, 'account_closure', -left_over, 'closure:' || uid);
  end if;
  return coalesce(left_over, 0);
end $$;

-- As 0015, through erase_account().
create or replace function public.delete_my_account() returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if not exists (select 1 from public.profiles where id = uid) then return; end if;
  if exists (select 1 from public.calls
              where (caller_id = uid or callee_id = uid) and ended_at is null) then
    raise exception 'finish your call first';
  end if;
  perform public.erase_account(uid);
end $$;

create or replace function public.admin_delete_account(target uuid, reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare old_status text; closed bigint;
begin
  perform public.require_admin('super_admin');
  perform public.require_reason(reason);
  if target = auth.uid() then raise exception 'you cannot delete your own account here'; end if;
  if exists (select 1 from public.admin_users where user_id = target) then
    raise exception 'remove this person from staff first' using errcode = '42501';
  end if;
  select status into old_status from public.profiles where id = target for update;
  if old_status is null then raise exception 'no such person'; end if;
  closed := public.erase_account(target);
  insert into public.audit_logs (actor_id, action, target_type, target_id, reason, details)
  values (auth.uid(), 'delete_account', 'profile', target::text, reason,
          jsonb_build_object('from', old_status, 'closed_balance_paise', closed));
end $$;

revoke all on function public.erase_account(uuid) from public, anon, authenticated;
revoke all on function public.admin_delete_account(uuid, text) from public, anon;
grant execute on function public.admin_delete_account(uuid, text) to authenticated;
