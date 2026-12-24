# VOXORA database

ষোলোটা migration, **এই ক্রমে** চালাতে হবে। আসল project-এ সবকটা চালানো আছে (`0016`, ২০২৬-১২-২৩)।

1. `migrations/0001_safety_and_admin.sql`: block, report, admin staff, অপরিবর্তনীয় audit log এবং admin-এর সব কাজের function।
2. `migrations/0002_matching_and_presence.sql`: Online/Idle/Searching/Ringing/Busy অবস্থা, search request, matching, Smart Matching, Continuous Search।
3. `migrations/0003_accounts_and_wallet.sql` (P2): ফোন ছাড়া profile তৈরি, 18+ ও terms-এর রেকর্ড, test credit-সহ wallet ও অপরিবর্তনীয় ledger, কলের ইতিহাস, favourite, account মোছা।
4. `migrations/0004_live_matching.sql` (P3): অ্যাপ যা সরাসরি ব্যবহার করে। এক ডাকে সব খবর (`sync_matching`), আসল balance ও দৈনিক সীমা দেখা, favourite-কে কল, push, হারানো কল বন্ধ করা।
5. `migrations/0005_voice_calls.sql` (P4): কলের আওয়াজ জোড়া ও সংযুক্ত সময় গোনা।
6. `migrations/0006_billing.sql` (P5): দাম, টাকা আটকে রাখা, কাটা, টেস্টের টাকা, ফেরত।
7. `migrations/0007_supabase_where_rule.sql`: আসল Supabase-এ poll আটকে যাওয়ার সংশোধন। **নিয়ম:** কোনো function-এ `WHERE` ছাড়া `UPDATE` বা `DELETE` লেখা যাবে না, অ্যাপ থেকে চালালে Supabase আটকে দেয়। `97_supabase_rules_test.sql` এটা ধরে।
8. `migrations/0008_reconnecting.sql`: লম্বা কলে বারবার আবার জোড়ার জন্য বেশি signal-এর অনুমতি।
9. `migrations/0009_names_and_speed.sql`: ডাকনামে ফোন নম্বর বা অদৃশ্য লেখা বন্ধ, আর অনেক পুরোনো কল জমলেও search দ্রুত রাখার index। কিছু মোছে না; ফেরানোর নিয়ম file-এর ওপরে লেখা আছে।
10. `migrations/0010_managed_relay.sql`: কোম্পানির TURN (Edge Function `call-servers`, এখন Metered, পরে Cloudflare) ব্যবহারের ব্যবস্থা।
11. `migrations/0011_block_ends_call.sql`: কলের মধ্যে block করলে কল দুজনেরই শেষ হয়।
12. `migrations/0012_recovery_codes.sql`: recovery code (Edge Function `recover-account`-এর সঙ্গে)।
13. `migrations/0013_tidy_old_rows.sql`: পুরোনো match-এর সারি ৭ দিনে, recovery চেষ্টা ও কলের signal ১ দিনে মুছে যায়।
14. `migrations/0014_audio_check.sql`: বারবার সংযোগ কাটলে কল 'unstable' হয়ে শেষ, ফোনের audio packet-এর হিসাব, সন্দেহজনক কলের তালিকা।
15. `migrations/0015_adults_and_deletion.sql`: "Seems to be under 18" report (জরুরি), account মোছায় আরও তথ্য মোছা।
16. `migrations/0016_admin_delete_account.sql`: super admin কারো account ও তথ্য মুছতে পারেন, কারণ লিখে।

## Supabase-এ বসানো

1. Supabase project খুলে **SQL Editor**-এ `0001` থেকে `0016` এক এক করে, এই ক্রমেই, পুরো লেখা বসিয়ে **Run** দিন।
2. **Authentication → MFA**-তে TOTP চালু করুন।
3. প্রথম super admin বানাতে SQL Editor-এ চালান (নিজের auth user-এর id দিন):

```sql
insert into public.admin_users (user_id, role)
values ('YOUR-AUTH-USER-ID', 'super_admin');
```

`admin_users` টেবিল app থেকে বন্ধ, তাই স্টাফ যোগ করা যায় শুধু এভাবে।

## Admin পাতা

