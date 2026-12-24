# VOXORA (Flutter)

নাম-পরিচয় ছাড়া ভয়েস কলের অ্যাপ। "5 Dark Glow" design, বাংলা, हिन्दी ও English-এ। প্যাকেজ `com.tiston.voxora`, TISTON Technologies।

**এখন (0.9.14+24):** আসল server (Supabase) চালু। Account, মানুষ খোঁজা, রিং, কলে আসল আওয়াজ (WebRTC, শুধু audio, DTLS-SRTP এনক্রিপশন, TURN relay দিয়ে), কলের টাকা কাটা (**শুধু টেস্টের টাকা**), block ও report, recovery code, CAPTCHA (Cloudflare Turnstile), crash report (Crashlytics, Settings-এ বন্ধ করা যায়), আর অ্যাপ বন্ধ থাকলেও push-এ কল বাজা। Play Store-এর জন্য সই করা AAB তৈরি হয়, Play Console-এ অ্যাপ খোলা হয়েছে।
**আসল ফোনে পরীক্ষিত:** দুই ফোনে মোবাইল ডেটায় কল ও দুই দিকে আওয়াজ, অ্যাপ বন্ধ থাকলে রিং, ডেটা বন্ধ করলে টাকার ঘড়ি থামা, recovery code দিয়ে অন্য ফোনে account আনা, CAPTCHA চালু অবস্থায় নতুন account।
**এখনো নেই:** আসল টাকা। UPI, QR বা payment gateway কিছুই যুক্ত নয়, আর আইন ও payment অনুমোদনের আগে যুক্ত করা যাবে না। Location বাছাই, icebreaker ও passkey নেই। Admin পাতা কোথাও চালু করা হয়নি, super admin তৈরি হয়নি।
**বাকি কাজের তালিকা ও live server-এর বিস্তারিত:** `docs/HANDOFF.md`।

## কলের আওয়াজ (TURN server)

দুই ফোনের মাঝে আওয়াজ পাঠাতে একটা TURN server লাগে। **ডিফল্টে "relay only"** চালু: দুজনের কেউ কারো IP ঠিকানা দেখে না, সব আওয়াজ TURN server হয়ে যায়।

- কলের সময় অ্যাপ Edge Function `call-servers` থেকে সেই কলের জন্য TURN password নেয়। Function নিজের secret দেখে কোন কোম্পানি ব্যবহার করবে ঠিক করে: Cloudflare (`TURN_KEY_ID`, `TURN_KEY_API_TOKEN`) থাকলে সেটা, নইলে Metered (`METERED_URL`)।
- **এখন চলছে Metered-এর বিনা খরচের ৫০০ MB প্ল্যান**, যাতে মোট মাত্র ৫–১০ ঘণ্টা কথা হয়। অচেনা মানুষকে অ্যাপ দেওয়ার আগে Cloudflare TURN বা বড় প্ল্যান লাগবে।
- নিজের coturn বসানোর পথও আছে। সব ধাপ: `docs/TURN_SETUP.md`। **TURN-এর secret অ্যাপ বা GitHub-এ কখনো দেবেন না।**

কল ধরার পরে স্ক্রিনে "সংযোগ হচ্ছে…" দেখায়, কয়েক সেকেন্ডে ঘড়ি চলে। ঘড়ি চলে শুধু যখন **দুই ফোনেই** অপর ফোনের আওয়াজের packet আসছে, আর সময় গোনে server (টাকা সেই সময়ের উপরেই কাটে)। না জুড়লে স্ক্রিনে "আওয়াজ জোড়া লাগছে না" লেখা দেখায়।

## টাকা কাটা (শুধু টেস্টের টাকা)

