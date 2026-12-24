# VOXORA: handoff notes (state on 2026-12-22)

Read this first if you are an AI agent or developer continuing the work.
Longer history and decisions are in `docs/VOXORA_MASTER.md` (Bengali).

## Working with the owner

- The owner talks in **Bengali**. Answer in Bengali.
- All code, comments and names in **English**. All app UI text in **English**
  too (the app also ships bn/hi translations through gen-l10n; keep them in step).
- Ask before: new Android permissions, paid services, destructive database
  changes, major architecture changes, anything that affects existing users,
  and before every push to `main` (a push starts an APK build).
- Never put secrets (Supabase service keys, database password, TURN keys,
  signing keys) in the repository, in files you send, or in chat.

## What VOXORA is

An anonymous voice-calling app: you pick a mood, the server matches you with
someone free, the phone rings, you talk. Nobody sees a phone number. Calls are
billed per minute from a wallet (test money only so far).

| Part | Where | Notes |
|---|---|---|
| App | `lib/` (Flutter / Dart 3), `android/` (Kotlin) | Riverpod, one `AppState` ChangeNotifier, `flutter_webrtc` for sound |
| Server | Supabase project `qkhchievzteravdjncpe` | Anonymous sign-in, RLS, SECURITY DEFINER RPCs, app polls `sync_matching()` every 2–3 s |
| Database | `supabase/migrations/0001`–`0016` | **All sixteen are applied on the live project** (`0016` checked 2026-12-23) |
| Relay password | Edge Function `supabase/functions/call-servers` | **Deployed**, "Verify JWT with legacy secret" OFF |
| Push | Edge Function `supabase/functions/push-incoming` | **Deployed and working** (2026-12-22) |
| Recovery | Edge Function `supabase/functions/recover-account` | **Deployed** (2026-12-23), "Verify JWT with legacy secret" OFF. Live copy is version 1 with line 83 changed to `const locked = { ok: true, status: 0 };` (same behaviour as the repo file; redeploy the repo file when convenient) |
| Admin page | `admin/index.html` | Static page, not hosted yet, no super admin created |
| Builds | `.github/workflows/build.yml`, `database.yml` | Repo `akikto/VOXORA` (public). Analyze, tests, screenshots, APK |

Version in `pubspec.yaml`: **0.9.15+25**.

## Live settings (Supabase)