`admin/index.html` যেকোনো static hosting-এ রাখুন (GitHub Pages চলবে)। খুলে Project URL ও **anon** key দিন। **service_role key কখনো দেবেন না।** স্টাফকে email/password-এর পরে authenticator কোড দিতে হয়, নইলে database কিছুই দেখায় না।

## পরীক্ষা

`bash supabase/tests/run.sh` (একটা চালু PostgreSQL লাগে)। GitHub-এ **Database tests** নামে নিজে থেকে চলে।

## ফোন ছাড়া লগইন (P2)

অ্যাপ Supabase-এর **anonymous sign-in** দিয়ে ঢোকে, তাই ফোন নম্বর বা email কিছুই লাগে না।

1. **Authentication → Sign In / Providers**-এ **Allow anonymous sign-ins** চালু করুন। চালু না থাকলে নতুন কেউ account বানাতে পারবে না।
2. **CAPTCHA চালু রাখুন** (0.9.12 থেকে চালু আছে): **Attack Protection → CAPTCHA**-তে Cloudflare Turnstile বেছে secret key দিন। অ্যাপ Turnstile-এর token পাঠায় (site key GitHub secret `TURNSTILE_SITE_KEY`-এ)। বন্ধ থাকলে একজন অনেক account বানিয়ে test credit জমাতে পারে। 0.9.11 বা তার আগের APK token পাঠায় না, তাই সেগুলো আর নতুন account খুলতে পারে না।
3. Anon sign-in-এর account শুধু ফোনের ভেতরের session-এ থাকে। অ্যাপ মুছলে বা data পরিষ্কার করলে account আর ফেরে না। এখন recovery code আছে (`0012_recovery_codes.sql` + Edge Function `recover-account`, "Verify JWT" বন্ধ, Authentication-এ Email sign-in চালু রাখতে হবে): code বানিয়ে রাখলে নতুন ফোনে একই account ফেরে। Passkey এখনো নেই।

## Account ও wallet (P2): অ্যাপ যে function ডাকবে

| কাজ | Function |
|---|---|
| নতুন profile (nickname, বয়স, 18+, terms, ভাষা)। দ্বিতীয়বার ডাকলে কিছু বদলায় না | `create_profile` |
| nickname, বয়স বা ভাষা বদল | `update_profile` |
| profile, পছন্দ ও wallet একসঙ্গে | `my_account()` |
| কলের ইতিহাস (শুধু নাম, সময়, সেকেন্ড, নিজের খরচ) | `my_calls()` |
| wallet-এর লেনদেন | `my_wallet_entries()` |
| ব্লক করা তালিকা (নামসহ) | `my_blocks()` |
| Favourite যোগ বা বাদ (শুধু যার সঙ্গে কথা হয়েছে) | `set_favourite(target, on_list)` |
| Favourite তালিকা, `mutual` শুধু দুজনেই যোগ করলে | `my_favourites()` |
| দৈনিক খরচ-সীমা (১০ থেকে ১০০০ টাকা, পুরো টাকায়) | `set_daily_limit` |
| account বন্ধ (কল চললে হবে না) | `delete_my_account()` |

Wallet-এর নিয়ম: টাকা শুধু পয়সায় (integer)। প্রতিটা বদল `wallet_ledger`-এ একটা সারি, যা পরে বদলানো বা মোছা যায় না (server-এর নিজেরও নয়)। balance ledger থেকেই database নিজে হিসাব করে, শূন্যের নিচে নামতে পারে না, আর `post_ledger()` অ্যাপ ডাকতে পারে না। এখন শুধু signup-এর test credit আছে (`wallet_config`-এ `signup_test_credit_paise`, এখন 10000 পয়সা)। Account বন্ধ করলে বাকি টাকা `account_closure` সারিতে শূন্য হয়ে যায়; কল, report ও ledger আইনি ও নিরাপত্তার কারণে থেকে যায়, শুধু নাম মুছে যায়।

## Matching (P3): অ্যাপ যে function ডাকে

