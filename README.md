# VOXORA (Flutter)

"5 Dark Glow" design-এর সব স্ক্রিন, বাংলা, हिन्दी ও English-এ।

**এখন (0.9.0, P5):** server-এর ঠিকানা দিলে account, পছন্দ, মানুষ খোঁজা ও কলের সঙ্গে এবার **কলের টাকা কাটে, শুধু টেস্টের টাকা** (নিচে "টাকা কাটা" অংশ)। কলে আসল আওয়াজ যায় (WebRTC, শুধু audio, DTLS-SRTP এনক্রিপশন)। অ্যাপ বন্ধ থাকলেও push notification-এ কল বাজতে পারে (Firebase যুক্ত করলে)। ঠিকানা না দিলে আগের মতো নমুনা তথ্যের preview চলে।
**আওয়াজ চলতে একটা TURN server লাগে** (নিচে "কলের আওয়াজ" অংশ)। না থাকলে কল জোড়া লাগে কিন্তু আওয়াজ আসে না, স্ক্রিনে "আওয়াজ জোড়া লাগছে না" লেখা দেখায়।
**এখনো নেই:** আসল টাকা। UPI, QR বা payment gateway কিছুই যুক্ত নয়, আর আইন ও payment অনুমোদনের আগে যুক্ত করা যাবে না।
**আসল ফোনে পরীক্ষা হয়নি:** স্ক্রিন বন্ধ থাকলে কল চালু রাখা (foreground service), অ্যাপ খোলা থাকলে রিং, আর Wi-Fi থেকে মোবাইল ডেটায় গেলে আবার জোড়া (ICE restart)। ২০ সেকেন্ডে না ফিরলে কল শেষ হয়।

## কলের আওয়াজ (TURN server)

দুই ফোনের মাঝে আওয়াজ পাঠাতে একটা TURN server লাগে। **ডিফল্টে "relay only"** চালু: দুজনের কেউ কারো IP ঠিকানা দেখে না, সব আওয়াজ আপনার TURN server হয়ে যায়।

1. একটা ছোট VPS-এ coturn বসান। পুরো ধাপ ও config: `docs/TURN_SETUP.md`।
2. Supabase SQL Editor-এ ঠিকানা ও secret বসান (`docs/TURN_SETUP.md`-তে লেখা আছে)। **এই secret অ্যাপ বা GitHub-এ কখনো দেবেন না।**
3. দুই ফোনে কল করুন। কল ধরার পরে স্ক্রিনে "সংযোগ হচ্ছে…" দেখাবে, কয়েক সেকেন্ডে ঘড়ি চলবে।

ঘড়ি চলে শুধু যখন **দুই ফোনেই** আওয়াজ আছে, আর সময় গোনে server (টাকা সেই সময়ের উপরেই কাটে)।

## টাকা কাটা (শুধু টেস্টের টাকা)

- দাম ₹10 / 10 মিনিট, **দুজনেরই** আলাদা করে কাটে, সেকেন্ড হিসাবে। 4:30 মিনিটে ₹4.50। ভাঙা পয়সা কাটে না।
- হিসাব করে শুধু server। অ্যাপের ঘড়ির টাকা আনুমানিক; কল শেষে স্ক্রিনে "হিসাব হচ্ছে…" দেখিয়ে server-এর আসল অঙ্ক আসে।
- টাকা কাটে শুধু যখন দুই ফোনেই আওয়াজ আছে। সংযোগ হারালে, বা কোনো ফোন ১২ সেকেন্ডের বেশি চুপ থাকলে, সেই সময়ের টাকা কাটে না।
- কল ধরলে দুজনের ₹1 করে আটকে রাখা হয়, কথা চললে একটু একটু করে বাড়ে, শেষে ফেরত গিয়ে আসল খরচ কাটে। কারো টাকা বা দিনের সীমা শেষ হলে কল দুজনেরই শেষ হয়। ওয়ালেট কখনো শূন্যের নিচে নামে না।
- যাঁর টাকা শেষ, শুধু তাঁকেই সেটা বলা হয়। অন্যজনকে বলা হয় না।
- ওয়ালেটে "₹100 যোগ করুন" চাপলে টেস্টের টাকা আসে, দিনে সর্বোচ্চ ₹200।
- দাম বদলানো, একজনের একটা কলের টাকা ফেরত, আর সব হিসাব মিলছে কি না: admin পাতার **টাকা** ও **মানুষ খুঁজুন** ট্যাবে (super admin)।