- দাম ₹10 / 10 মিনিট, **দুজনেরই** আলাদা করে কাটে, সেকেন্ড হিসাবে। 4:30 মিনিটে ₹4.50। ভাঙা পয়সা কাটে না।
- হিসাব করে শুধু server। অ্যাপের ঘড়ির টাকা আনুমানিক; কল শেষে স্ক্রিনে "হিসাব হচ্ছে…" দেখিয়ে server-এর আসল অঙ্ক আসে।
- টাকা কাটে শুধু যখন দুই ফোনেই আওয়াজ আছে। সংযোগ হারালে, বা কোনো ফোন ১২ সেকেন্ডের বেশি চুপ থাকলে, সেই সময়ের টাকা কাটে না। আওয়াজ হারিয়ে ২০ সেকেন্ডে না ফিরলে কল শেষ হয়।
- কলের সময় ফোন প্রতি ৫ সেকেন্ডে পাঠানো ও পাওয়া audio packet-এর সংখ্যা server-কে জানায় (০.৯.১৩)। সংযোগ বারবার কাটলে কল "unstable" হয়ে শেষ হয়, আর হিসাবে গরমিল থাকলে কলটা admin-এর "সন্দেহজনক কল" তালিকায় ওঠে।
- কল ধরলে দুজনের ₹1 করে আটকে রাখা হয়, কথা চললে একটু একটু করে বাড়ে, শেষে ফেরত গিয়ে আসল খরচ কাটে। কারো টাকা বা দিনের সীমা শেষ হলে কল দুজনেরই শেষ হয়। ওয়ালেট কখনো শূন্যের নিচে নামে না।
- যাঁর টাকা শেষ, শুধু তাঁকেই সেটা বলা হয়। অন্যজনকে বলা হয় না।
- ওয়ালেটে "₹100 যোগ করুন" চাপলে টেস্টের টাকা আসে, দিনে সর্বোচ্চ ₹200।
- দাম বদলানো, একজনের একটা কলের টাকা ফেরত, আর সব হিসাব মিলছে কি না: admin পাতার **টাকা** ও **মানুষ খুঁজুন** ট্যাবে (super admin)।

**নতুন migration চালালে:** সেদিনই সব test ফোনে সর্বশেষ APK বসান। 0.9.11 বা তার আগের APK আর চলবে না, কারণ server-এ CAPTCHA চালু আছে।

## আসল server যুক্ত করা