| কাজ | Function |
|---|---|
| সব খবর একসঙ্গে: খোঁজার অবস্থা, কে কল করছে, চলমান কল। এটাই heartbeat | `sync_matching()` |
| পছন্দ (ভাষা, নিজের লিঙ্গ, ভূমিকা, কোন কল নেবেন, পরামর্শ) | `set_match_preferences` |
| Online / Offline | `set_presence(true/false)` |
| খোঁজা শুরু / বন্ধ | `start_search(...)` / `cancel_search()` |
| ধরা বা কেটে দেওয়া | `respond_to_request(id, true/false)` |
| কল শেষ | `end_call(id)` |
| Favourite-কে কল (দুজনেই যোগ করলে তবেই)। ফাঁকা না থাকলে `null`, কারণ বলে না | `call_favourite(target)` |
| Favourite ফাঁকা, ব্যস্ত না Offline | `my_favourite_states()` |
| ফোনের push ঠিকানা রাখা / মোছা | `register_push_device` / `unregister_push_device` |

অ্যাপ খোঁজা বা কল বাজার সময় প্রতি ২ সেকেন্ডে, কল চলাকালে ও Online থাকলে প্রতি ৩ সেকেন্ডে `sync_matching()` ডাকে।

**আলাদা করে কিছু চালু রাখতে হয় না।** আগে `sweep_matching()` প্রতি কয়েক সেকেন্ডে চালানোর ব্যবস্থা লাগত। এখন যেকোনো খোলা অ্যাপের `sync_matching()` নিজেই ৪ সেকেন্ড পরপর এটা চালায়।

সময়ের মান `matching_config` টেবিলে: রিং ২০ সেকেন্ড (বন্ধ অ্যাপে ৩৫), ধাপ ৪ সেকেন্ড, heartbeat ৩০ সেকেন্ড, search ১৫ মিনিট, প্রত্যাখ্যানের পর ১০ মিনিট বিরতি, ৬০ সেকেন্ড সাড়া না পেলে কল শেষ, বন্ধ অ্যাপ ৪ ঘণ্টা পর্যন্ত বাজে, পরপর ৩টা কল না ধরলে নিজে থেকে Offline।

## Push notification (অ্যাপ বন্ধ থাকলে কল)

আগে মূল README-র Firebase ধাপ শেষ করুন।

1. Firebase → **Project settings → Service accounts → Generate new private key**। যে JSON ফাইল নামবে সেটা গোপন; কাউকে বা GitHub-এ দেবেন না।
2. Supabase → **Edge Functions → Secrets**-এ `FCM_SERVICE_ACCOUNT` নামে ওই ফাইলের পুরো লেখা রাখুন।
3. `functions/push-incoming` deploy করুন: `supabase functions deploy push-incoming`, অথবা Dashboard-এর Edge Function editor-এ একই নামে function খুলে `index.ts` ও `core.ts` দুটো ফাইল বসান।
4. **Database → Webhooks**-এ নতুন webhook: টেবিল `push_outbox`, ঘটনা **Insert**, ধরন **Supabase Edge Functions**, function `push-incoming`, আর service key-সহ auth header যোগ করুন।

না করলেও অ্যাপ চলবে, শুধু অ্যাপ খোলা থাকলে তবেই কল বাজবে।

## মনে রাখবেন

- `are_matchable`, `can_use_calls`, `finish_call`, `claim_push_jobs` অ্যাপ ডাকতে পারে না, শুধু server।
- `can_afford_call()` এখন আসল: balance ও আজকের বাকি সীমা দুটোই অন্তত ১০০ পয়সা হতে হবে।
- টাকা কাটে `finish_call()`-এর ভেতরে, কল শেষের একই transaction-এ, একবারই (নিচে "টাকা কাটা")।
- কাউকে suspend, restrict বা বন্ধ করলে তাঁর খোঁজা, রিং আর **চলমান কল** সঙ্গে সঙ্গে থামে (`0005` থেকে)।
- Matching-এর সব বদল এক এক করে হয় (`matching_lock`), যাতে দুজন একসঙ্গে চাপলে আটকে না যায়। হাজার হাজার মানুষ একসঙ্গে এলে আলাদা matching service লাগবে।

## কলের আওয়াজ (`0005_voice_calls.sql`)

অ্যাপ এই function-গুলো ডাকে:

