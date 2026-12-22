-- VOXORA: getting an account back on a new phone, with a recovery code.
--
-- Accounts have no phone number or email, so a lost phone used to mean a lost
-- account and wallet. Now a person can make a code in Settings
-- (VOX-XXXX-XXXX-XXXX) and type it on a new phone.
--
--   make_recovery_code()   the app, signed in: makes a new code and returns it
--                          once. Only a hash is kept. A new code replaces the
--                          old one.
--   claim_recovery()       the Edge Function "recover-account" only: finds the
--                          account and stops the old phone's rings. The
--                          function then hands the account to the new phone
--                          and signs every other phone out.
--
-- Wrong codes are counted: 5 an hour for each asking phone, and 300 an hour in
-- all, after which every try waits. A code has 60 random bits.
--
-- Run after 0001 to 0011. It can safely be run twice. Nothing is deleted
-- except the old phone's notification address and online mark.
--
-- To undo:
--   drop function public.make_recovery_code(), public.claim_recovery(text, uuid),
--     public.recovery_hash(text);
--   drop table public.recovery_attempts, public.recovery_codes;

create table if not exists public.recovery_codes (
  user_id    uuid primary key references public.profiles (id) on delete cascade,
  code_hash  text not null unique,
  created_at timestamptz not null default now()
);

create table if not exists public.recovery_attempts (
  id     bigserial primary key,
  asker  uuid not null,
  ok     boolean not null,
  at     timestamptz not null default now()
);
create index if not exists recovery_attempts_asker_idx on public.recovery_attempts (asker, at);
create index if not exists recovery_attempts_at_idx on public.recovery_attempts (at);

alter table public.recovery_codes enable row level security;
alter table public.recovery_attempts enable row level security;
revoke all on public.recovery_codes, public.recovery_attempts from public, anon, authenticated;
revoke all on sequence public.recovery_attempts_id_seq from public, anon, authenticated;

insert into public.matching_config (key, value) values
  ('recovery_tries_per_hour', 5),
  ('recovery_failures_per_hour', 300)
  on conflict (key) do nothing;

-- Dashes, spaces and small letters do not matter, so a code typed by hand
-- still matches.
create or replace function public.recovery_hash(code text) returns text
language sql immutable set search_path = '' as $$
  select encode(extensions.digest(
    'voxora-recovery:' || regexp_replace(upper(coalesce(code, '')), '[^A-Z0-9]', '', 'g'),
    'sha256'), 'hex');
$$;

create or replace function public.make_recovery_code() returns text
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  -- No 0, 1, I or O, which are easy to mix up.
  letters constant text := '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  bytes bytea := extensions.gen_random_bytes(12);
  body text := '';
  code text;
begin
  if uid is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if not exists (select 1 from public.profiles where id = uid and status <> 'closed') then
    raise exception 'no account' using errcode = '42501';
  end if;
  for i in 0..11 loop
    body := body || substr(letters, get_byte(bytes, i) % 32 + 1, 1);
  end loop;
  code := 'VOX-' || substr(body, 1, 4) || '-' || substr(body, 5, 4) || '-' || substr(body, 9, 4);
  insert into public.recovery_codes (user_id, code_hash)
    values (uid, public.recovery_hash(code))
    on conflict (user_id) do update
      set code_hash = excluded.code_hash, created_at = now();
  return code;
end $$;

-- Returns the account's id, or null for a wrong code. Never raised for a wrong
-- code, so that the failed try is kept and counted.
create or replace function public.claim_recovery(p_code text, p_asker uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare found_id uuid;
begin
  if p_asker is null then raise exception 'sign in first' using errcode = '42501'; end if;
  if (select count(*) from public.recovery_attempts
       where asker = p_asker and not ok and at > now() - interval '1 hour')
     >= public.cfg('recovery_tries_per_hour') then
    raise exception 'too many tries, please wait an hour';
  end if;
  if (select count(*) from public.recovery_attempts
       where not ok and at > now() - interval '1 hour')
     >= public.cfg('recovery_failures_per_hour') then
    raise exception 'recovery is paused for a while, please try later';
  end if;

  select r.user_id into found_id
    from public.recovery_codes r join public.profiles p on p.id = r.user_id
   where r.code_hash = public.recovery_hash(p_code) and p.status <> 'closed';

  insert into public.recovery_attempts (asker, ok) values (p_asker, found_id is not null);
  if found_id is null or found_id = p_asker then return found_id; end if;

  -- The old phone gets no more rings and is no longer online. The Edge
  -- Function signs it out.
  delete from public.push_devices where user_id = found_id;
  delete from public.presence where user_id = found_id;
  return found_id;
end $$;

revoke all on function public.recovery_hash(text), public.make_recovery_code(),
  public.claim_recovery(text, uuid) from public, anon, authenticated;
grant execute on function public.make_recovery_code() to authenticated;
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    grant execute on function public.claim_recovery(text, uuid) to service_role;
  end if;
end $$;