**আগের সংস্করণ থেকে এলে:** `0006` চালানোর দিনই সব ফোনে 0.9.0 APK বসান। 0.8.0 অ্যাপ নতুন server-এ চললে টাকা কাটবে, কিন্তু স্ক্রিনে "টাকা কাটে না" লেখা থাকবে।

## আসল server যুক্ত করা

1. [supabase.com](https://supabase.com)-এ project খুলে `supabase/README.md`-র ধাপ মতো `0001` থেকে `0010` পর্যন্ত migration এই ক্রমে চালান। আগে কিছু চালানো থাকলে শুধু তার পরেরগুলো চালান। `0007` ছাড়া অ্যাপ "সার্ভারে পৌঁছানো যাচ্ছে না" দেখাবে।
2. **Authentication → Sign In / Providers**-এ **Allow anonymous sign-ins** চালু করুন। **CAPTCHA এখন চালু করবেন না:** অ্যাপে CAPTCHA এখনো বসানো নেই, তাই চালু করলে নতুন account বানানো যাবে না। Closed beta-র আগে এটা বসাতে হবে।
3. Project Settings → API থেকে **Project URL** ও **anon public key** নিন। **service_role key কখনো অ্যাপে বা GitHub-এ দেবেন না।**
4. GitHub repository-র **Settings → Secrets and variables → Actions**-এ `SUPABASE_URL` ও `SUPABASE_ANON_KEY` নামে দুটো secret রাখুন। এরপর "Build APK" যে APK বানাবে সেটা আসল server-এর সঙ্গে চলবে। secret না থাকলে preview APK হবে।
5. কম্পিউটারে: `flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`

## দুই ফোনে পরীক্ষা

1. একই APK দুই ফোনে বসিয়ে দুজনে আলাদা নামে শুরু করুন।
2. ফোন **খ**-এ Home-এর উপরে **Offline** চেপে **Online** করুন।
3. ফোন **ক**-এ **মানুষ খুঁজুন** চাপুন। কয়েক সেকেন্ডে **খ**-এ কল বাজবে।

দুজনেই একসঙ্গে "মানুষ খুঁজুন" চাপলে কেউ কাউকে পাবে না; একজনকে Online থাকতে হবে। ভাষা, ভূমিকা ও মন-মেজাজের সম্মতি না মিললেও পাবে না। একবার কল কেটে দিলে বা না ধরলে ১০ মিনিট একই দুজনের মধ্যে আর বাজে না (`matching_config`-এ `pair_cooldown_seconds`)।

## অ্যাপ বন্ধ থাকলেও কল বাজানো (Firebase, ঐচ্ছিক)

Firebase শুধু notification পাঠাতে লাগে। Notification-এ নাম বা মন-মেজাজ থাকে না, শুধু "একটা কল আসছে"।

1. [Firebase console](https://console.firebase.google.com)-এ project খুলে Android app যোগ করুন, package name `com.tiston.voxora`। `google-services.json` নামান।
2. ওই ফাইলের পুরো লেখা GitHub-এ `GOOGLE_SERVICES_JSON` নামে secret রাখুন। পরের build থেকে কাজ করবে।
3. Server দিকের ধাপ `supabase/README.md`-র "Push notification" অংশে।

কম্পিউটারে: `bash tool/firebase_config.sh google-services.json` (jq লাগে)।

**সীমা:** লগইন anonymous। 0.9.10 থেকে Settings → "Recovery code" বানিয়ে রাখলে নতুন ফোনে Welcome → "I have a recovery code" দিয়ে account ফেরে (`0012` ও `recover-account` চালু হওয়ার পরে); code না থাকলে অ্যাপ মুছলে account ফেরে না। Passkey এখনো নেই। Terms-এর আসল লেখা এখনো নেই, তাই রেকর্ডে version `draft-1` যায়।

## ফোনে চালানো (কম্পিউটার ছাড়া)

1. GitHub-এ নতুন repository বানিয়ে এই ফোল্ডারের সব ফাইল দিন। লুকোনো `.github` ফোল্ডারও যেন যায়।
2. **Actions** ট্যাবে "Build APK" নিজে থেকে চলবে।
3. শেষ হলে ওই run-এর নিচে **voxora-apk** নামান, খুলে `app-release.apk` ফোনে বসান।
4. **voxora-screens** নামালে তিন ভাষায় প্রতিটা স্ক্রিনের ছবি পাবেন।

এই APK শুধু পরীক্ষার জন্য। Play Store-এ দিতে আলাদা signing key লাগবে।

## কম্পিউটারে চালানো

Flutter 3.50.2 বা তার পরের সংস্করণ লাগবে।

```
flutter create . --platforms=android,web --org com.voxora --project-name voxora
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
| `lib/data/backend.dart` | অ্যাপ server-এর সঙ্গে যে ফাঁক দিয়ে কথা বলে, আর অফলাইন preview (`DemoBackend`) |
| `lib/data/supabase_backend.dart` | আসল server (Supabase) |
| `lib/data/account_parser.dart` | server-এর উত্তর অ্যাপের ভাষায় বদলায় |
| `lib/data/matching.dart` | মানুষ খোঁজা, কল বাজা ও কলের অবস্থা: server কী বলে আর অ্যাপ কী চাইতে পারে |
| `lib/call/` | কলের আওয়াজ: `webrtc_audio.dart` আসল WebRTC, `call_session.dart` বার্তা আদান-প্রদান ও server-কে জানানো |
| `lib/data/calling.dart` | আওয়াজ জোড়ার বার্তা ও TURN-এর তথ্য, server কী বলে আর অ্যাপ কী চাইতে পারে |
| `lib/push/` | অ্যাপ বন্ধ থাকলে কল এলে ফোন জাগানো |
| `lib/data/demo_server.dart` | শুধু অফলাইন preview-র নমুনা মানুষ। আসল server থাকলে ব্যবহার হয় না |
| `lib/widgets/` | Logo, আইকন, ঢেউ, বোতাম |
| `lib/screens/` | ১৭টা স্ক্রিন |
| `test/` | টাকার হিসাব, কলের নিয়ম, ভাষা ও স্ক্রিনের পরীক্ষা |
| `supabase/` | পুরো database, push পাঠানোর function ও তাদের পরীক্ষা |
| `admin/index.html` | স্টাফের admin পাতা (MFA বাধ্যতামূলক) |
| `docs/VOXORA_MASTER.md` | মূল document |

## লেখা বদলানো

তিনটা `.arb` ফাইলেই একই নামের লেখাটা বদলান। কোনো একটায় বাদ গেলে build থেমে যাবে।

## Package ID

চূড়ান্ত: `com.tiston.voxora` (0.9.14 থেকে; আগে `com.voxora.voxora` ছিল)। Play Store-এ একবার দিলে আর বদলানো যায় না। Kotlin ফাইল `android/app/src/main/kotlin/com/tiston/voxora/`-তে, `build.yml` আর `release.yml`-এ `flutter create … --org com.tiston`।

## Play Store-এর bundle (AAB)

Actions → **Release AAB** → Run workflow। Upload key দিয়ে সই করা `app-release.aab` বানায় (artifact `voxora-aab`); Google Play App Signing পরে নিজের key দিয়ে আবার সই করে। Secrets লাগে: `UPLOAD_KEYSTORE_BASE64`, `UPLOAD_KEYSTORE_PASSWORD`, `UPLOAD_KEY_ALIAS`, `UPLOAD_KEY_PASSWORD` (সাথে আগের `SUPABASE_*`, `TURNSTILE_SITE_KEY`, `GOOGLE_SERVICES_JSON`)। `tool/release_signing.py` release build-কে upload key দিয়ে সই করায়।

## ওয়েবসাইট, Privacy Policy, Terms

`site/` ফোল্ডার, "Website" workflow দিয়ে https://akikto.github.io/VOXORA/ -তে প্রকাশ হয় (Settings → Pages → Source: GitHub Actions)। Privacy: `/privacy/`, Terms: `/terms/`। লেখা বদলালে `lib/data/backend.dart`-র `termsVersion`-ও বদলান।
