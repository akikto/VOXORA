-- VOXORA: safety, moderation and admin (phase P7).
--
-- Rules from docs/VOXORA_MASTER.md that this file enforces in the database:
--   * No phone number column anywhere (section 04.1, 06.2).
--   * Blocked, restricted, suspended and closed people never match (09).
--   * Every admin action needs a reason and leaves an audit record (04.6, 07).
--   * Audit records cannot be changed or deleted, and tampering is detectable.
--   * Admin access needs MFA (the session must be at assurance level aal2).
--   * Admins work only through the functions below, never on raw tables, and
--     nothing here gives access to call audio or to anything private.
--
-- "profiles" and "calls" are the smallest versions that the safety tables need.
-- When the backend phase (P2/P4) adds more columns, keep these names.

create table if not exists public.profiles (
  id           uuid primary key references auth.users (id) on delete cascade,
  display_name text not null
               check (char_length(btrim(display_name)) between 1 and 40),
  age_band     text not null check (age_band in ('18-25', '26-35', '36+')),
  status       text not null default 'active'
               check (status in ('active', 'restricted', 'suspended', 'closed')),
  created_at   timestamptz not null default now()
);

create table if not exists public.calls (
  id         uuid primary key default gen_random_uuid(),
  caller_id  uuid not null references public.profiles (id),
  callee_id  uuid not null references public.profiles (id),
  started_at timestamptz not null default now(),
  ended_at   timestamptz,
  check (caller_id <> callee_id)
);