1. [supabase.com](https://supabase.com)-এ project খুলে `supabase/README.md`-র ধাপ মতো `0001` থেকে `0016` পর্যন্ত migration এই ক্রমে SQL Editor-এ চালান। আগে কিছু চালানো থাকলে শুধু তার পরেরগুলো চালান। `0007` ছাড়া অ্যাপ "সার্ভারে পৌঁছানো যাচ্ছে না" দেখাবে।
2. Edge Function তিনটে চালু করুন: `call-servers`, `push-incoming`, `recover-account`। ধাপ ও secret-এর নাম `supabase/README.md`-তে।
3. **Authentication → Sign In / Providers**-এ **Allow anonymous sign-ins** চালু করুন।
4. **CAPTCHA:** Cloudflare-এ Turnstile widget খুলুন। Secret key দিন Supabase-এর **Authentication → Attack Protection → CAPTCHA**-তে (Turnstile), আর site key দিন GitHub secret `TURNSTILE_SITE_KEY`-এ। Site key ছাড়া বানানো APK CAPTCHA চালু server-এ নতুন account খুলতে পারবে না।
5. Project Settings → API থেকে **Project URL** ও **anon public key** নিন। **service_role key কখনো অ্যাপে বা GitHub-এ দেবেন না।**
6. GitHub repository-র **Settings → Secrets and variables → Actions**-এ `SUPABASE_URL` ও `SUPABASE_ANON_KEY` রাখুন। secret না থাকলে "Build APK" নমুনা তথ্যের preview APK বানায়।
7. কম্পিউটারে: `flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=... --dart-define=TURNSTILE_SITE_KEY=...`

## দুই ফোনে পরীক্ষা

1. একই APK দুই ফোনে বসিয়ে দুজনে আলাদা নামে শুরু করুন।
2. ফোন **খ**-এ Home-এর উপরে **Offline** চেপে **Online** করুন।
3. ফোন **ক**-এ **মানুষ খুঁজুন** চাপুন। কয়েক সেকেন্ডে **খ**-এ কল বাজবে।

দুজনেই একসঙ্গে "মানুষ খুঁজুন" চাপলে কেউ কাউকে পাবে না; একজনকে Online থাকতে হবে। ভাষা, ভূমিকা ও মন-মেজাজের সম্মতি না মিললেও পাবে না। একবার কল কেটে দিলে বা না ধরলে ১০ মিনিট একই দুজনের মধ্যে আর বাজে না (`matching_config`-এ `pair_cooldown_seconds`)।

## অ্যাপ বন্ধ থাকলেও কল বাজানো (Firebase)

Firebase notification পাঠায় (Cloud Messaging) আর crash report রাখে (Crashlytics)। Notification-এ নাম বা মন-মেজাজ থাকে না, শুধু "একটা কল আসছে"।

1. [Firebase console](https://console.firebase.google.com)-এ project-এ Android app যোগ করুন, package name `com.tiston.voxora`। `google-services.json` নামান।
2. ওই ফাইলের পুরো লেখা GitHub-এ `GOOGLE_SERVICES_JSON` নামে secret রাখুন। **এই secret ছাড়া APK ও AAB build "Add the Firebase settings" ধাপে থেমে যায়।**
3. Server দিকের ধাপ `supabase/README.md`-র "Push notification" অংশে।

কম্পিউটারে: `bash tool/firebase_config.sh google-services.json` (jq লাগে)।

**Account:** লগইন anonymous, ফোন নম্বর বা email লাগে না। Settings → "Recovery code" বানিয়ে রাখলে নতুন ফোনে Welcome → "I have a recovery code" দিয়ে account ফেরে, আর পুরোনো ফোন নিজে থেকে sign out হয়। Code না থাকলে অ্যাপ মুছলে account ফেরে না। Passkey এখনো নেই।

## ফোনে চালানো (কম্পিউটার ছাড়া)

1. `main`-এ push করলে **Actions** ট্যাবে "Build APK" নিজে থেকে চলে।
2. শেষ হলে ওই run-এর নিচে **voxora-apk** নামান, খুলে `app-release.apk` ফোনে বসান।
3. **voxora-screens** নামালে তিন ভাষায় প্রতিটা স্ক্রিনের ছবি পাবেন।

এই APK শুধু পরীক্ষার জন্য, একটা test key দিয়ে সই করা (`TEST_KEYSTORE_BASE64`), তাই নতুন APK পুরোনোটার উপরে বসে। Play Store-এর জন্য নিচের "Play Store-এর bundle" দেখুন।

## কম্পিউটারে চালানো

Flutter 3.50.2 বা তার পরের সংস্করণ লাগবে (GitHub Actions stable চ্যানেলের সর্বশেষটা নেয়, সঙ্গে Java 21)।

```
flutter create . --platforms=android,web --org com.tiston --project-name voxora
flutter pub get
flutter test
flutter run
```

প্রথম লাইনটা একবারই লাগে। এটা Android-এর সাধারণ ফাইল যোগ করে, আগের ফাইল বদলায় না।

## কোথায় কী আছে

| জায়গা | কাজ |
|---|---|
| `lib/theme.dart` | সব রং ও লেখার ধরন |
| `lib/l10n/app_bn.arb`, `app_hi.arb`, `app_en.arb` | অ্যাপের সব লেখা, তিন ভাষায় |
| `lib/models.dart` | Mood, ভূমিকা, পরামর্শের বিষয় ও অন্য তথ্যের কাঠামো |
| `lib/state/app_state.dart` | অ্যাপ কখন কোন স্ক্রিনে যাবে |
| `lib/data/backend.dart` | অ্যাপ server-এর সঙ্গে যে ফাঁক দিয়ে কথা বলে, অফলাইন preview (`DemoBackend`), আর `termsVersion` |
| `lib/data/supabase_backend.dart` | আসল server (Supabase) |
| `lib/data/account_parser.dart` | server-এর উত্তর অ্যাপের ভাষায় বদলায় |
| `lib/data/matching.dart` | মানুষ খোঁজা, কল বাজা ও কলের অবস্থা: server কী বলে আর অ্যাপ কী চাইতে পারে |
| `lib/call/` | কলের আওয়াজ: `webrtc_audio.dart` আসল WebRTC, `call_session.dart` বার্তা আদান-প্রদান, server-কে জানানো ও packet-এর হিসাব |
| `lib/data/calling.dart` | আওয়াজ জোড়ার বার্তা ও TURN-এর তথ্য, server কী বলে আর অ্যাপ কী চাইতে পারে |
| `lib/push/` | অ্যাপ বন্ধ থাকলে কল এলে ফোন জাগানো |
| `lib/crash/` | Crash report (Crashlytics) |
| `lib/widgets/turnstile_check.dart` | CAPTCHA (Turnstile) দেখানোর পাতা |
| `lib/data/demo_server.dart` | শুধু অফলাইন preview-র নমুনা মানুষ। আসল server থাকলে ব্যবহার হয় না |
| `lib/widgets/` | Logo, আইকন, ঢেউ, বোতাম |
| `lib/screens/` | সব স্ক্রিন |
| `android/app/src/main/kotlin/com/tiston/voxora/` | কল চলার সময়ের foreground service, আওয়াজের পথ (`SoundRoute.kt`), রিং |
| `test/` | টাকার হিসাব, কলের নিয়ম, ভাষা ও স্ক্রিনের পরীক্ষা |
| `supabase/` | পুরো database (migration `0001`–`0016`), Edge Function ও তাদের পরীক্ষা |
| `admin/index.html` | স্টাফের admin পাতা (MFA বাধ্যতামূলক), এখনো কোথাও চালু নয় |
| `site/` | ওয়েবসাইট, Privacy Policy, Terms, Delete account |
| `tool/` | Firebase settings বসানো আর release সই করার script |
| `.github/workflows/` | Build APK, Database tests, Website, Release AAB |
| `docs/HANDOFF.md` | Live server-এর অবস্থা, কী পরীক্ষিত, বাকি কাজ |
| `docs/VOXORA_MASTER.md` | মূল document |

## লেখা বদলানো

তিনটা `.arb` ফাইলেই একই নামের লেখাটা বদলান। কোনো একটায় বাদ গেলে build থেমে যাবে।

## Package ID

চূড়ান্ত: `com.tiston.voxora` (0.9.14 থেকে; আগে `com.voxora.voxora` ছিল)। Play Store-এ একবার দিলে আর বদলানো যায় না। Kotlin ফাইল `android/app/src/main/kotlin/com/tiston/voxora/`-তে, `build.yml` আর `release.yml`-এ `flutter create … --org com.tiston`।

## Play Store-এর bundle (AAB)

Actions → **Release AAB** → Run workflow। Upload key দিয়ে সই করা `app-release.aab` বানায় (artifact `voxora-aab`); Google Play App Signing পরে নিজের key দিয়ে আবার সই করে। Secrets লাগে: `UPLOAD_KEYSTORE_BASE64`, `UPLOAD_KEYSTORE_PASSWORD`, `UPLOAD_KEY_ALIAS`, `UPLOAD_KEY_PASSWORD` (সাথে আগের `SUPABASE_*`, `TURNSTILE_SITE_KEY`, `GOOGLE_SERVICES_JSON`)। `tool/release_signing.py` release build-কে upload key দিয়ে সই করায়। Upload key-এর ফাইল শুধু মালিকের কাছে (Drive) আর GitHub secrets-এ, repo-তে কখনো নয়।

**আপডেট দিতে:** `pubspec.yaml`-এ ভার্সন বাড়ান (`+`-এর পরের সংখ্যা প্রতিবার আগের চেয়ে বড়), নতুন migration থাকলে আগে চালান, তারপর Release AAB চালিয়ে Play Console-এ নতুন release-এ upload করুন।

## ওয়েবসাইট, Privacy Policy, Terms

`site/` ফোল্ডার, "Website" workflow দিয়ে https://akikto.github.io/VOXORA/ -তে প্রকাশ হয় (Settings → Pages → Source: GitHub Actions)। Privacy: `/privacy/`, Terms: `/terms/`, account মোছা: `/delete-account/`। এখনকার version `2026-12-23`, লেখা শুধু English-এ, আইনজীবী দেখেননি। লেখা বদলালে `lib/data/backend.dart`-র `termsVersion`-ও বদলান।
