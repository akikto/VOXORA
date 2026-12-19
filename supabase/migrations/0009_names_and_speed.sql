-- VOXORA: safer nicknames, and a search that stays fast.
--
--   * A nickname cannot hold a phone number. "Nobody sees your number" is a
--     promise of the app (docs/VOXORA_MASTER.md, 04.1), and a number typed as
--     a name broke it.
--   * A nickname must have something to see in it, and cannot pretend to be
--     VOXORA itself.
--   * Names are changed only through update_profile(). The app never wrote to
--     the table directly, but a closed account still could.
--   * Finding someone counts their recent calls. Without an index that read
--     every call ever made, for each free person, while all matching waited.
--
-- Names that are already saved stay as they are until they are changed.
-- Run after 0001 to 0008. It deletes nothing and can safely be run twice.
--
-- To undo:
--   drop trigger profiles_check_name on public.profiles;
--   drop function public.profiles_check_name(), public.clean_name(text);
--   drop index public.calls_caller_time_idx, public.calls_callee_time_idx,
--     public.reports_reporter_idx;
--   grant update (display_name) on public.profiles to authenticated;
--   create policy profiles_update_own on public.profiles for update
--     to authenticated using (id = auth.uid()) with check (id = auth.uid());

-- ------------------------------------------------------------------- Names

-- Takes out characters that cannot be seen or that turn the text around. The
-- two joiners (200C and 200D) stay, since Bangla and Hindi need them.
create or replace function public.clean_name(raw text) returns text
language sql immutable set search_path = '' as $$
  select btrim(regexp_replace(coalesce(raw, ''),
    '[\u0001-\u001F\u007F-\u009F\u00AD\u115F\u1160\u200B\u200E\u200F\u2028-\u202E\u2060-\u206F\u2800\u3164\uFE00-\uFE0E\uFEFF\uFFA0]',
    '', 'g'));
$$;

create or replace function public.profiles_check_name() returns trigger
language plpgsql security definer set search_path = '' as $$
declare bare text;
begin
  new.display_name := public.clean_name(new.display_name);
  bare := regexp_replace(new.display_name, '[\s\u200C\u200D]', '', 'g');
  if bare = '' then
    raise exception 'the nickname must be 1 to 40 characters' using errcode = '22023';
  end if;
  -- Five digits leave room for a year. Bangla, Hindi and Arabic digits count.
  if char_length(regexp_replace(bare, '[^0-9০-৯०-९٠-٩۰-۹０-９]', '', 'g')) > 5 then
    raise exception 'the nickname cannot hold a phone number' using errcode = '22023';
  end if;
  if bare ilike '%voxora%' then
    raise exception 'that nickname is not allowed' using errcode = '22023';
  end if;
  return new;
end $$;

drop trigger if exists profiles_check_name on public.profiles;
create trigger profiles_check_name before insert or update of display_name on public.profiles
  for each row execute function public.profiles_check_name();

revoke all on function public.clean_name(text), public.profiles_check_name()
  from public, anon, authenticated;

drop policy if exists profiles_update_own on public.profiles;
revoke update on public.profiles from anon, authenticated;
revoke update (display_name) on public.profiles from anon, authenticated;

-- ------------------------------------------------------------------- Speed

create index if not exists calls_caller_time_idx on public.calls (caller_id, started_at desc);
create index if not exists calls_callee_time_idx on public.calls (callee_id, started_at desc);
-- The limit of ten reports an hour is counted on every report.
create index if not exists reports_reporter_idx on public.reports (reporter_id, created_at);