create table public.blocks (
  blocker_id uuid not null references public.profiles (id) on delete cascade,
  blocked_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

create table public.reports (
  id                uuid primary key default gen_random_uuid(),
  reporter_id       uuid not null references public.profiles (id) on delete cascade,
  reported_id       uuid not null references public.profiles (id) on delete cascade,
  call_id           uuid references public.calls (id),
  category          text not null check (category in (
                      'abuse', 'money', 'fraud', 'private_info',
                      'harmful_advice', 'fake_expert', 'self_harm')),
  description       text check (char_length(description) <= 500),
  priority          text not null default 'normal'
                    check (priority in ('normal', 'urgent')),
  status            text not null default 'open'
                    check (status in ('open', 'actioned', 'dismissed')),
  created_at        timestamptz not null default now(),
  resolved_by       uuid,
  resolved_at       timestamptz,
  resolution_reason text,
  check (reporter_id <> reported_id),
  check ((status = 'open') = (resolved_at is null))
);
create index reports_queue_idx on public.reports (status, priority, created_at);
create index reports_reported_idx on public.reports (reported_id);

create table public.admin_users (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  role       text not null check (role in ('moderator', 'super_admin')),
  active     boolean not null default true,
  created_at timestamptz not null default now()
);

-- Audit log: each row carries a hash of the row before it, so removing or
-- editing any row breaks the chain and verify_audit_chain() reports it.
create sequence public.audit_logs_id_seq;
create table public.audit_logs (
  id          bigint primary key,
  actor_id    uuid not null,
  action      text not null,
  target_type text not null,
  target_id   text not null,
  reason      text not null check (char_length(btrim(reason)) >= 5),
  details     jsonb not null default '{}'::jsonb,
  request_id  uuid not null default gen_random_uuid(),
  created_at  timestamptz not null default now(),
  prev_hash   text,
  row_hash    text not null
);

create function public.audit_hash(
  prev text, a_actor uuid, a_action text, a_type text, a_target text,
  a_reason text, a_details jsonb, a_request uuid, a_at timestamptz)
returns text language sql immutable set search_path = '' as $$
  select encode(sha256(convert_to(concat_ws('|',
    coalesce(prev, ''), a_actor::text, a_action, a_type, a_target, a_reason,
    a_details::text, a_request::text,
    to_char(a_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US')),
    'UTF8')), 'hex');
$$;

create function public.audit_before_insert() returns trigger
language plpgsql security definer set search_path = '' as $$
declare prev text;
begin
  -- One writer at a time keeps ids and the hash chain in the same order.
  perform pg_advisory_xact_lock(7440123);
  new.id := nextval('public.audit_logs_id_seq');
  new.created_at := clock_timestamp();
  select row_hash into prev from public.audit_logs order by id desc limit 1;
  new.prev_hash := prev;
  new.row_hash := public.audit_hash(prev, new.actor_id, new.action,
    new.target_type, new.target_id, new.reason, new.details,
    new.request_id, new.created_at);
  return new;
end $$;
create trigger audit_before_insert before insert on public.audit_logs
  for each row execute function public.audit_before_insert();

create function public.audit_block_change() returns trigger
language plpgsql set search_path = '' as $$
begin
  raise exception 'audit_logs cannot be changed or deleted';
end $$;
create trigger audit_no_row_change before update or delete on public.audit_logs
  for each row execute function public.audit_block_change();
create trigger audit_no_truncate before truncate on public.audit_logs
  for each statement execute function public.audit_block_change();

-- ------------------------------------------------------------------ Access

alter table public.profiles    enable row level security;
alter table public.calls       enable row level security;
alter table public.blocks      enable row level security;
alter table public.reports     enable row level security;
alter table public.admin_users enable row level security;
alter table public.audit_logs  enable row level security;

-- A person sees only their own profile and may change only the display name.
-- Status is changed by admin functions alone.
create policy profiles_read_own on public.profiles
  for select to authenticated using (id = auth.uid());
create policy profiles_update_own on public.profiles
  for update to authenticated using (id = auth.uid()) with check (id = auth.uid());
revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (display_name) on public.profiles to authenticated;

create policy blocks_own on public.blocks
  for select to authenticated using (blocker_id = auth.uid());
revoke all on public.blocks from anon, authenticated;
grant select on public.blocks to authenticated;

-- No policy and no grant: reports, calls, admin_users and audit_logs are
-- reachable only through the functions below.
revoke all on public.reports, public.calls, public.admin_users, public.audit_logs
  from anon, authenticated;

-- ---------------------------------------------------------- Helper checks

create function public.is_admin(min_role text default 'moderator')
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.admin_users a
    where a.user_id = auth.uid()
      and a.active
      and (min_role = 'moderator' or a.role = 'super_admin')
      -- Staff must have passed multi-factor sign-in.
      and coalesce(auth.jwt() ->> 'aal', '') = 'aal2');
$$;

create function public.require_admin(min_role text default 'moderator')
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin(min_role) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
end $$;

create function public.require_reason(reason text) returns void
language plpgsql immutable set search_path = '' as $$
begin
  if reason is null or char_length(btrim(reason)) < 5 then
    raise exception 'a reason of at least 5 characters is required';
  end if;
end $$;

-- Matching looks only here. Both must be active and neither may have blocked
-- the other.
create function public.are_matchable(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select a <> b
    and (select count(*) from public.profiles p
         where p.id in (a, b) and p.status = 'active') = 2
    and not exists (
      select 1 from public.blocks k
      where (k.blocker_id = a and k.blocked_id = b)
         or (k.blocker_id = b and k.blocked_id = a));
$$;

-- Used before search, incoming calls and outgoing calls.
create function public.can_use_calls(uid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles p
                 where p.id = uid and p.status = 'active');
$$;

-- ------------------------------------------------------ People: block, report

create function public.block_user(target uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if target = auth.uid() then raise exception 'you cannot block yourself'; end if;
  insert into public.blocks (blocker_id, blocked_id) values (auth.uid(), target)
  on conflict do nothing;
end $$;

create function public.unblock_user(target uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'sign in first' using errcode = '42501'; end if;
  delete from public.blocks where blocker_id = auth.uid() and blocked_id = target;
end $$;

create function public.report_user(
  target uuid, category text,
  description text default null, call uuid default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare new_id uuid;
begin
  if auth.uid() is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if target = auth.uid() then raise exception 'you cannot report yourself'; end if;
  if not exists (select 1 from public.profiles where id = target) then
    raise exception 'no such person';
  end if;
  if call is not null and not exists (
       select 1 from public.calls c where c.id = call
         and ((c.caller_id = auth.uid() and c.callee_id = target)
           or (c.callee_id = auth.uid() and c.caller_id = target))) then
    raise exception 'that call was not between you two';
  end if;
  -- Rate limit: 10 reports an hour per person.
  if (select count(*) from public.reports r
      where r.reporter_id = auth.uid()
        and r.created_at > now() - interval '1 hour') >= 10 then
    raise exception 'too many reports, try again later' using errcode = '54000';
  end if;
  insert into public.reports
    (reporter_id, reported_id, call_id, category, description, priority)
  values (auth.uid(), target, call, category, description,
          case when category = 'self_harm' then 'urgent' else 'normal' end)
  returning id into new_id;
  return new_id;
end $$;

-- ------------------------------------------------------------ Admin: reading

create function public.admin_dashboard() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.require_admin();
  return jsonb_build_object(
    'accounts_active',     (select count(*) from public.profiles where status = 'active'),
    'accounts_restricted', (select count(*) from public.profiles where status = 'restricted'),
    'accounts_suspended',  (select count(*) from public.profiles where status = 'suspended'),
    'accounts_closed',     (select count(*) from public.profiles where status = 'closed'),
    'calls_in_progress',   (select count(*) from public.calls where ended_at is null),
    'reports_open',        (select count(*) from public.reports where status = 'open'),
    'reports_urgent',      (select count(*) from public.reports
                            where status = 'open' and priority = 'urgent'));
end $$;

create function public.admin_list_reports(
  only_status text default 'open', max_rows int default 50)
returns table (
  id uuid, category text, priority text, status text, description text,
  created_at timestamptz, reporter_id uuid, reported_id uuid,
  reported_name text, reported_status text, reports_about_them bigint)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.require_admin();
  return query
    select r.id, r.category, r.priority, r.status, r.description, r.created_at,
           r.reporter_id, r.reported_id, p.display_name, p.status,
           (select count(*) from public.reports o where o.reported_id = r.reported_id)
    from public.reports r join public.profiles p on p.id = r.reported_id
    where r.status = only_status
    order by (r.priority = 'urgent') desc, r.created_at
    limit least(greatest(max_rows, 1), 200);
end $$;

create function public.admin_find_users(q text)
returns table (id uuid, display_name text, status text,
               created_at timestamptz, report_count bigint)
language plpgsql stable security definer set search_path = '' as $$
declare as_id uuid;
begin
  perform public.require_admin();
  begin as_id := q::uuid; exception when invalid_text_representation then as_id := null; end;
  return query
    select p.id, p.display_name, p.status, p.created_at,
           (select count(*) from public.reports r where r.reported_id = p.id)
    from public.profiles p
    where p.id = as_id
       or (as_id is null and char_length(btrim(q)) >= 2
           and p.display_name ilike
               '%' || replace(replace(replace(btrim(q), '\', '\\'), '%', '\%'), '_', '\_') || '%')
    order by p.display_name
    limit 20;
end $$;

create function public.admin_audit_log(max_rows int default 100)
returns table (id bigint, created_at timestamptz, actor_id uuid, action text,
               target_type text, target_id text, reason text, details jsonb)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.require_admin('super_admin');
  return query
    select a.id, a.created_at, a.actor_id, a.action, a.target_type,
           a.target_id, a.reason, a.details
    from public.audit_logs a order by a.id desc
    limit least(greatest(max_rows, 1), 500);
end $$;

create function public.verify_audit_chain() returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare row_ record; prev text := null;
begin
  perform public.require_admin('super_admin');
  for row_ in select * from public.audit_logs order by id loop
    if row_.prev_hash is distinct from prev then return false; end if;
    if row_.row_hash <> public.audit_hash(prev, row_.actor_id, row_.action,
         row_.target_type, row_.target_id, row_.reason, row_.details,
         row_.request_id, row_.created_at) then
      return false;
    end if;
    prev := row_.row_hash;
  end loop;
  return true;
end $$;

-- ------------------------------------------------------------ Admin: acting

create function public.admin_resolve_report(
  report uuid, outcome text, reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare rep public.reports;
begin
  perform public.require_admin();
  perform public.require_reason(reason);
  if outcome not in ('actioned', 'dismissed') then
    raise exception 'outcome must be actioned or dismissed';
  end if;
  select * into rep from public.reports where id = report for update;
  if rep.id is null then raise exception 'no such report'; end if;
  if rep.status <> 'open' then raise exception 'this report is already closed'; end if;
  update public.reports
     set status = outcome, resolved_by = auth.uid(), resolved_at = now(),
         resolution_reason = reason
   where id = report;
  insert into public.audit_logs (actor_id, action, target_type, target_id, reason, details)
  values (auth.uid(), 'report_' || outcome, 'report', report::text, reason,
          jsonb_build_object('category', rep.category,
                             'reported_id', rep.reported_id));
end $$;

create function public.admin_set_user_status(
  target uuid, new_status text, reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare old_status text;
begin
  perform public.require_admin();
  perform public.require_reason(reason);
  if new_status not in ('active', 'restricted', 'suspended', 'closed') then
    raise exception 'unknown status';
  end if;
  if target = auth.uid() then raise exception 'you cannot change your own account'; end if;
  -- Closing an account, or touching another staff member, needs a super admin.
  if (new_status = 'closed' or exists (
        select 1 from public.admin_users where user_id = target))
     and not public.is_admin('super_admin') then
    raise exception 'only a super admin can do this' using errcode = '42501';
  end if;
  select status into old_status from public.profiles where id = target for update;
  if old_status is null then raise exception 'no such person'; end if;
  if old_status = 'closed' then raise exception 'closed accounts cannot be changed'; end if;
  update public.profiles set status = new_status where id = target;
  insert into public.audit_logs (actor_id, action, target_type, target_id, reason, details)
  values (auth.uid(), 'set_user_status', 'profile', target::text, reason,
          jsonb_build_object('from', old_status, 'to', new_status));
end $$;

-- Nobody but the signed-in roles may run the functions. Each one checks again
-- inside, so a missing grant is never the only protection.
revoke all on function
  public.block_user(uuid), public.unblock_user(uuid),
  public.report_user(uuid, text, text, uuid),
  public.are_matchable(uuid, uuid), public.can_use_calls(uuid),
  public.is_admin(text), public.require_admin(text), public.require_reason(text),
  public.admin_dashboard(), public.admin_list_reports(text, int),
  public.admin_find_users(text), public.admin_audit_log(int),
  public.verify_audit_chain(),
  public.admin_resolve_report(uuid, text, text),
  public.admin_set_user_status(uuid, text, text)
  from public, anon, authenticated;
grant execute on function
  public.block_user(uuid), public.unblock_user(uuid),
  public.report_user(uuid, text, text, uuid), public.is_admin(text),
  public.admin_dashboard(), public.admin_list_reports(text, int),
  public.admin_find_users(text), public.admin_audit_log(int),
  public.verify_audit_chain(),
  public.admin_resolve_report(uuid, text, text),
  public.admin_set_user_status(uuid, text, text)
  to authenticated;
-- are_matchable and can_use_calls are for the matching service (service role).
