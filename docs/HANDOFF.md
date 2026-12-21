# VOXORA: handoff notes (state on 2026-12-21)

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
| Database | `supabase/migrations/0001`–`0010` | **All ten are applied on the live project** |
| Relay password | Edge Function `supabase/functions/call-servers` | **Deployed**, "Verify JWT with legacy secret" OFF |
| Push | Edge Function `supabase/functions/push-incoming` | Written and tested, **not set up** (no Firebase project yet) |
| Admin page | `admin/index.html` | Static page, not hosted yet, no super admin created |
| Builds | `.github/workflows/build.yml`, `database.yml` | Repo `akikto/VOXORA` (public). Analyze, tests, screenshots, APK |

Version in `pubspec.yaml`: **0.9.8+18**.

## Live settings (Supabase)

- `call_config`: `relay_provider = 'cloudflare'` (means "get passwords from
  `call-servers`"; the function itself picks the company from its secrets),
  `relay_only = 'true'`, `stun_urls = 'stun:stun.l.google.com:19302'`.
- Edge Function secret `METERED_URL` is set (Metered "Global 500 MB" free
  trial plan, no card). Cloudflare secrets `TURN_KEY_ID` / `TURN_KEY_API_TOKEN`
  are not set; when set, Cloudflare wins.
- GitHub secrets: `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `TEST_KEYSTORE_BASE64`
  (one test signing key, so new APKs install over old ones).

To go back to the old same-Wi-Fi test mode:

```sql
update public.call_config set value = '' where key = 'relay_provider';
update public.call_config set value = 'false' where key = 'relay_only';
```

## Proved on real phones (2026-12-21)

Two phones, both on mobile data: matching, ringing, answering, clock and
**two-way sound through the TURN relay** work. Billing counts connected time.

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
2. **Firebase push**, so a closed app still rings (`push-incoming`, `lib/push/`).
   The code is complete; only the owner's setup is missing (Firebase project,
   `GOOGLE_SERVICES_JSON` GitHub secret, `FCM_SERVICE_ACCOUNT` Supabase secret,
   deploy `push-incoming`, a Database Webhook on `push_outbox` insert). Steps
   are in `README.md` and `supabase/README.md`.
3. **No charge when connected without sound: done in 0.9.8.** A phone says
   "connected" only while sound packets from the other phone arrive
   (`lib/call/sound_watch.dart`, WebRTC `getStats`); 3 s without packets
   means "reconnecting", which stops the server's clock. Sound that arrives
   but goes to earbuds nobody wears cannot be detected.
4. **Before strangers use the app:** replace the Metered key (it was shown in
   chat) or move to Cloudflare TURN (needs a card; 1,000 GB/month free);
   500 MB is only about 5–10 hours of talk. Keep `relay_only = 'true'`.
5. From the audit (`docs/VOXORA_MASTER.md`): account recovery, crash
   reporting, blocking during a call should end it, old match history is never
   deleted, billed time trusts the phone's own report (check against TURN logs
   before real money), CAPTCHA, release signing and AAB for Play Store, final
   Terms and Privacy, real 18+ check and payment approval.

## Running the checks

- App: `flutter analyze`, `flutter test` (233 tests, run in GitHub Actions).
- Database: `bash supabase/tests/run.sh` against a local PostgreSQL 16
  (about 545 checks). Supabase loads `safeupdate` for app requests: every
  UPDATE/DELETE needs a WHERE, even inside functions (see test 97).
- Edge Functions:
  `node --experimental-strip-types --test supabase/functions/push-incoming/core.test.ts supabase/functions/call-servers/index.test.ts`

New migrations go in `supabase/migrations` as `0011_…`, must be safe to run
twice, must not delete data, and carry undo steps at the top. The owner runs
them by hand in the Supabase SQL Editor.
