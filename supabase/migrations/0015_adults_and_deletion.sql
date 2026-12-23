-- VOXORA: "seems to be under 18" as a report reason, and a fuller account
-- deletion.
--
-- VOXORA is for adults only. Everyone confirms they are 18 or older when they
-- make an account; this lets the other person report someone who seems not
-- to be. Such a report is urgent, like a worry about self-harm, so staff see
-- it first (admin_list_reports orders urgent reports first).
--
-- Deleting an account (delete_my_account) now also removes the phone's
-- notification address, the recovery code and the person's finished searches,
-- as the Privacy Policy says. Calls, money records and reports stay: the other
-- person's History, the accounts and safety need them.
--
-- Run after 0001 to 0014. It can safely be run twice. It deletes nothing.
--
-- To undo:
--   run 0003's delete_my_account() again;
--   drop trigger reports_underage_urgent on public.reports;
--   drop function public.reports_underage_urgent();
--   (and put back 0001's reports_category_check, once no report uses 'underage')

alter table public.reports drop constraint if exists reports_category_check;
alter table public.reports
  add constraint reports_category_check check (category in (
    'abuse', 'money', 'fraud', 'private_info',
    'harmful_advice', 'fake_expert', 'self_harm', 'underage'));

create or replace function public.reports_underage_urgent() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.category = 'underage' then new.priority := 'urgent'; end if;
  return new;
end $$;

drop trigger if exists reports_underage_urgent on public.reports;
create trigger reports_underage_urgent before insert on public.reports
  for each row execute function public.reports_underage_urgent();

revoke all on function public.reports_underage_urgent() from public, anon, authenticated;

-- As 0003, plus the notification address, recovery code and finished searches.
create or replace function public.delete_my_account() returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); left_over bigint;
begin
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if not exists (select 1 from public.profiles where id = uid) then return; end if;
  if exists (select 1 from public.calls
              where (caller_id = uid or callee_id = uid) and ended_at is null) then
    raise exception 'finish your call first';
  end if;

  -- The status change cancels searches and rings (see 0002).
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
end $$;