- `call_config`: `relay_provider = 'cloudflare'` (means "get passwords from
  `call-servers`"; the function itself picks the company from its secrets),
  `relay_only = 'true'`, `stun_urls = 'stun:stun.l.google.com:19302'`.
- Edge Function secret `METERED_URL` is set (Metered "Global 500 MB" free
  trial plan, no card). Cloudflare secrets `TURN_KEY_ID` / `TURN_KEY_API_TOKEN`
  are not set; when set, Cloudflare wins.
- `METERED_URL` was replaced on 2026-12-22 and now uses the Metered
  credential labelled `voxora-3`. A call worked afterwards.
- Firebase project `voxora-a6c68` (Spark plan), Android apps
  `com.voxora.voxora` (old test builds) and `com.tiston.voxora` (from 0.9.14;
  must be added and `GOOGLE_SERVICES_JSON` replaced, see below).
- Edge Function secret `FCM_SERVICE_ACCOUNT` is set.
- Database Webhook `push-incoming`: `public.push_outbox`, Insert, calls the
  `push-incoming` function with the service key header.
- GitHub secrets: `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `TEST_KEYSTORE_BASE64`
  (one test signing key, so new APKs install over old ones),
  `GOOGLE_SERVICES_JSON`.

To go back to the old same-Wi-Fi test mode:

```sql
update public.call_config set value = '' where key = 'relay_provider';
update public.call_config set value = 'false' where key = 'relay_only';
```

## Proved on real phones (2026-12-21)

Two phones, both on mobile data: matching, ringing, answering, clock and
**two-way sound through the TURN relay** work. Billing counts connected time.

## Proved on real phones (2026-12-22)

- Mobile data off during a call stops the clock; data on resumes it.
- A closed app rings: the push notification arrives with the ringtone, tapping
  it opens the app, the call can be answered and sound goes both ways.

## Proved on real phones (2026-12-22, evening, 0.9.9)

- Only the Metered credential `voxora-3` is left; a call through it had
  two-way sound.
- "End and block" during a call ended it on both phones; both were charged the
  same ₹0.06 for 4 connected seconds (rate ₹10 per 10 minutes, rounded down).

## Proved on real phones (2026-12-23, 0.9.10)

- Recovery code: a code made on phone A, typed on phone B after "Clear
  data", brought back the same account (name and money).
- 0.9.11: after the recovery, phone A went to Welcome by itself with "This
  account was moved to another phone, so this phone was signed out."
- The time with mobile data off is left out of the charge: the call screen's
  clock went back to the server's count after data returned, and History
  showed 1 min 2 sec = ₹1.03 and 22 sec = ₹0.36 (₹1 a minute, rounded down).
- 0.9.12 CAPTCHA (2026-12-23): Turnstile ran in the Android WebView with the
  akikto.github.io base URL (a "Verify you are human" box, then a token).
  CAPTCHA protection is ON in Supabase (Turnstile secret set). With it on, a
  new account and a recovery both worked on phones. `recover-account` live
  copy = repo file (signs in with the service key).

## Not confirmed yet

- 0.9.12: a crash report reaching the Firebase console (no crash yet).
  From 0.9.15: Settings → long press on "Send crash reports" → "Send a test
  crash report" sends one non-fatal report; it should show in Firebase
  Crashlytics within minutes.

## Open work, in order

1. **Bluetooth bug: fixed in 0.9.6, works on the owner's phones.** With a
   Bluetooth device connected, no sound was heard even with Speaker on.
   Cause: `flutter_webrtc`'s `AudioSwitchManager` always puts
   `BluetoothHeadset` first, and the app never asked for `BLUETOOTH_CONNECT`.
   Now (0.9.7): the app asks for the microphone and Bluetooth together, once,
   on the home screen before any call (asked during a call, a second question
   can be dropped by Android); the sound button goes Bluetooth → headphones → ear → speaker and
   shows where the sound is; "speaker" and "ear" are also forced through
   Android itself (`SoundRoute.kt`, `setCommunicationDevice`), so they work
   without the permission. Test: earbuds connected, call, tap the button.
2. **Firebase push: done on 2026-12-22.** See "Live settings" above.
3. **No charge when connected without sound: done in 0.9.8.** A phone says
   "connected" only while sound packets from the other phone arrive
   (`lib/call/sound_watch.dart`, WebRTC `getStats`); 3 s without packets
   means "reconnecting", which stops the server's clock. Sound that arrives
   but goes to earbuds nobody wears cannot be detected.
4. **Before strangers use the app:** move to Cloudflare TURN (needs a card;
   1,000 GB/month free) or a larger plan; all Metered calls share one password
   and 500 MB is only about 5–10 hours of talk. The two Metered dashboards
   disagree on what happens past 500 MB (calls stop, or the $21 balance is
   charged). Keep `relay_only = 'true'`.
5. From the audit (`docs/VOXORA_MASTER.md`): account recovery (done, 0.9.10),
   crash reporting and CAPTCHA (done, 0.9.12), old match history (done, 0013), billed time vs. the phones'
   audio (done, 0.9.13/0014; TURN byte check comes with Cloudflare), release
   signing and AAB for Play Store, final Terms and Privacy, real 18+ check and
   payment approval.

## 0.9.15: test crash report and a Hindi fix

- Hidden test report: a long press on the "Send crash reports" row in
  Settings shows "Send a test crash report". It records one non-fatal error
  (`StateError('VOXORA test crash report')`) and sends it at once; nothing
  is sent while reports are off. A normal tap still only flips the switch.
- Hindi: the other person's cost read "{name}, खर्च"; now "{name} का खर्च".
  Bengali keeps "{name}, খরচ" on purpose (names are never inflected).

## 0.9.14: Play Store preparation

- Package name is now **`com.tiston.voxora`** (owner's choice, final once on
  Play). Kotlin moved to `kotlin/com/tiston/voxora`; `flutter create --org
  com.tiston`; `tool/firebase_config.sh` defaults to the new package. Test
  phones get a second app: move the account with a recovery code, then
  uninstall the old `com.voxora.voxora` app.
- Firebase: add Android app `com.tiston.voxora` to project `voxora-a6c68`,
  download `google-services.json` again (it then holds both apps) and replace
  the `GOOGLE_SERVICES_JSON` secret. Without it the APK build stops at "Add the
  Firebase settings" with a message saying so.
- Release signing: `.github/workflows/release.yml` (run by hand) builds a
  signed `app-release.aab` with the upload key from the `UPLOAD_*` secrets
  (`tool/release_signing.py` patches the generated build.gradle.kts). The
  owner makes the upload key on their own computer; it is never in the repo
  or the chat. Play App Signing holds the app signing key.
- Terms and Privacy: `site/` published by `.github/workflows/pages.yml` to
  https://akikto.github.io/VOXORA/ (`/privacy/`, `/terms/`), version
  2026-12-23. The app links them from setup and Settings; `termsVersion` =
  `2026-12-23`. Written for the data the app really keeps (checked against the
  migrations); not reviewed by a lawyer. Grievance Officer is named by role
  only.
- 18+: self-declaration stays (owner's choice), plus the new report reason
  "Seems to be under 18" (`underage`, always urgent, migration 0015).
- 0015 also makes `delete_my_account()` remove the push token, recovery code
  and finished searches, as the Privacy Policy says.
- Done on 2026-12-23: Firebase app `com.tiston.voxora` added and
  `GOOGLE_SERVICES_JSON` replaced (APK build #26 green); GitHub Pages source
  = GitHub Actions, site live at https://akikto.github.io/VOXORA/; 0015
  applied; the four `UPLOAD_*` secrets set; first Release AAB run
  51284015795 succeeded (app-release.aab, 75 MB, 261 tests).
- Upload key certificate (owner keeps `voxora-upload.jks` and its password in
  their Drive; never in the repo): `CN=Akik, OU=VOXORA, O=TISTON Technologies,
  L=Kolkata, ST=West Bengal, C=IN`, valid to 2054-05-10,
  SHA-1 `41:16:E1:52:EF:AC:94:BA:0C:8A:7E:85:71:5A:85:6D:3A:20:AC:B7`,
  SHA-256 `A4:5A:61:40:D1:85:16:84:19:63:84:EF:56:0D:A3:D4:CF:F0:01:04:8E:01:24:95:8A:85:BE:A4:94:1D:70:03`.
- Delete-account page for Play's "Delete account URL":
  https://akikto.github.io/VOXORA/delete-account/ (in-app steps, or email with
  nickname + recovery code or call times). Staff handle such a request with
  the people tab's "অ্যাকাউন্ট ও তথ্য মুছুন" button (super admin):
  `admin_delete_account(target, reason)` from migration 0016 does the same as
  the person's own delete (shared `erase_account()`), ends a running call,
  refuses staff accounts, and writes `delete_account` to the audit log.
- Next: Play Console app, internal testing with the AAB, Data safety form,
  content rating, target audience 18+.

## 0.9.13 and migration 0014: billed time checked against the phones' audio

Risk: the clock runs only while both phones say "connected", so a changed app
could say "no sound" most of the time and pay for little.
- Flap limit: every stop of a running clock adds to `calls.media_flaps`; more
  than `flap_free` (8) + `flap_per_minute` (1) × minutes since first sound
  ends the call with `end_reason = 'unstable'` and a `call_flags` row.
- Cross-check: the app sends its audio packet counts every 5 s
  (`report_audio(call, sent, received)`, from WebRTC getStats). Seconds in
  which a phone keeps receiving voice (≥ `audio_packets_per_second`, 10)
  while either phone says there is no sound go to
  `calls.heard_unbilled_seconds`; past `flag_heard_seconds` (30) the call is
  put on `call_flags` with the phone that claimed silence. Honest one-way
  sound ends within 20 s, so it stays under.
- Nothing is charged or refunded automatically. Super admins see the list on
  the admin page's money tab (`admin_flagged_calls`), with how often the same
  person was flagged.
- Limit: two changed apps together can still hide a call. Next step with
  Cloudflare TURN: per-call credentials with `customIdentifier` = call id and
  the GraphQL `callsTurnUsageAdaptiveGroups` bytes per call, compared with
  billed seconds.
- Order: run 0014 first, then install 0.9.13. Older apps keep working (they
  just send no counts); 0.9.13 against a database without 0014 stops asking
  after the first refusal.
- Proved 2026-12-23: 0014 applied live; a 0.9.13 call of about a minute
  stored caller rx/tx 3301/3446 and callee rx/tx 3251/3174, media_flaps 0,
  heard_unbilled_seconds 0 (not flagged).

## Migration 0013: old matching rows are deleted

`tidy_old_rows()` runs at most once an hour from `sweep_matching()` and
deletes finished searches (`match_requests` not searching/ringing) older than
`match_keep_days` (7), at most `tidy_batch` (5000) per run; their
`match_attempts` and `push_outbox` rows go by cascade. It also deletes
`recovery_attempts` and leftover `call_signals` older than a day. Calls,
money, reports, blocks and audit logs are kept. Database test
`96_tidy_test.sql`. Needs no app change. Applied live on 2026-12-23; the
next app poll set `matching_state.last_tidy`, so it runs from the app's sweep
(safeupdate included).

## 0.9.12: CAPTCHA (Cloudflare Turnstile) and crash reports (Crashlytics)

CAPTCHA:
- With `TURNSTILE_SITE_KEY` (GitHub secret, public value) the app opens a
  small Turnstile window (`lib/widgets/turnstile_check.dart`, webview_flutter)
  before every new anonymous sign-in: "Get started" and "I have a recovery
  code". The page is loaded with base URL `https://akikto.github.io/`
  (`TURNSTILE_HOST`), so that hostname must be in the widget's hostname list.
  Nothing is hosted there.
- The token goes to `signInAnonymously(captchaToken:)`. Supabase checks it
  once CAPTCHA protection is on (Authentication → Attack Protection).
- `recover-account` now signs in with the service key, which Supabase Auth
  exempts from CAPTCHA (`verifyCaptcha` skips admin credentials). The live
  copy needs this one-line change before CAPTCHA is turned on.
- Order: install 0.9.12 (built with the site key) on every phone first, then
  turn CAPTCHA on. Older builds cannot make accounts or recover once it is on.
  Done on 2026-12-23: GitHub secret `TURNSTILE_SITE_KEY` set, CAPTCHA on.

Crash reports:
- `firebase_crashlytics` through the existing Firebase project. No Gradle
  plugin: `tool/firebase_config.sh` writes the build id Crashlytics needs.
- Settings → "Send crash reports" (on by default) calls
  `setCrashlyticsCollectionEnabled`. Reports hold the device, Android version
  and stack trace; the app adds nothing about people. Mention this in the
  final Privacy text.

## 0.9.11: the old phone says the account moved

When Supabase ends a phone's sign-in without the app asking (the recovery
code was used elsewhere), `SupabaseBackend.signInLost` fires and the app goes
to Welcome with "This account was moved to another phone…" instead of
showing "The server could not do that". Nothing is closed on the server.
Deleting the account signs out on purpose and does not count.