| কাজ | Function |
|---|---|
| TURN server ও এক ঘণ্টার password | `ice_servers(call)` |
| Cloudflare-এর TURN চালু থাকলে: password আনে Edge Function `call-servers`, অনুমতি দেয় | `relay_ticket(call)` |
| WebRTC বার্তা পাঠানো / পড়া | `send_signal(call, kind, payload)` / `poll_signals(call, after_id)` |
| এই ফোন অপর পক্ষকে শুনছে কি না | `report_media(call, state)` |

- বার্তা (offer, answer, ICE candidate) শুধু কলের দুজন পাঠাতে ও পড়তে পারেন; কল শেষ হলেই মুছে যায়, কারণ তাতে IP ঠিকানা থাকে। স্টাফের এগুলো পড়ার কোনো উপায় নেই (পরীক্ষা দিয়ে দেখা)।
- Offer পাঠায় শুধু যে কল করেছে, answer শুধু যে ধরেছে। একটা কলে সর্বোচ্চ ৩০০টা বার্তা, প্রতিটা ১৬ KB পর্যন্ত।
- কল **connected** ধরা হয় শুধু যখন দুই ফোনই `connected` বলে। 0.9.8 থেকে কোনো ফোন `connected` বলে তখনই, যখন অপর ফোনের আওয়াজের packet সত্যিই আসছে; ৩ সেকেন্ড না এলে আবার `reconnecting` (`lib/call/sound_watch.dart`)। শুধু সেই সময়ই `connected_seconds`-এ জমে, পুরো সেকেন্ডে, নিচের দিকে গোল করে।
- ৪৫ সেকেন্ডে আওয়াজ না এলে কল শেষ (`not_connected`)। আওয়াজ হারালে ২০ সেকেন্ড সময়, না ফিরলে শেষ (`lost`)। দুটোই `matching_config`-এ বদলানো যায়।
- TURN secret ও ঠিকানা `call_config` টেবিলে। অ্যাপ বা স্টাফ কেউ এটা পড়তে পারে না।
- টাকা কাটা হয় শুধু `connected_seconds` থেকে, `started_at` থেকে নয়।

## টাকা কাটা (`0006_billing.sql`)

| কাজ | Function | কে |
|---|---|---|
| টেস্টের টাকা (₹50, ₹100 বা ₹200; দিনে ₹200 পর্যন্ত) | `add_test_credit(paise, request_id)` | অ্যাপ |
| আজকের হিসাব ও গরমিল খোঁজা | `admin_billing()` | super admin |
| নতুন দাম, এখন বা পরের কোনো তারিখ থেকে | `admin_set_call_rate(paise, minutes, reason, starts_at)` | super admin |
| একজনের কলের খরচ | `admin_user_charges(person)` | super admin |
| একজনের একটা কলের পুরো টাকা ফেরত, একবারই | `admin_refund_call(call, person, reason)` | super admin |

- খরচ = `connected_seconds × দাম`, শেষে একবার নিচের দিকে গোল করে। দুজনের জন্য একই সেকেন্ড।
- দাম `call_rates` টেবিলে, পুরোনো সারি বদলানো বা মোছা যায় না। কল যে দামে শুরু, সেই দামেই শেষ হয়।
- কলে থাকা ফোন প্রতি poll-এ জানান দেয়। কোনো ফোন `beat_limit_seconds` (১২) এর বেশি চুপ থাকলে সময় গোনা হয় তার শেষ জানান পর্যন্ত।
- `reserve:`, `release:`, `settlement:`, `refund:` আর `topup:` দিয়ে শুরু unique key, তাই একই লেনদেন দুবার হয় না। প্রতিটা শেষ হওয়া কলের একটা সারি `call_settlements`-এ, যা বদলানো যায় না।
- টেস্টের টাকা বন্ধ করতে: `update wallet_config set value = 0 where key = 'test_credit_on';`
- `0006` চালানোর মুহূর্তে যে কল চলছিল, সেটা বিনামূল্যেই শেষ হয়।
- **আসল টাকার আগে বাকি:** (১) সময়ের প্রমাণ এখন শুধু দুই ফোনের কথা। বদলানো অ্যাপ "আওয়াজ নেই" বলে কম টাকা দিতে পারে; TURN log-এর সঙ্গে মেলাতে হবে। (২) আইন ও payment অনুমোদন।