## 0.9.10: recovery code

Settings → "Recovery code" makes a code like `VOX-7K3M-Q9PD-2XRT` and shows
it once (`make_recovery_code()`; only a sha256 hash is stored in
`recovery_codes`). A new code replaces the old one. Welcome screen → "I have a
recovery code" signs in anonymously and calls the `recover-account` Edge
Function, which:

1. calls `claim_recovery(code, asker)` with the service key (counts wrong
   codes in `recovery_attempts`: 5 an hour per asking sign-in, 300 an hour in
   all; stops the old phone's rings and online mark);
2. gives the account a hidden address `<uid>@users.voxora.invalid` and a
   new random password (Supabase ends every older sign-in when the password
   changes, which signs the old phone out), then signs in with it. Nothing
   may change the account after this: on 2026-12-23 a second password change
   ended the new phone's sign-in too ("could not be moved"; logout answered
   403), fixed the same day;
3. calls `/auth/v1/logout?scope=others` as an extra; its failure is ignored;
4. returns the refresh token; the app calls `auth.setSession` and loads the
   same account (same uid, so name, wallet, history and blocks come along).

To go live: run `0012_recovery_codes.sql`, deploy `recover-account` with
"Verify JWT with legacy secret" OFF, and keep the Email sign-in method on in
Authentication (no email is ever sent). All three are done and it works on
phones (2026-12-23). Known limits:
the old phone's current sign-in keeps working until it expires (up to about an
hour); the account stops being "anonymous" in Supabase's list after recovery;
someone flooding wrong codes can pause recovery for everyone for an hour; the
code keeps working after use until a new one is made.

## 0.9.9: a block ends the call

`0011_block_ends_call.sql` (server) and `toggleBlock` (app). Database tests
pass, the APK built, and it works on phones (see above).

## Running the checks

- App: `flutter analyze`, `flutter test` (run in GitHub Actions).
- Database: `bash supabase/tests/run.sh` against a local PostgreSQL 16
  (about 570 checks). Supabase loads `safeupdate` for app requests: every
  UPDATE/DELETE needs a WHERE, even inside functions (see test 97).
- Edge Functions:
  `node --experimental-strip-types --test supabase/functions/push-incoming/core.test.ts supabase/functions/call-servers/index.test.ts supabase/functions/recover-account/index.test.ts`

New migrations go in `supabase/migrations` as `0017_…`, must be safe to run
twice, must not delete data, and carry undo steps at the top. The owner runs
them by hand in the Supabase SQL Editor.
