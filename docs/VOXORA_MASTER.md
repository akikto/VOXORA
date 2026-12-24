# VOXORA — Master Document

![VOXORA logo](voxora_logo_neutral.png)

**Your Voice. Your Connection**

Version 3.2 | 17 December 2026
একটি ফাইলে: Blueprint + Architecture + Layout ও Design System + সিদ্ধান্ত ও Build Plan

---

## এই ফাইল কীভাবে ব্যবহার করবেন

- **মানুষের জন্য:** সূচি দেখে প্রয়োজনীয় Part পড়ুন।
- **AI agent-এর জন্য:** শুরুতেই পুরো ফাইল পড়তে বলুন। `docs/VOXORA_MASTER.md` নামে রাখুন।
- **অগ্রাধিকার (conflict হলে):** Part 4 (সিদ্ধান্ত) → Part 1 (Blueprint-এর আচরণ ও নিয়ম) → Part 2 (Architecture) → Part 3 (Layout)।
- **চেহারার ক্ষেত্রে** `docs/design/dark-glow.html` prototype চূড়ান্ত; **আচরণের ক্ষেত্রে** এই ফাইল চূড়ান্ত।
- **আলাদা রাখতে হবে এমন ফাইল:** `dark-glow.html` (ছবির মতো নকশা) ও `voxora_logo_neutral.png`।

## সূচি
1. **Part 1 — Product Blueprint:** পণ্য, ব্যবহারকারীর যাত্রা, wallet, privacy, নিরাপত্তা, API, admin, test
2. **Part 2 — System Architecture:** module, matching, call, billing, deployment
3. **Part 3 — Layout ও Design System:** screen তালিকা, রং, লেখা, নিয়ম
4. **Part 4 — সিদ্ধান্ত ও Build Plan:** চূড়ান্ত সিদ্ধান্ত, phase, বাকি প্রশ্ন

---

# PART 1 — PRODUCT BLUEPRINT

Version 2.1 | 13 December 2026

### Version 2.0-তে কী নতুন
- **কথার ধরন (Talk Mood) ফিল্টার:** মজা-হাসি, আবেগ, দুঃখ, আড্ডা ইত্যাদি
- **ভূমিকা বাছাই:** আমি বলতে চাই / শুনতে চাই / দুজনেই
- আবেগের কলের জন্য নিরাপত্তা ও সংকট-সহায়তা ব্যবস্থা
- পছন্দের মানুষকে আবার পাওয়া, কল-পরবর্তী ফিডব্যাক, খরচ-সীমা, কম ব্যালেন্স সতর্কতা
- সুন্দর UI/UX নির্দেশনা, সাফল্যের মাপকাঠি, DPDP সময়সূচি

## 00 — Brand Identity

- **App name:** VOXORA
- **Tagline:** Your Voice. Your Connection
- **Icon:** speech bubble-এর ভেতরে দুটি নিরপেক্ষ (gender-neutral) silhouette ও মাঝে voice wave; নীল থেকে বেগুনি-গোলাপি gradient।

| ব্যবহার | রং (আনুমানিক) |
|---|---|
| Background | গাঢ় navy `#07103A` |
| Primary | নীল `#0A5CFF` |
| Highlight | Cyan `#16E0FF` |
| Secondary | বেগুনি `#8A2BFF` |
| Accent / action | Magenta `#E63DF5` |

**ব্যবহারবিধি**
- Splash ও Welcome screen-এ logo, নাম ও tagline।
- ছোট icon-এ কোনো লেখা নয়; notification icon-এর জন্য আলাদা এক-রঙা সরল সংস্করণ।
- Launch-এর আগে 1024×1024 master ও Android adaptive icon (আলাদা foreground/background) তৈরি করতে হবে; বাইরের কালো কোণ বাদ যাবে।
- Trademark, domain ও Play Store-এ নামের availability যাচাই করতে হবে।

---

## 01 — Product Overview

### 1. Product vision
একটি casual, anonymous/pseudonymous, paid live voice conversation platform। ব্যবহারকারী নিজের পছন্দের display name ও optional avatar দিয়ে অ্যাকাউন্ট তৈরি করবে, নিজের ভাষা/বয়স-পরিসর/লিঙ্গ-পছন্দ/এলাকা অনুযায়ী কথা বলার সঙ্গী খুঁজবে এবং অন্য পক্ষের সম্মতিতে internet voice call করবে।

এটি matrimonial, dating commitment, professional networking বা text-based social network নয়। মূল ব্যবহার: casual conversation, গল্প, আড্ডা, হাসি-মজা ও সময় কাটানো।

### 2. Core product principles
- Voice call only: text chat, public text feed বা direct messaging থাকবে না।
- Pseudonymous identity: আসল নাম বাধ্যতামূলক নয়; display name নিজের পছন্দমতো।
- Profile photo optional; default avatar থাকবে।
- Phone number visibility: কোনো user, admin বা super admin অন্য user-এর phone number দেখতে পারবে না। MVP-তে phone number সংগ্রহ না করাই লক্ষ্য।
- Paid on both sides: caller এবং receiver—দুজনেরই active wallet balance থাকতে হবে; দুজনের balance থেকেই call duration অনুযায়ী আলাদা charge হবে।
- Consent first: call request পাঠানো হবে; receiver accept করলেই call connect হবে।
- Mood match: দুজন কী ধরনের কথা চান তা মিলিয়ে তবেই request যাবে।
- Peer support, therapy নয়: অন্য পক্ষ সাধারণ মানুষ, counselor নন—এটা স্পষ্ট জানানো হবে।
- Matching: exact filters first; user-approved Smart Matching fallback; Continuous Search option।
- Safety: open conversation হলেও harassment, threats, exploitation, illegal conduct, spam এবং non-consensual behavior নিষিদ্ধ।
- Admin manages platform, not private conversations: admin call audio শুনবে না এবং private call content access পাবে না।

### 3. User roles
1. Guest: public landing/help/policy দেখা; call বা wallet ব্যবহার নয়।
2. Registered User: pseudonymous profile, availability, search, calls, wallet, block/report.
3. Moderator: reports review, account restrictions; wallet/identity secrets-এ সীমিত access.
4. Admin: app configuration, payment review (যেখানে প্রয়োজন), user moderation, analytics.
5. Super Admin: role and system configuration; sensitive actions audit logged.

### 4. MVP scope
- Registration/login without mandatory phone number.
- Display name, optional avatar, age band/18+ declaration and selected preferences.
- Online / Free / Busy / Offline presence.
- Search filters: **কথার ধরন, ভূমিকা (বলব/শুনব)**, preferred gender, age range, language, state/district/area.
- Exact matching, Smart Matching with user consent, Continuous Search.
- Incoming call request with Accept/Decline.
- WebRTC audio-only call.
- In-call timer, mute, speaker, end call, connection state.
- Wallet balance and per-second billing.
- Payment top-up and verified credit.
- Call history (duration and charges, not audio).
- Block/report, safety controls.
- Admin dashboard and audit logs.
- Talk Mood ও ভূমিকা ফিল্টার।
- কল-পরবর্তী private feedback, low-balance সতর্কতা, দৈনিক খরচ-সীমা।
- সংকট-সহায়তা (Help) বাটন।

### 5. Explicitly out of scope for MVP
- Text chat, image/video sharing, video calling.
- Public profile browsing directory (unless later approved).
- Contact book access or phone number discovery.
- Call recording or admin live listening.
- Unmoderated minors' access.
- Gifts, tipping, subscriptions, dating/matrimonial matching.


---

## 02 — User Experience & Flows

### 1. Onboarding
1. Open app.
2. Read short purpose, 18+ eligibility, privacy notice and community rules.
3. Confirm age eligibility and accept Terms/Privacy/Community Rules.
4. Create pseudonymous account using a generated account ID plus passkey/device credential or another privacy-preserving authentication method.
5. Choose display name; avatar optional.
6. Select language(s), broad location (manual selection), age range and matching preferences.
   - সাধারণত কী ধরনের কথা পছন্দ, সেটাও বাছাই করা যাবে (পরে বদলানো যাবে)।
7. Land on Home.

**Do not require legal name, government ID or phone number by default.** However, the service must implement an appropriate 18+ assurance method that is legally reviewed. Self-declaration alone may be insufficient for a public paid service.

### 2. Home screen
- Wallet balance
- Availability toggle: Available / Not available
- "আজ কেমন কথা বলতে চান?" mood chip (এক tap-এ বাছাই)
- Find someone to talk button
- Filter settings
- Continuous Search toggle
- Smart Matching toggle and expansion preview
- Call history
- Wallet / recharge
- Safety center and settings

### 3. Search filters
User can choose:
- **কথার ধরন (Talk Mood)** — সবার উপরে
- **ভূমিকা:** বলতে চাই / শুনতে চাই / দুজনেই
- Gender preference (including any/all where appropriate)
- Age range (18+ only)
- Language
- State / district / city or broad area
- Optional topic tag: সিনেমা, গান, খেলা, পড়াশোনা, কাজের চাপ, সম্পর্ক, ভ্রমণ

Location should be manually selected at broad granularity. Precise GPS is not needed for the core product.

### 3A. Talk Mood ফিল্টার (নতুন)

| অপশন | কী ধরনের কথা | Receiver যা দেখবেন |
|---|---|---|
| 😄 মজার কথা | হাসি, রসিকতা, হালকা গল্প | "কেউ হাসি-মজা করতে চান" |
| 💬 সাধারণ আড্ডা | দিনের গল্প, শখ, সময় কাটানো | "কেউ আড্ডা দিতে চান" |
| 💗 আবেগের কথা | অনুভূতি, সম্পর্ক, মনের কথা | "কেউ মনের কথা বলতে চান" |
| 🌧️ দুঃখের কথা | কষ্ট, একাকীত্ব, চাপ | "কেউ মন খারাপের কথা বলতে চান" |
| 🌙 একা লাগছে | একাকীত্ব, কেউ পাশে থাকুক | “কেউ একা বোধ করছেন, কথা বলতে চান” |
| 🎲 যেকোনো | সব ধরনের | "কেউ কথা বলতে চান" |

**ভূমিকা মেলানো** (আবেগ ও দুঃখের কথার জন্য বিশেষ জরুরি):

| Caller | যার সঙ্গে match হবে |
|---|---|
| বলতে চাই | শুনতে চাই / দুজনেই |
| শুনতে চাই | বলতে চাই / দুজনেই |
| দুজনেই | যেকোনো ভূমিকা |

**নিয়ম**
- Available হওয়ার সময় ব্যবহারকারী বেছে নেবেন কোন কোন mood-এর call নেবেন (একাধিক বাছা যাবে)।
- দুঃখের call শুধু তাঁর কাছেই যাবে যিনি নিজে এই অপশন চালু করেছেন। এটি default-এ বন্ধ থাকবে।
- "যেকোনো" বাছলেও opt-in ছাড়া দুঃখের call যাবে না।
- "যেকোনো" বেছে search করা Caller তাঁর receiver-এর চালু রাখা mood-গুলোর সঙ্গে match হবেন; দুঃখের ক্ষেত্রে উপরের opt-in নিয়ম থাকবে।
- Smart Matching কখনো চুপচাপ mood বা ভূমিকা বদলাবে না। না পেলে জিজ্ঞেস করবে, যেমন: "সাধারণ আড্ডাতেও খুঁজব?"
- Incoming call screen-এ Accept করার আগেই mood ও caller-এর ভূমিকা দেখা যাবে।
- Caller-এর mood search-এর জন্যই ব্যবহার হবে; public profile-এ দেখানো হবে না।

### 4. Matching behavior
1. Validate user is eligible, not blocked/suspended, available, and has minimum wallet balance.
2. Search exact match candidates (mood ও ভূমিকা সহ) who are Free and not already in a call/request.
3. Rank candidates fairly (availability duration, recent match frequency, language fit, and anti-repeat rules).
4. Send one call request at a time, with caller's display name and limited profile information.
5. Receiver accepts or declines.
6. On decline/timeout, move to next candidate.
7. If no exact candidate:
   - If Smart Matching is OFF: continue exact search or stop according to user selection.
   - If Smart Matching is ON: show what will broaden (e.g. nearby age band or broader location) and only relax permitted filters.
   - Never silently change hard constraints such as age eligibility or a user's explicitly excluded gender.
8. Continuous Search keeps the queue active until user cancels, goes unavailable, loses connectivity, or wallet becomes insufficient.
9. Avoid repeatedly sending the same user requests; add cooldown and blocklist checks.

### 5. Call flow
- Caller sends request; receiver sees Accept / Decline.
- Both parties must have sufficient balance for the minimum billable session.
- On accept, signaling establishes WebRTC audio.
- Billing begins only after media connection is confirmed and both users are notified.
- Display remaining time / balance estimate.
- Both users can mute, use speaker, or end call.
- Either user can end at any time.
- If either balance reaches zero, disconnect both sides and finalize charges.
- If connection drops, use a short reconnect grace period; bill only confirmed connected time, with a documented policy.
- No audio recording by default; no admin listening.

### 6. Wallet flow
- User selects a recharge amount/package.
- Payment provider checkout / UPI payment is initiated.
- Server verifies payment using provider webhook or verified transaction lookup.
- Only verified successful payment creates a wallet credit.
- User sees balance and ledger entry.
- Admin manual approval may be a fallback, not the primary design.

### 6A. কল-পরবর্তী অভিজ্ঞতা (নতুন)
- এক tap feedback: 👍 ভালো লেগেছে / 😐 ঠিক আছে / 👎 ভালো লাগেনি (private; public score নয়)।
- "আবার কথা বলতে চাই": দুজনেই সম্মতি দিলে তবেই Favourite-এ যোগ হবে; একপক্ষ কিছুই জানবেন না।
- Favourite-কেও call request পাঠিয়ে Accept নিতে হবে; কোনো text message নয়।
- দুঃখের call-এর পর কোমল প্রশ্ন: "এখন কেমন লাগছে?" সঙ্গে Help বাটন।

### 6B. কল চলাকালীন সুবিধা (নতুন)
- ২ মিনিট ও ৩০ সেকেন্ড ব্যালেন্স বাকি থাকতে নরম শব্দে সতর্কতা।
- ইচ্ছা হলে icebreaker কার্ড (mood অনুযায়ী প্রশ্ন)।
- এক tap-এ "End + Block + Report"।

### 7. Call history
Show date/time, other user's display name or anonymized label, duration, amount charged, call outcome. Do not show phone numbers, private audio, or sensitive payment credentials.


---

## 03 — Wallet, Billing & Payments

### 1. Approved commercial rule
User-approved starting rate: **₹10 for 10 minutes**. This equals ₹1 per minute, or ₹0.016666… per second, per participant.

Both caller and receiver pay independently:
- Caller wallet is charged for connected call duration.
- Receiver wallet is charged for the same connected call duration.
- A 10-minute call costs ₹10 to each participant; total platform collection is ₹20.
- The product must clearly disclose this before a user becomes Available or accepts a call.

The ₹10/10-minute rate is a proposed initial tariff from the product owner and must be configurable, not hard-coded.

### 2. Unused balance
Unused money remains in the user's wallet:
- Recharge ₹10.
- Talk 5 minutes.
- Charge ₹5.
- Remaining wallet balance: ₹5.
- Later talk another 5 minutes; charge remaining ₹5.
- If call ends after 4 minutes 30 seconds, charge ₹4.50 and retain ₹5.50.

Use per-second billing, not whole-minute rounding. Store money in integer paise to avoid floating-point errors. At ₹10/600 seconds, the exact rate is 1000 paise / 600 seconds. Billing engine should accrue fractional paise internally using rational/integer arithmetic and settle with a documented rounding policy (e.g. round only at call settlement, never overcharge).

### 3. Both-side eligibility
- Caller must have a positive balance and enough reserve for the configured minimum connection threshold.
- Receiver must also have a positive balance and enough reserve.
- Before accepting, show receiver the charge rate and estimated available duration.
- If either user lacks the minimum balance, do not connect; prompt that user to recharge.
- Never allow negative balances.
- If either wallet reaches zero during call, end the call for both users.

### 4. Call billing lifecycle
1. `PRECHECK`: check both balances and account status.
2. `RESERVE`: reserve a small configurable amount from both wallets to prevent concurrent spending.
3. `CONNECTING`: no charge until actual media connection is confirmed.
4. `ACTIVE`: server-authoritative timer accrues usage for both users.
5. `PAUSED/RECONNECTING`: short documented grace period; decide whether billable based on actual media state and user disclosure.
6. `ENDED`: calculate final duration and charges; release unused reserve.
7. `SETTLED`: write immutable debit ledger entries for both users and a call settlement record.

Billing must be server-authoritative. Client timer is display only and cannot decide charges.

### 5. Wallet ledger
Every wallet change must be an immutable ledger entry:
- TOPUP_CREDIT
- CALL_DEBIT
- CALL_RESERVE
- RESERVE_RELEASE
- REFUND
- ADMIN_ADJUSTMENT (reason + approval + audit)
- PAYMENT_REVERSAL

Do not directly overwrite a wallet balance without a ledger entry. Use idempotency keys to prevent duplicate credits/debits. Use database transactions/locking to prevent race conditions.

### 6. Payments and QR code
Owner's proposed flow: Admin configures a QR code; user pays and submits transaction reference; payment is verified; wallet is credited.

Important implementation refinement:
- Prefer a compliant payment gateway / merchant UPI integration with server-side webhook verification.
- A static QR plus user-entered transaction ID is not sufficient proof by itself. Verify the actual merchant settlement before credit.
- Payment provider dashboard or UPI metadata may expose payer name/UPI ID or other metadata to the merchant/admin. Therefore, absolute anonymity from payment metadata cannot be promised unless the provider supports privacy-preserving merchant flows. Do not store/display payer phone numbers; minimize and restrict payment metadata.
- Do not ask users to send money to an employee's personal UPI account. Use an approved business/merchant account.
- Clearly show payment status: Pending, Verified, Failed, Reversed.
- Refunds and disputes must be supported.

### 7. India legal/compliance launch gate
A stored-value wallet, paid voice service, UPI collection, consumer disclosures, tax, refunds, and possible telecom/intermediary obligations may trigger Indian regulatory requirements. Before launch:
- Obtain legal advice on RBI PPI / wallet classification and whether the design requires an authorized PPI issuer or another regulated arrangement.
- Use an RBI-authorized payment provider / bank-approved merchant setup as applicable.
- Confirm payment provider permits this business model and digital service category.
- Review GST, invoicing, consumer protection, grievance, data protection, IT rules and any telecom/OTT obligations with counsel.
- Do not launch real-money wallet until compliance is confirmed.
- Safer MVP alternative: use a payment provider's compliant prepaid credits / metered billing product if approved, or launch a non-monetary test environment first.

This section is a product risk checklist, not legal advice.


---

## 04 — Privacy, Security & Safety

### 1. Phone-number privacy requirement
Approved requirement: no user, admin or super admin can view another user's phone number. Preferred architecture: do not collect phone numbers at all.

Authentication alternatives:
- Passkey / platform credential with recovery codes.
- Optional email recovery stored separately and never shown to other users.
- Anonymous account token bound to secure device storage, with clear account recovery limitations.

Avoid SMS OTP if strict no-phone-data collection is a hard requirement. If an external payment provider collects payer details, that is separate payment processing data and must be disclosed; the app operator may not be able to guarantee that the provider never exposes payer metadata.

### 2. Data minimization
Collect only:
- Random internal user ID
- Display name
- Optional avatar
- Age eligibility / age band (not date of birth unless legally necessary)
- User-selected language and broad location
- Matching preferences
- Wallet ledger and payment reference
- Call metadata required for billing and safety
- Block/report and moderation records

Do not collect contacts, call logs, precise GPS, government ID, or phone number unless a reviewed legal requirement makes it necessary.

### 3. Call privacy
- WebRTC audio only.
- Use DTLS-SRTP media encryption.
- Use TURN relay where required; configure secure credentials and rotate them.
- Signaling over authenticated TLS/WSS.
- Admin cannot join calls, listen, record or access audio streams.
- Do not store audio recordings by default.
- Explain that network infrastructure and service providers may process technical connection metadata.
- Consider peer-to-peer IP exposure: use TURN relay-only mode if hiding user IP addresses from other participants is required.

### 4. Safety rules
The platform is casual and open to varied conversation, but consent is not blanket permission for abuse.
Prohibit:
- Threats, harassment, stalking, blackmail, coercion.
- Sexual exploitation or any sexual content involving minors.
- Hate-based targeted abuse.
- Fraud, scams, impersonation intended to harm.
- Sharing another person's private data.
- Illegal activity and spam.
- Repeated unwanted contact after decline/block.

Users can:
- Decline a call.
- End a call immediately.
- Block a user.
- Report a user after/during call using a discreet safety action.
- Turn Availability off.
- কোন mood-এর call নেবেন তা নিয়ন্ত্রণ করা।
- Delete or deactivate account subject to legally required retention.

### 4A. আবেগের কলের নিরাপত্তা (নতুন)
দুঃখ বা একাকীত্বের সময় মানুষ বেশি দুর্বল থাকেন, আর এখানে মিনিট হিসেবে টাকা কাটে। তাই:
- কলের আগে জানানো: "অন্য পক্ষ প্রশিক্ষিত counselor নন।"
- সবসময় Help বাটন: ভারতে Tele-MANAS **14416** (মানসিক স্বাস্থ্য), জরুরি অবস্থায় **112**। Launch-এর আগে নম্বর যাচাই করতে হবে।
- Help তথ্য সম্পূর্ণ বিনামূল্যে; wallet শূন্য থাকলেও দেখা যাবে।
- দৈনিক খরচ-সীমা ও দীর্ঘ call-এ বিরতির reminder।
- "আরও কথা বলতে রিচার্জ করুন" জাতীয় আবেগী চাপ দেওয়া যাবে না।
- Report category: টাকা চাওয়া, আবেগ দিয়ে প্রতারণা, ব্যক্তিগত তথ্য চাওয়া, আত্মক্ষতি নিয়ে উদ্বেগ।
- শ্রোতা হয়ে অস্বস্তি হলে যেকোনো সময় বিনা শাস্তিতে call শেষ করা যাবে।

### 5. Moderation without listening to calls
Since calls are private and not recorded:
- Use user-submitted reports, call metadata, block patterns and abuse signals.
- Offer optional post-call report categories.
- Do not claim moderators can verify spoken content if no recording exists.
- For severe safety incidents, preserve only necessary metadata under a documented legal process.
- Publish clear emergency and grievance guidance.

### 6. Admin access controls
- Role-based access control (RBAC).
- Least privilege.
- MFA for all staff/admin accounts.
- Sensitive admin actions require reason and audit record.
- Super admin cannot bypass phone-number privacy.
- No admin screen with user phone number fields.
- Payment metadata should be masked and access-limited.
- Admin must not access call audio or private conversation content.

### 7. Security baseline
- TLS everywhere.
- Encryption at rest for sensitive data.
- Secure secret management; no API keys in app.
- Rate limits for login, search, call requests, reports and payment attempts.
- Device/session management and token revocation.
- OWASP MASVS / ASVS-informed testing.
- Database backups encrypted and restore-tested.
- Audit log tamper resistance.
- Vulnerability disclosure and incident response process.


---

## 05 — Technical Architecture

### 1. Recommended architecture
A practical mobile-first architecture:

#### Client
- Android-first app; cross-platform Flutter or React Native may be selected after team skill review.
- Native WebRTC audio integration.
- Secure device storage for session credentials.
- Accessible UI, low-data mode and reconnect handling.

#### Backend
- TypeScript + Node.js (NestJS or Fastify) modular monolith for MVP.
- PostgreSQL as source of truth.
- Redis for presence, matchmaking queues, rate limits and short-lived call state.
- WebSocket gateway for presence and call signaling.
- WebRTC SFU/TURN infrastructure only if required by scale; for 1:1 calls, WebRTC peer connection with TURN relay is a reasonable start.
- Background worker for payment webhooks, ledger settlement, notifications and moderation tasks.

#### Infrastructure
- Managed PostgreSQL with automated backups.
- Redis managed service.
- TURN server (coturn or managed equivalent).
- Object storage for optional avatars only.
- Observability: metrics, logs, tracing, alerting.
- Separate dev/staging/production environments.

### 2. Main backend modules
1. Auth & Session
2. Profile & Preferences
3. Presence
4. Matchmaking
5. Call Signaling
6. Call State & Timer
7. Billing & Wallet Ledger
8. Payment Integration
9. Block & Report
10. Moderation
11. Admin & RBAC
12. Notifications
13. Audit & Analytics

### 3. Matching service
Presence states:
- OFFLINE
- AVAILABLE
- SEARCHING
- RINGING
- BUSY
- RECONNECTING
- SUSPENDED

Atomic match reservation is required so one receiver cannot be assigned to multiple callers. Use Redis for candidate discovery, then confirm state in PostgreSQL or a transactional state service. Use queue TTL, request timeout, cooldown and retry limits.

Smart Matching:
- Exact match first.
- Only relax dimensions the user has allowed.
- Display expanded criteria before/while searching.
- Keep age eligibility (18+) fixed.
- Never override explicit exclusions.
- Continuous Search can run until user cancels or eligibility/balance/presence changes.

### 4. WebRTC calling
- WebSocket signaling exchanges offer/answer and ICE candidates.
- Authenticated call room with short-lived room token.
- Receiver must explicitly accept.
- Verify both users' balances before issuing call token.
- Call becomes billable only after server receives reliable connected-state confirmation.
- Reconnect grace period is configurable and disclosed.
- End call and settle billing idempotently.
- Use TURN relay-only policy if participant IP privacy is a requirement.

### 5. Reliability
- Idempotent APIs and webhook handlers.
- Server-side authoritative call clock.
- Database transaction for settlement.
- Reconciliation job for orphaned calls and payment events.
- Graceful handling of app backgrounding, network changes, battery restrictions and process death.
- No duplicate call assignment.


---

## 06 — Database Outline & API Contract

### 1. Core tables (suggested)
#### users
- id (UUID, PK)
- auth_subject (unique opaque identity)
- display_name
- avatar_object_key (nullable)
- age_band / age_eligibility_status
- account_status
- created_at, updated_at

#### user_preferences
- user_id (FK)
- languages (normalized relation preferred)
- selected_location_id (broad/manual)
- preferred_genders
- min_age, max_age
- smart_matching_enabled
- continuous_search_enabled
- allowed_expansions (JSON or normalized table)
- preferred_moods, talk_role
- accepted_moods (sad default: false)
- daily_spend_limit_paise (nullable)

#### presence
- user_id (PK/FK)
- state
- last_heartbeat_at
- available_since
- active_call_id (nullable)

#### calls
- id (UUID, PK)
- caller_user_id
- receiver_user_id
- talk_mood, caller_role (নির্ধারিত retention-এর পর মুছে ফেলা)
- status
- requested_at, accepted_at, connected_at, ended_at
- connected_seconds
- end_reason
- settlement_status

#### call_events
- id
- call_id
- event_type
- server_timestamp
- metadata (minimal; no audio/content)

#### wallets
- user_id (PK/FK)
- available_balance_paise
- reserved_balance_paise
- updated_at

#### wallet_ledger
- id (UUID, PK)
- user_id
- call_id (nullable)
- payment_id (nullable)
- entry_type
- amount_paise (signed)
- idempotency_key (unique)
- created_at
- reason_code

#### payments
- id (UUID, PK)
- user_id
- provider
- provider_order_id
- provider_payment_id (unique nullable)
- amount_paise
- status
- verified_at
- provider_metadata_minimized
- created_at

#### blocks
- blocker_user_id
- blocked_user_id
- created_at
- unique pair

#### reports
- id
- reporter_user_id
- reported_user_id
- call_id (nullable)
- category
- description (optional)
- status
- created_at

#### admin_users / roles / audit_logs
- admin identity, role, MFA status
- audit log records actor, action, target, reason, timestamp, request ID

#### favourites / call_feedback (নতুন)
- favourites: user_id, other_user_id, created_at (শুধু mutual consent)
- call_feedback: call_id, from_user_id, rating, created_at

### 2. Important constraints
- No phone_number column in users, profiles, admin views or call tables.
- Never store payment secrets or full bank credentials.
- Unique active call per user.
- Unique idempotency key for every wallet mutation.
- Wallet balance cannot become negative.
- Call settlement must be idempotent.
- Use database constraints and transactions, not client-side checks alone.

### 3. API outline
Auth:
- POST /v1/auth/session
- POST /v1/auth/refresh
- POST /v1/auth/logout

Profile:
- GET /v1/me
- PATCH /v1/me
- PATCH /v1/me/preferences

Presence/matching:
- PUT /v1/presence
- POST /v1/matches/search
- DELETE /v1/matches/search
- POST /v1/calls/{callId}/accept
- POST /v1/calls/{callId}/decline

Call:
- POST /v1/calls/{callId}/signal (or WebSocket signaling channel)
- POST /v1/calls/{callId}/end
- GET /v1/calls/history
- POST /v1/calls/{callId}/feedback
- PUT /v1/favourites/{userId}
- DELETE /v1/favourites/{userId}
- GET /v1/help-resources (auth বা balance ছাড়াই)

Wallet/payment:
- GET /v1/wallet
- GET /v1/wallet/ledger
- POST /v1/payments/order
- POST /v1/payments/provider-webhook
- GET /v1/payments/{paymentId}

Safety:
- POST /v1/users/{userId}/block
- DELETE /v1/users/{userId}/block
- POST /v1/reports

Admin:
- GET /v1/admin/dashboard
- GET /v1/admin/reports
- POST /v1/admin/users/{userId}/restrict
- POST /v1/admin/payments/{paymentId}/review (manual fallback only)
- GET /v1/admin/audit-logs

All endpoints require auth, authorization, validation, rate limiting and audit where appropriate.


---

## 07 — Admin Dashboard & Operations

### Dashboard
- Active users by presence state
- Active calls count and connection health
- Match queue depth and match success rate
- Payment totals and pending verification
- Wallet liability / outstanding user credits
- Reports awaiting review
- Suspended/restricted account counts
- Mood অনুযায়ী চাহিদা বনাম শ্রোতা (ছোট সংখ্যা লুকানো, aggregate মাত্র)
- System health alerts

### User management
- Search by opaque user ID or display name.
- View profile fields required for moderation.
- Restrict, suspend, reinstate, or close account.
- View report history and call metadata only as needed.
- Never display phone number.
- Never listen to or record private calls.

### Payment management
Preferred: automated verified payment provider events.
Fallback manual review:
- Show payment reference, amount, status and masked provider data only.
- Do not treat a screenshot or user-entered transaction ID as proof.
- Every manual approval/rejection requires reason and audit record.
- Separate payment reviewer role from general moderator where practical.

### QR management
- Admin can configure merchant QR only after merchant/payment compliance approval.
- Version QR configuration and show effective date.
- Ensure the QR belongs to the approved business merchant account.
- Avoid personal UPI accounts.
- QR payment privacy limitations must be disclosed.

### Admin security
- MFA mandatory.
- RBAC.
- Session timeout.
- IP/device risk controls.
- Immutable audit log for balance adjustments, bans, payment approvals and configuration changes.
- Dual approval for high-risk wallet adjustments/refunds.


---

## 08 — UI Screens & Suggested Copy

### User screens
1. Welcome / purpose
2. Age eligibility + Terms + Privacy + Community Rules
3. Create pseudonymous profile
4. Home / availability
5. Search filters
6. Smart Matching expansion controls
7. Searching / queue status
8. Incoming call request
9. Live voice call
10. Wallet / recharge
11. Payment status
12. Wallet ledger
13. Call history
14. Blocked users
15. Report flow
16. Settings / account deletion
17. Talk Mood ও ভূমিকা বাছাই
18. কল-পরবর্তী feedback
19. Help / সংকট-সহায়তা
20. Favourites

### Home copy
Brand line: "VOXORA — Your Voice. Your Connection"
Title: "কথা বলার জন্য কাউকে খুঁজুন"
Subtitle: "আপনার পছন্দের ভাষা ও ফিল্টার বেছে নিয়ে নতুন কারও সঙ্গে কথা বলুন।"
Button: "মানুষ খুঁজুন"
Availability: "আমি এখন কথা বলতে প্রস্তুত"

### Mood copy (নতুন)
- Title: "আজ কেমন কথা বলতে চান?"
- Chips: "😄 হাসি-মজা", "💬 আড্ডা", "💗 মনের কথা", "🌧️ মন খারাপ", "🎲 যেকোনো"
- ভূমিকা: "আমি বলব", "আমি শুনব", "দুজনেই"
- দুঃখের opt-in: "আমি কারও কষ্টের কথা মন দিয়ে শুনতে রাজি।"
- কেউ না থাকলে: "এই মুহূর্তে কোনো শ্রোতা নেই। অপেক্ষা করবেন, নাকি সাধারণ আড্ডায় খুঁজব?"

### Search copy
"প্রথমে আপনার সব পছন্দ মেলে এমন Free ব্যবহারকারী খোঁজা হবে। না পেলে আপনি অনুমতি দিলে Smart Matching কিছু নির্বাচিত ফিল্টার বাড়াতে পারে।"

### Incoming call
"একজন ব্যবহারকারী আপনার সঙ্গে কথা বলতে চান। Accept করলে আপনার Wallet থেকেও connected সময় অনুযায়ী টাকা কাটা হবে।"
Buttons: "Accept" / "Decline"

### Pricing disclosure
"প্রতি ব্যবহারকারীর জন্য ₹10 / 10 মিনিট (প্রতি সেকেন্ড হিসাবে হিসাব)। Caller এবং Receiver—দুজনের Wallet থেকেই আলাদাভাবে চার্জ হবে। কলের আগে আপনার আনুমানিক খরচ ও ব্যালেন্স দেখুন।"

### Privacy copy
"আপনার display name-ই অন্য ব্যবহারকারীরা দেখবেন। আমরা অন্য ব্যবহারকারী বা Admin-এর কাছে আপনার ফোন নম্বর দেখাই না। পেমেন্ট প্রদানকারীর নিজস্ব প্রক্রিয়ায় কিছু payer metadata প্রক্রিয়াকৃত হতে পারে—বিস্তারিত Privacy Policy-তে দেখুন।"

### ভিজ্যুয়াল ডিজাইন (নতুন)
- রং VOXORA brand palette অনুযায়ী (Section 00): navy background, নীল–বেগুনি gradient, magenta action।
- বড় গোল mood card, প্রতিটিতে emoji ও লেখা (শুধু রং দিয়ে অর্থ নয়)।
- Searching screen-এ ধীর ripple animation; call screen-এ voice wave।
- Dark mode, বড় অক্ষর, screen reader support।
- মূল কাজ তিন tap-এ: mood → ভূমিকা → "মানুষ খুঁজুন"।

### Important UX
- Rate must be visible before accepting calls.
- Show wallet balance and approximate remaining duration.
- No misleading "free" wording.
- Provide clear cancel-search control.
- Show when Smart Matching expands filters.
- Show call connection status and billing start point.


---

## 09 — Testing & Acceptance Criteria

### Matching
- Exact filters return only eligible candidates.
- Smart Matching expands only user-approved filters.
- Continuous Search can be cancelled instantly.
- A user cannot receive two simultaneous call requests.
- Blocked users never match each other.
- Suspended users cannot search, receive, or initiate calls.
- No match when wallet eligibility fails.
- বাছাই করা mood ও ভূমিকা অনুযায়ীই match হয়।
- Opt-in ছাড়া কেউ দুঃখের call পান না।
- অনুমতি ছাড়া mood বা ভূমিকা বদলায় না।
- "বলতে চাই" ব্যবহারকারী আরেকজন "শুধু বলতে চাই" ব্যবহারকারীর সঙ্গে match হন না।
- Zero balance-এও Help screen খোলে।

### Calling
- Receiver must accept before media starts.
- Caller and receiver can end call.
- Mute/speaker controls work.
- Network interruption follows documented reconnect policy.
- Call timer is server authoritative.
- Admin cannot join, listen, record or retrieve audio.
- No phone number is shown in any call state.

### Billing
- ₹10 / 10 minutes rate computes accurately.
- Both participants are charged independently.
- A 5-minute call charges ₹5 each and leaves ₹5 each from ₹10.
- A 4:30 call charges ₹4.50 each and leaves ₹5.50 each.
- Disconnect only charges confirmed billable connected duration.
- If either balance is insufficient/zero, call ends for both.
- Concurrent calls cannot double-spend a wallet.
- Payment webhook replay does not duplicate credit.
- Refund/reversal writes ledger entries.
- Wallet never becomes negative.
- All calculations use paise/integer-safe arithmetic and documented rounding.

### Privacy/security
- No phone number field in user/admin database schema.
- Admin APIs cannot return private authentication/payment secrets.
- User A cannot access User B wallet/profile private fields.
- TLS, secure tokens and WebRTC media encryption verified.
- TURN relay-only mode tested if IP hiding is promised.
- Account deletion and data retention workflows tested.
- Staff MFA and audit logs tested.

### Release gates
- Legal/compliance approval for paid wallet/payment model.
- Payment provider written approval.
- 18+ assurance and moderation policy reviewed.
- Privacy policy, terms, refund and grievance process published.
- আবেগের call-এর safety flow ও helpline তথ্য যাচাই।
- DPDP প্রস্তুতি যাচাই।
- Load test for matchmaking, WebSocket and concurrent calls.
- Backup restore and incident response drill completed.


---

## 10 — Development Roadmap

- **P0:** Decisions ও scaffold
- **P1:** UX prototype ও API contract
- **P2:** Backend foundation
- **P3:** Basic exact matching (language, mood, role, block, দুঃখের opt-in)
- **P4:** Voice calling
- **P5:** Wallet ও billing (শুধু test credit)
- **P6:** Smart Matching ও Continuous Search
- **P7:** Safety, admin, QA
- **P8:** Closed beta
- **Gate:** আসল টাকা ও public launch-এর আগে আইনি অনুমোদন, payment provider অনুমোদন ও 18+ যাচাই

### Suggested implementation strategy
Build a modular monolith first; avoid microservices in the first release. Keep PostgreSQL as source of truth, Redis for ephemeral presence/queues, and server-authoritative billing. Add complexity only when measured scale requires it.


---

## 11 — Open Decisions & Risks

These decisions are not yet finalized and should be confirmed before implementation.

1. ~~App name, logo~~ চূড়ান্ত: **VOXORA**। বাকি: trademark/domain যাচাই।
2. Android only at launch, or Android + iOS.
3. Age verification approach for 18+ access. *(এখন: নিজে জানানো + নিয়ম + "under 18" report + Play-তে 18+ target audience। আসল যাচাই Gate-এর আগে।)*
4. Whether gender preference includes "any" and how profile gender is optional/represented.
5. Exact Smart Matching expansion order and which filters are strict.
6. Continuous Search timeout, battery/network behavior and queue fairness.
7. Minimum balance required before receiving a call. *(কোডে: 100 paise, D5।)*
8. Whether the call ends exactly at zero or a small grace/settlement threshold applies. *(কোডে: শূন্যে শেষ, wallet শূন্যের নিচে নামে না।)*
9. Reconnect grace period and whether it is billable. *(কোডে: ২০ সেকেন্ড, সেই সময়ের টাকা কাটে না।)*
10. Billing rounding method for fractional paise. *(কোডে: নিচের দিকে, ভাঙা পয়সা কাটে না।)*
11. Refund policy for failed connection, accidental disconnect and poor audio quality.
12. Payment provider and whether it supports approved prepaid/metered credits.
13. QR manual verification versus automated payment gateway.
14. Whether user-selected location is district/city only.
15. Account recovery without phone number. *(0.9.10: recovery code। Passkey বাকি।)*
16. Data retention duration for call metadata, payment records and reports.
17. Support/grievance contact and response SLA.
18. আবেগ/দুঃখের call-এর দাম আলাদা (কম) হবে কি?
19. যিনি শুধু শুনছেন, তাঁকেও কি টাকা দিতে হবে? (নিচের ঝুঁকি দেখুন)
20. প্রথম কয়েক মিনিট trial credit দেওয়া হবে কি?
21. কতদিন mood metadata রাখা হবে?

### Critical risk: paid two-sided calling
The product charges both caller and receiver. This must be shown clearly before the receiver accepts. Do not create a surprise charge. Provide a rate preview, balance preview and a clear consent confirmation.

### Critical risk: শ্রোতার অভাব (নতুন)
অন্যের দুঃখ শোনার জন্য নিজে টাকা দিতে খুব কম মানুষ রাজি হতে পারেন। বর্তমান নিয়ম (দুজনেই ₹10/10 মিনিট) অপরিবর্তিত রাখা হয়েছে, তবে beta-তে পরীক্ষা করা দরকার। বিকল্প: শ্রোতার জন্য কম rate বা বিনামূল্যে। শ্রোতাকে টাকা দেওয়া হলে নতুন আইনি ও প্রতারণার ঝুঁকি আসবে, তাই MVP-তে নয়।

### Critical risk: privacy promise vs payment rails
Even if the app itself does not collect phone numbers, UPI/payment providers may process payer name, UPI ID, bank references or other metadata. A static QR/manual UPI flow can reveal payer information to the merchant account holder. Therefore, the product cannot honestly promise that absolutely nobody involved in payment processing can ever see identifying payment metadata. The enforceable app-level promise should be: no phone-number collection or display in the app, and payment metadata minimized/masked with restricted access.

### Critical risk: broad conversation policy
"All kinds of conversation" means broad topic freedom, not permission for threats, harassment, coercion, exploitation, illegal content or non-consensual behavior. Keep safety and legal rules.


---

## 11B — সামাজিক ও পারিবারিক পরামর্শ (নতুন)

**ধারণা:** দৈনন্দিন ছোটখাটো বিষয়ে সাধারণ মানুষের কাছে সাধারণ মত নেওয়া বা দেওয়া, বন্ধুর সঙ্গে কথা বলার মতো।

**দুই দিক:** “পরামর্শ নেব” ও “পরামর্শ দেব”। দুজনেই নিজের মিনিটের টাকা দেন (বর্তমান নিয়ম)।

**বিষয় (এখন দুটি):**
- **সামাজিক:** বন্ধু, প্রতিবেশী, কাজের জায়গা
- **পারিবারিক:** সংসার, বাবা-মা, সন্তান

**call-এর আগে স্পষ্ট জানানো (তিন ভাষায়):**
- “এটি সাধারণ মানুষের সাধারণ মত, পেশাদার পরামর্শ নয়।”
- “আইন, চিকিৎসা বা টাকাপয়সার বড় সিদ্ধান্ত এখানে নেবেন না। শুনুন, তারপর নিজে সিদ্ধান্ত নিন।”
- Terms-এ একই কথা এবং পরামর্শের ফলাফলের দায় অ্যাপ নেয় না, এই ধারা থাকবে। শব্দ আইনজীবী দিয়ে চূড়ান্ত করাতে হবে।

**নিরাপত্তা (সংক্ষিপ্ত, কিন্তু বাদ নয়):**
- কারও বিপদ, মারধর বা ভয়ের কথা এলে Help ও 112 সবসময় এক tap দূরে।
- “পরামর্শ দেব” চালাতে ব্যবহারকারীকে নিজে opt-in করতে হবে।
- যিনি পরামর্শ দেন তাঁর জন্য নির্দেশ: আগে শুনুন, নিজের অভিজ্ঞতা বলুন, বিপদ মনে হলে 112-এর কথা বলুন।
- Report category: ক্ষতিকর পরামর্শ, টাকা চাওয়া, নিজেকে ডাক্তার বা আইনজীবী বলে দাবি।
- Matching: বিষয় ও দিক (নেব/দেব) hard filter; ভাষা ও বাকি filter আগের মতো।
- দুঃখ ও “একা লাগছে” call-এর মতোই receiver-এর সম্মতি ছাড়া call যায় না।

**বাদ:** পেশাদার badge, বিশেষজ্ঞ পরিচয়, ফি নির্ধারণ।

## 11A — অ্যাপের ভাষা: বাংলা, हिन्दी, English (নতুন)

**নিয়ম**
- Settings → ভাষা-তে তিনটি অপশন: **বাংলা**, **हिन्दी**, **English**। প্রতিটি নিজের ভাষায় লেখা থাকবে।
- বাছা মাত্র পুরো অ্যাপ সেই ভাষায় বদলাবে, restart ছাড়া: সব screen, বোতাম, error, notification, Help ও receipt।
- প্রথমবার Welcome screen-এ ভাষা বাছার সুযোগ। না বাছলে ফোনের ভাষা; তিনটির কোনোটি না হলে English।
- **অ্যাপের ভাষা ও "কথা বলার ভাষা" আলাদা।** অ্যাপ হিন্দিতে চালিয়ে বাংলায় কথা বলার মানুষ খোঁজা যাবে।

**কী কী অনুবাদ হবে**
- সব UI লেখা, mood নাম (😄 হাসি-মজা / हँसी-मज़ाक / Fun), ভূমিকা, filter, wallet, history
- Push notification, error message, Help screen (Tele-MANAS 14416, 112)
- Terms, Privacy, consent notice: তিন ভাষাতেই
- তারিখ, সময়, সংখ্যা ও ₹ স্থানীয় নিয়মে

**মান**
- মেশিন অনুবাদ চূড়ান্ত নয়। আবেগ, দুঃখ, Help, টাকা ও আইনের লেখা প্রতিটি ভাষার একজন native ব্যক্তি দিয়ে পড়িয়ে নিতে হবে।
- হিন্দি ও English লেখা বাংলার চেয়ে লম্বা হতে পারে; বোতাম বা card যেন না ভাঙে।
- Admin panel আপাতত English।

**Test:** প্রতি screen তিন ভাষায় screenshot; কোনো key বাদ গেলে build ব্যর্থ; লম্বা লেখার (pseudo-locale) test।

## 12 — সাফল্যের মাপকাঠি (নতুন)
- Search থেকে সফল call-এর হার, mood অনুযায়ী
- গড় অপেক্ষার সময়
- Accept / Decline হার
- ভালো feedback-এর হার ও আবার ফিরে আসা ব্যবহারকারী
- প্রতি ১০০ call-এ report ও block
- Billing অভিযোগ ও call drop হার

## 13 — ডেটা সুরক্ষা আইন: সময়সূচি (নতুন)
DPDP Rules, 2025 নোটিফাই হয়েছে ১৩ নভেম্বর ২০২৫-এ, এবং অধিকাংশ মূল দায়িত্ব **১৩ মে ২০২৭** থেকে কার্যকর হওয়ার কথা। সূত্র: [Mondaq](https://www.mondaq.com/india/data-protection/1844060/cross-border-data-transfers-under-indias-dpdp-act-rules-restrictions-and-compliance-roadmap-for-2027)। শুরু থেকেই consent notice, data deletion, breach response ও 18+ যাচাই এই অনুযায়ী তৈরি করুন; আইনজীবীর সঙ্গে সর্বশেষ অবস্থা নিশ্চিত করুন।

## 14 — পরের ধাপের ভাবনা (MVP-র বাইরে)
- সন্ধ্যা/রাতের নির্দিষ্ট "আড্ডার সময়", যাতে একসঙ্গে বেশি মানুষ online থাকেন
- যাচাই করা স্বেচ্ছাসেবী শ্রোতা badge
- আরও ভাষা ও আঞ্চলিক topic


---

# PART 2 — SYSTEM ARCHITECTURE


### 0. এক নজরে

| স্তর | পছন্দ |
|---|---|
| App | Flutter (Android-first); call অংশে দরকার হলে native Kotlin |
| Backend | TypeScript (NestJS) modular monolith |
| স্থায়ী ডেটা | PostgreSQL |
| Real-time অবস্থা | Redis |
| Voice | WebRTC + coturn (TURN relay) |
| Signaling | WebSocket (WSS) |
| Incoming call | FCM high-priority push + foreground service |

**মূল নীতি**
1. টাকা, সময় ও match-এর সিদ্ধান্ত শুধু server নেবে।
2. Audio কখনো record বা store হবে না।
3. Phone number সংগ্রহ হবে না।
4. প্রথমে সরল রাখা, মাপজোকের পরে বড় করা।

---

### 1. High-level architecture

```mermaid
flowchart TB
    subgraph Client["Client"]
        C[Caller App]
        R[Receiver App]
        AD[Admin Web]
    end
    subgraph Edge["Edge"]
        GW[API Gateway / TLS]
        WS[WebSocket Gateway]
    end
    subgraph Core["Modular Monolith"]
        ID[Identity and Profile]
        MM[Presence and Matching]
        CO[Call Orchestrator]
        WB[Wallet and Billing]
        SF[Safety and Help]
        OP[Admin and Audit]
    end
    subgraph Data["Data"]
        PG[(PostgreSQL)]
        RD[(Redis)]
        OB[(Avatar Storage)]
    end
    subgraph External["External"]
        PAY[Payment Provider]
        FCM[Push Service]
        TURN[TURN Server]
    end

    C --> GW
    R --> GW
    AD --> GW
    C <--> WS
    R <--> WS
    GW --> Core
    WS --> Core
    Core --> PG
    MM --> RD
    CO --> RD
    ID --> OB
    WB <--> PAY
    CO --> FCM
    FCM --> R
    C <-. encrypted audio .-> TURN
    R <-. encrypted audio .-> TURN
```

---

### 2. Backend modules

| Module | দায়িত্ব | নিজের table |
|---|---|---|
| Auth | Passkey, session, recovery, token rotation | auth_credentials, sessions |
| Profile | Display name, avatar, 18+ status, পছন্দ | users, preferences |
| Presence | Heartbeat, Available / Busy | Redis |
| Matching | Filter, mood ও ভূমিকা মেলানো, fairness | Redis |
| Call Orchestrator | Request থেকে end পর্যন্ত state, signaling | call_sessions, call_events |
| Wallet & Billing | Reserve, metering, settlement | wallets, wallet_ledger |
| Payments | Order, webhook, refund | payment_orders, payment_events |
| Safety & Help | Block, report, helpline তথ্য | blocks, reports |
| Engagement | Feedback, mutual Favourite | call_feedback, favourites |
| Admin & Audit | RBAC, review, audit | admin_roles, audit_logs |

**Module-এর নিয়ম:** এক module অন্য module-এর table সরাসরি পড়বে বা লিখবে না; service interface দিয়ে যাবে। এতে পরে আলাদা service করা সহজ হবে।

---

### 3. Client architecture

- **স্তর:** UI → State management → Domain → Data (API, WebSocket, WebRTC)
- **Screens:** onboarding, mood ও ভূমিকা বাছাই, search, incoming, call, wallet, history, favourites, safety, help, settings
- **Call reliability:** foreground service, audio focus, Bluetooth/speaker routing, network বদলালে ICE restart
- **Push:** FCM payload-এ শুধু call ID; নাম বা mood app খোলার পর API থেকে আসবে
- **Android policy:** full-screen incoming call ও microphone foreground service-এর Play Store নিয়ম আগে যাচাই করতে হবে
- **বিশ্বাস করা যাবে না:** client-এর balance, সময়, eligibility বা payment status

---

### 3A. ভাষা ও localization (নতুন)

- **Client:** Flutter `gen-l10n`; `bn`, `hi`, `en` ARB file। কোনো লেখা code-এ সরাসরি থাকবে না।
- **Font:** বাংলার জন্য Anek Bangla, হিন্দির জন্য Devanagari font (Noto Sans Devanagari বা Anek Devanagari); দুটিই app-এ bundle, runtime-এ download নয়।
- **Locale বদল:** locale provider (Riverpod); বাছা মাত্র পুরো UI rebuild, restart নয়।
- **Server:** error ও event-এ ভাষা-নিরপেক্ষ **code** (যেমন `LOW_BALANCE`), লেখা client অনুবাদ করে। Push-এ message key; client নিজের ভাষায় দেখায়।
- **ডেটা:** `preferences.ui_language` (`bn|hi|en`), `preferences.spoken_languages` আলাদা; matching শুধু `spoken_languages` দেখে।
- **Legal/Help:** তিন ভাষার সংস্করণ, version সহ সংরক্ষণ; Consent-এর সময় কোন ভাষা ও version দেখানো হয়েছিল তা লগ হবে।
- **CI:** missing-key check, pseudo-locale layout test, তিন ভাষায় screenshot test।

---

### 4. Matching architecture

#### Hard filter (কখনো নিজে থেকে শিথিল হবে না)
18+, block list, account status, বাদ দেওয়া gender, দুঃখের call-এর opt-in, ভূমিকার সামঞ্জস্য।

#### Soft filter (অনুমতি থাকলে বাড়ানো যাবে)
বয়স-পরিসর, এলাকা, অতিরিক্ত ভাষা।

**Mood ও ভূমিকা hard filter।** কাউকে না পেলে app জিজ্ঞেস করতে পারে; বদলাবেন ব্যবহারকারী নিজে।

| Caller ভূমিকা | Receiver ভূমিকা |
|---|---|
| বলতে চাই | শুনতে চাই / দুজনেই |
| শুনতে চাই | বলতে চাই / দুজনেই |
| দুজনেই | যেকোনো |

#### Flow
1. Account, balance ও presence যাচাই।
2. Redis থেকে `language + mood + role` অনুযায়ী candidate আনা।
3. Hard filter প্রয়োগ।
4. Score দিয়ে সাজানো: অপেক্ষার সময়, সাম্প্রতিক call সংখ্যা, ভাষার মিল, আগের decline।
5. **Lua script** দিয়ে caller ও receiver দুজনকে একসঙ্গে atomically reserve।
6. Request পাঠানো (যেমন ২০ সেকেন্ড, configurable)।
7. Decline বা timeout হলে reservation ছেড়ে পরের জন।

#### Redis key নকশা

| Key | ধরন | TTL |
|---|---|---|
| `presence:{userId}` | hash | heartbeat-এর ৩ গুণ |
| `queue:{lang}:{mood}:{role}` | sorted set | stale entry পরিষ্কার করা হবে |
| `reserve:{userId}` | string (NX) | request timeout + buffer |
| `cooldown:{a}:{b}` | string | configurable |
| `call:{callId}` | hash | call শেষে মুছবে |

---

### 5. Call architecture

#### State machine

```mermaid
stateDiagram-v2
    [*] --> CREATED
    CREATED --> RINGING
    RINGING --> ACCEPTED: accept
    RINGING --> CANCELLED: decline or timeout
    ACCEPTED --> CONNECTING: funds reserved
    ACCEPTED --> FAILED: low balance
    CONNECTING --> ACTIVE: both connected
    CONNECTING --> FAILED: timeout
    ACTIVE --> RECONNECTING: network lost
    RECONNECTING --> ACTIVE: restored
    RECONNECTING --> ENDED: grace expired
    ACTIVE --> ENDED: hangup or balance end
    ENDED --> SETTLED
    CANCELLED --> [*]
    FAILED --> [*]
    SETTLED --> [*]
```

#### Call sequence

```mermaid
sequenceDiagram
    participant C as Caller
    participant S as Server
    participant R as Receiver
    participant T as TURN
    C->>S: Search (mood, role, filters)
    S->>S: Match and reserve
    S->>R: Push and incoming request
    R->>S: Accept
    S->>S: Reserve both wallets
    S->>C: Room token and TURN credential
    S->>R: Room token and TURN credential
    C->>S: SDP offer and ICE
    S->>R: Forward
    R->>S: SDP answer and ICE
    S->>C: Forward
    C->>T: Encrypted audio
    R->>T: Encrypted audio
    C->>S: Connected heartbeat
    R->>S: Connected heartbeat
    S->>S: Start billing
    C->>S: End
    S->>S: Settle once
    S->>C: Receipt
    S->>R: Receipt
```

---

### 6. Wallet ও billing

**Rate:** ₹10 / ১০ মিনিট / প্রতি জন (configurable)।

**কখন সময় গোনা হবে:** Server শুধু সেই সময় গুনবে যখন **দুজনের** connected heartbeat আছে। Client-এর তথ্য ভুল বা জাল হতে পারে, তাই TURN usage log দিয়ে মিলিয়ে দেখা হবে। Heartbeat বন্ধ হলে billing থামবে।

**হিসাব (integer paise):**
`charge = floor(connected_seconds × 1000 / 600)`

| সময় | প্রতি জনের charge |
|---|---|
| 4 মি 30 সে | ₹4.50 |
| 5 মি | ₹5.00 |
| 10 মি | ₹10.00 |

**নিরাপত্তা**
- User ID-এর ক্রমে দুই wallet row lock (deadlock এড়াতে)।
- সময় ভাগ করে reserve; balance শেষ হওয়ার আগে সতর্কতা।
- `settlement:{callId}` unique key, তাই দুবার কাটা অসম্ভব।
- Ledger append-only; ভুল হলে নতুন reversal entry।
- Database constraint: balance কখনো ঋণাত্মক নয়।
- **Outbox pattern:** settlement ও notification event একই transaction-এ লেখা হবে, worker পরে পাঠাবে।

**Payment:** Order → provider checkout → signed webhook → signature ও amount যাচাই → একবার মাত্র credit। Screenshot বা UTR প্রমাণ নয়।

---

### 7. Data model

```mermaid
erDiagram
    USERS ||--|| PREFERENCES : has
    USERS ||--|| WALLETS : owns
    USERS ||--o{ CALL_SESSIONS : joins
    CALL_SESSIONS ||--o{ CALL_EVENTS : logs
    CALL_SESSIONS ||--o{ WALLET_LEDGER : charges
    CALL_SESSIONS ||--o{ CALL_FEEDBACK : receives
    USERS ||--o{ PAYMENT_ORDERS : creates
    USERS ||--o{ BLOCKS : sets
    USERS ||--o{ REPORTS : files
    USERS ||--o{ FAVOURITES : keeps
```

- `preferences`: languages, moods, talk_role, accepts_sad (default false), daily_spend_limit
- `call_sessions`: talk_mood, caller_role, connected_seconds, end_reason
- Mood সংবেদনশীল তথ্য; নির্দিষ্ট সময় পর মুছে শুধু aggregate রাখা হবে।
- Index: `call_sessions(caller_id, created_at)`, `call_sessions(receiver_id, created_at)`, `wallet_ledger(user_id, created_at)`

---

### 8. Security ও privacy

| ঝুঁকি | প্রতিরোধ |
|---|---|
| Account চুরি | Passkey, refresh token rotation, device revoke |
| IP ফাঁস | TURN relay-only policy |
| TURN অপব্যবহার | অল্প সময়ের credential |
| Spam call | Rate limit, cooldown, block |
| ভুয়া payment | Signed webhook ও reconciliation |
| Admin অপব্যবহার | MFA, RBAC, audit, বড় adjustment-এ দুজনের অনুমোদন |
| দুর্বল ব্যবহারকারী | সবসময় Help, খরচ-সীমা, report category |

- সব API ও signaling-এ TLS; media-তে DTLS-SRTP।
- Admin call শুনতে, record বা join করতে পারবে না।
- Help তথ্য balance বা login ছাড়াও পাওয়া যাবে।
- DPDP Rules অনুযায়ী consent, deletion ও breach response; আইনজীবীর সঙ্গে যাচাই।

---

### 9. Deployment ও reliability

- **Environment:** local → dev → staging (test payment) → production (আলাদা secret)
- **Region:** ভারতীয় region; TURN ব্যবহারকারীর কাছাকাছি
- **CI/CD:** lint → test → security scan → staging → অনুমোদন → production
- **Zero-downtime:** rolling deploy; WebSocket আস্তে drain

| কিছু ভাঙলে | কী হবে |
|---|---|
| Redis বন্ধ | নতুন match বন্ধ; চলমান call-এর checkpoint PostgreSQL থেকে |
| Server restart | Client reconnect; worker অনাথ call settle করবে |
| Webhook দেরি | Reconciliation job provider থেকে status আনবে |
| TURN বন্ধ | Backup TURN; connect না হলে কোনো charge নয় |

#### প্রাথমিক লক্ষ্য (load test-এর পরে ঠিক হবে)

| মাপ | লক্ষ্য |
|---|---|
| API p95 latency | < 300 ms |
| Accept থেকে audio | < 3 সেকেন্ড |
| Call connect সফলতা | > 97% |
| Billing mismatch | 0 |

**Monitoring:** match সময়, connect failure, packet loss, jitter, TURN bandwidth, settlement error, pending payment।

---

### 10. আরও সুন্দর করার পথ

#### এখনই (MVP-তে)
- এক tap-এ mood বাছাই, সুন্দর ripple searching screen
- দুর্বল network-এ Opus low-bitrate, FEC ও DTX
- সব billing ও matching-এর automated test
- Feature flag: rate, timeout, mood চালু/বন্ধ app update ছাড়া

#### Launch-এর পরে
- Call quality অনুযায়ী স্বয়ংক্রিয় refund প্রস্তাব
- ব্যস্ত সময় অনুযায়ী "এখন অনেক শ্রোতা online" ইঙ্গিত
- Feedback দিয়ে ভালো matching
- iOS app

#### শুধু প্রয়োজন হলে
- Matching বা signaling আলাদা service
- Database read replica
- একাধিক TURN region
- Group voice room (তখন SFU লাগবে)

---

### 11. Build sequence

| Phase | কাজ |
|---|---|
| P0 | Decisions ও scaffold |
| P1 | UX prototype ও API contract |
| P2 | Backend foundation |
| P3 | Basic exact matching |
| P4 | Voice calling |
| P5 | Wallet ও billing (test credit) |
| P6 | Smart Matching ও Continuous Search |
| P7 | Safety, admin, QA |
| P8 | Closed beta |
| Gate | আসল টাকা ও public launch: আইন, payment অনুমোদন, 18+ যাচাই |

---

### 12. Acceptance tests

- [ ] Accept ছাড়া কোনো call শুরু হয় না
- [ ] একজন একসঙ্গে দুই call-এ যান না
- [ ] Opt-in ছাড়া দুঃখের call আসে না
- [ ] ভূমিকার অমিল থাকলে match হয় না
- [ ] Charge disclosure দুজনেই দেখেন
- [ ] 4:30 call-এ প্রতি জন ₹4.50
- [ ] Balance ঋণাত্মক বা double-spend হয় না
- [ ] Webhook replay-তে দুবার credit হয় না
- [ ] Admin call শুনতে বা phone number দেখতে পারেন না
- [ ] Smart Matching চুপচাপ filter বদলায় না
- [ ] Cancel করলে search সঙ্গে সঙ্গে থামে


---

# PART 3 — LAYOUT ও DESIGN SYSTEM

**নির্বাচিত নকশা:** Dark Glow (`docs/design/dark-glow.html`), ফোনের জন্য, লোগোর মতো নীল–বেগুনি glow।

## 3.1 রং
| ভূমিকা | মান (prototype থেকে) |
|---|---|
| Background | গাঢ় navy `#07103A` |
| Primary নীল | `#1D5CFF`, `#2F7BFF`, `#1746CC` |
| Cyan highlight | `#2BE3E8`, `#22C9F2` |
| Violet | `#5B3DF5`, `#9A7BFF` |
| Magenta accent | `#C62BE8`, `#D02BF0` |
| লেখা | সাদা `#FFFFFF`; গৌণ লেখা `#4A5280` |

Agent-কে বলুন সব মান `design_system/` token হিসেবে রাখতে; code-এ ছড়ানো নয়।

## 3.2 লেখা (typography)
- **বাংলা:** Anek Bangla; **হিন্দি:** Devanagari font (Noto Sans Devanagari বা Anek Devanagari); **English:** Anek Latin বা system sans। সব font app-এর ভেতরে bundle।
- আকার: প্রধান শিরোনাম 27–36px, বিভাগ 19–22px, সাধারণ লেখা 16–19px; incoming call-এ নাম 42px।
- লাইনের উচ্চতা বড় রাখা হয়েছে (বাংলা/হিন্দি মাত্রা কাটা না পড়তে)।

## 3.3 আকার ও আচরণ
- কোণ বড় ও গোল: সাধারণত 20–32px radius।
- মূল বোতাম নিচে, এক হাতে নাগালে। Safe-area মানতে হবে।
- অর্থ শুধু রঙে নয়: আইকন ও লেখা সঙ্গে থাকবে।
- Help সবসময় এক tap দূরে; balance শূন্য হলেও কাজ করবে।
- লম্বা হিন্দি/English লেখায় card বা বোতাম ভাঙবে না।
- Dark mode মূল; light mode পরে সিদ্ধান্ত।

## 3.4 Screen তালিকা (prototype অনুযায়ী)
| # | Screen | মূল শিরোনাম | মূল উপাদান |
|---|---|---|---|
| 1 | Welcome | কথা বলুন, মন খুলে | লোগো, ভাষা বাছাই, শুরু |
| 2 | নাম | আপনাকে কী নামে ডাকব? | Display name, বয়স ঘোষণা |
| 3 | Home | আজ কেমন কথা বলতে চান? | Mood card ও ভূমিকা: "আপনি কী করবেন?" |
| 4 | Filters | কেমন মানুষ খুঁজছেন? | কথার ধরন, ভূমিকা, ভাষা, বয়স, কার সঙ্গে |
| 4A | পরামর্শ | পরামর্শ নেব / দেব | সামাজিক ও পারিবারিক বিষয়, “পেশাদার নন” নোট, 112 |
| 5 | Searching | এমন একজনকে খুঁজছি… | Animation, Cancel |
| 6 | Outgoing | {{ নাম }} কল করা হচ্ছে | Cancel |
| 7 | Incoming | বড় নাম | Mood ও ভূমিকা দেখানো, Accept / Decline |
| 8 | Active call | নাম, timer | Mute, speaker, End, Report, কম balance সতর্কতা |
| 9 | কল শেষ | কথা শেষ হলো / কেমন লাগল? | Feedback, "আবার কথা বলতে চাই", Help |
| 10 | ইতিহাস | ইতিহাস | Call list |
| 11 | পছন্দের মানুষ | পছন্দের মানুষ | Favourites, "উত্তরের অপেক্ষায়" |
| 12 | ওয়ালেট | ওয়ালেট / লেনদেন | Balance, test credit, লেনদেন |
| 13 | সেটিংস | সেটিংস | **ভাষা (বাংলা / हिन्दी / English)**, mood opt-in, খরচ-সীমা, block, account |
| 14 | Help | মন খুব খারাপ লাগছে? | Tele-MANAS 14416, 112 |
| 15 | কলে সমস্যা | কলে সমস্যা হয়েছে? | Report, block |

## 3.5 ভাষা ও লেখার সতর্কতা
- Prototype-এ লেখা বাংলায়। বাংলা, হিন্দি, English প্রতিটির জন্য আলাদা ARB file।
- প্রোটোটাইপে অন্য ব্যবহারকারীর লিঙ্গ ঘিরে placeholder আছে। হিন্দিতে ক্রিয়া লিঙ্গভেদী, তাই **লিঙ্গ-নিরপেক্ষ বাক্য** (যেমন "কলে সমস্যা হয়েছে?") ব্যবহার করুন; অন্যের লিঙ্গ আবশ্যিকভাবে দেখাবেন না।
- আবেগ, Help, টাকা ও আইনের লেখা native ব্যক্তি দিয়ে পড়াতে হবে।

## 3.6 Design-এর পরবর্তী কাজ
- Active call ও Incoming screen-এ ডিভাইসের আসল test।
- তিন ভাষায় প্রতি screen-এর screenshot (`docs/design/shots/`)।
- Light mode, বড় ফন্ট (accessibility) ও ছোট স্ক্রিন যাচাই।

---

# PART 4 — সিদ্ধান্ত ও BUILD PLAN

## 4.1 চূড়ান্ত সিদ্ধান্ত
| # | বিষয় | সিদ্ধান্ত |
|---|---|---|
| D1 | 18+ যাচাই | Self-declaration শুধু test-এ; আসল যাচাই real-money gate ও public launch-এর শর্ত |
| D2 | Recovery | Passkey + recovery codes; wallet balance হারানোর সতর্কতা UI-তে |
| D3 | Reserve | Test-এ 100 paise প্রতি জন; call চলাকালে extend; কোনো wallet না পারলে call শেষ |
| D4 | Minimum | 100 paise শুধু শুরুর gate; minimum charge নেই; শুধু actual connected seconds |
| D5 | Connect balance | 100 paise |
| D6 | Reconnect grace | 20 সেকেন্ড, grace-এর সময় billable নয় |
| D7 | Rounding | Total connected seconds থেকে একবার floor |
| D8 | Rate config | DB-তে versioned rate table |
| D9 | Payment | শুধু test credit |
| D10 | Gender ও location | Gender ঐচ্ছিক; location শুধু শহর/জেলা |
| D11 | Mood | Hard filter; দুঃখের call-এ receiver opt-in **বাধ্যতামূলক** |
| D12 | Listener pay | বর্তমান নিয়ম, beta-তে মেপে সিদ্ধান্ত |
| D13 | WebSocket | NestJS WSS gateway |
| D14 | Flutter state | Riverpod |
| D15 | ORM | Prisma |
| D16 | অ্যাপের ভাষা | বাংলা, हिन्दी, English; পুরো অ্যাপ বদলায়; কথা বলার ভাষা আলাদা |
| D18 | পরামর্শ ফিচার | অনুমোদিত: সামাজিক ও পারিবারিক সাধারণ মত; “পেশাদার নয়” নোট; দায় অস্বীকার (আইনজীবী যাচাই করবেন); বিপদে 112 |
| D19 | “একা লাগছে” mood | অনুমোদিত; দুঃখের মতোই receiver opt-in |
| D17 | State | Blueprint-এর 7-state presence; call state CREATED→SETTLED সঙ্গে CANCELLED ও FAILED |

## 4.2 Phase ক্রম
| Phase | কাজ |
|---|---|
| P0 | Decisions ও scaffold |
| P1 | UX prototype (Dark Glow, তিন ভাষা) ও API contract |
| P2 | Backend foundation |
| P3 | Basic exact matching |
| P4 | Voice calling |
| P5 | Wallet ও billing (test credit) |
| P6 | Smart Matching ও Continuous Search |
| P7 | Safety, admin, QA |
| P8 | Closed beta |
| Gate | আসল টাকা ও public launch: আইন, payment অনুমোদন, 18+ যাচাই |

## 4.3 AI agent-এর নিয়ম
- কোনো phone number নয়; audio record নয়; টাকা শুধু integer paise ও server-side।
- শুধু test credit; secret কখনো code-এ নয়।
- এক phase শেষ করে থামা; test চালিয়ে আসল output দেখানো; না চালালে সৎভাবে বলা।

## 4.4 এখনো খোলা প্রশ্ন (সংশ্লিষ্ট phase-এর আগে ঠিক করুন)
*২০২৬-১২-২৪-এ হালনাগাদ। যেগুলোর মীমাংসা হয়েছে, পাশে লেখা আছে।*
- Billing যাচাই: client heartbeat বনাম TURN allocation log (P4–P5). **আংশিক:** দুই ফোনের audio packet-এর হিসাব মেলানো হয় (`0014`, 0.9.13)। TURN-এর byte দিয়ে মেলানো Cloudflare TURN চালুর সঙ্গে হবে।
- TURN log-এ IP: কী থাকবে ও কতদিন (P4). এখন কোম্পানির TURN (Metered) চলে, তাদের log আমাদের হাতে নেই। নিজের coturn বসালে সিদ্ধান্ত লাগবে।
- ~~Redis queue key-তে location, বয়স, gender-এর স্থান (P3)~~ Redis ব্যবহার হয়নি; matching পুরোটা Supabase-এর PostgreSQL-এ।
- ~~Call foreground service-এর native Kotlin অংশ (P4)~~ হয়েছে: `CallService.kt` (microphone ধরনের foreground service)।
- আত্মক্ষতি report-এর escalation flow (P7)
- Retention মেয়াদ, grievance SLA, Admin web stack. **আংশিক:** পুরোনো match-এর সারি ৭ দিনে, recovery চেষ্টা ও কলের signal ১ দিনে মোছে (`0013`)। Admin পাতা একটা static HTML (`admin/index.html`), এখনো কোথাও চালু নয়। Play Store-এর ঘোষণা (Data safety, Content rating, Target audience 18+, foreground service) Play Console-এ ভরা হয়েছে।
- ADR ও DPDP তারিখ আইনজীবীকে দিয়ে নিশ্চিত করানো
- Table নাম একীভূত করা (`call_sessions` বনাম `calls` ইত্যাদি): Part 2-এর নামকে ধরুন, P2-তে ADR করুন

## 4.5 কোডের বর্তমান অবস্থা: 0.9.14+24 (২০২৬-১২-২৪)

**Phase:** P0 থেকে P7-এর মূল কাজ হয়েছে। P8 (closed beta) শুরুর মুখে: Play Console-এ অ্যাপ খোলা, Internal testing-এর জন্য সই করা AAB তৈরি। Gate (আসল টাকা, public launch) এখনো বন্ধ।

**কী আছে** (কোনটা আসল ফোনে পরীক্ষিত, তা `docs/HANDOFF.md`-এর "Proved on real phones" অংশে)
- ফোন নম্বর ছাড়া account (anonymous sign-in), CAPTCHA (Cloudflare Turnstile), recovery code দিয়ে অন্য ফোনে account আনা।
- Mood, ভূমিকা, ভাষা, বয়স ও gender মিলিয়ে matching; Smart Matching (শুধু অনুমতি দেওয়া filter বাড়ে) ও Continuous Search।
- আসল ভয়েস কল (WebRTC, TURN relay, relay only), অ্যাপ বন্ধ থাকলেও push-এ রিং, স্ক্রিন বন্ধে কল চালু রাখা (foreground service), Bluetooth ও speaker।
- টাকা কাটা শুধু test credit-এ, দুজনেরই, শুধু দুই ফোনে আওয়াজ থাকার সময়; audio packet-এর হিসাব মিলিয়ে দেখা।
- Block, report (জরুরি "under 18" সহ), account মোছা, super admin-এর account মোছা।
- Crash report (Crashlytics, বন্ধ করা যায়)। Privacy, Terms ও Delete account পাতা `akikto.github.io/VOXORA`-তে (English, version `2026-12-23`)।
- প্যাকেজ `com.tiston.voxora`; Play App Signing, upload key মালিকের কাছে।

**এখনো বাকি (বিস্তারিত ও ক্রম `docs/HANDOFF.md`-এ)**
1. অচেনা মানুষ আসার আগে বড় TURN (Cloudflare বা বড় প্ল্যান)। এখন Metered-এর ৫০০ MB trial।
2. Admin পাতা চালু করা ও প্রথম super admin বানানো।
3. Google reviewer একা থাকলে কাকে কল করবেন তার ব্যবস্থা।
4. Terms ও Privacy আইনজীবীকে দেখানো; Grievance Officer-এর নাম; হিন্দি ও বাংলায় আইনি লেখা।
5. হিন্দি ও English লেখা native ব্যক্তি দিয়ে পড়ানো; pseudo-locale test।
6. Location বাছাই (D10), icebreaker, passkey (D2-এর বাকি অর্ধেক)।
7. দুজন একসঙ্গে খুঁজলে মেলানো (এখন একজনকে Online থাকতে হয়)।
8. আত্মক্ষতি report-এর escalation flow।
9. Crash report Firebase console-এ পৌঁছানো নিশ্চিত করা।
10. Gate: আসল টাকা, payment অনুমোদন, আসল 18+ যাচাই।

## 4.6 সংস্করণের ইতিহাস

*নিচের অংশ সেই সময়ের লেখা। কোনো "বাকি" লাইন এখনকার অবস্থা নয়; এখনকার অবস্থা উপরের 4.5-এ।*

### 0.2.0 (P1 prototype)

**কী আছে:** Dark Glow নকশার ১৭টি screen, তিন ভাষা, নমুনা তথ্যের `DemoServer`, GitHub Actions-এ APK ও প্রতিটি screen-এর ছবি, টাকা, matching, সম্মতি ও ভাষার test।
**কী নেই:** আসল backend, আসল call, আসল টাকা। অ্যাপ বন্ধ করলে ভাষাসহ কিছুই জমা থাকে না।
**যাচাই:** Flutter চালিয়ে test পাস করা হয়নি। GitHub Actions-এর ফলাফলই প্রমাণ।

**0.2.0-তে মেলানো হয়েছে**
- **D14:** Riverpod।
- **D16:** বাংলা, हिन्दी, English। Welcome ও Settings-এ বাছাই, restart ছাড়া বদল, কথা বলার ভাষা আলাদা। সব লেখা ARB file-এ; কোনো key বাদ গেলে build থামে। `রিয়াকে`, `রিয়ার` ধরনের রূপ বাদ।
- **D11, D19:** দুঃখ ও একা লাগার call শুধু সম্মতি দিলে আসে; caller-এর দিকেও শুধু সম্মত মানুষের সঙ্গে match হয়।
- **D18:** “পেশাদার নয়” নোট, 112, পরামর্শ দেওয়ার আলাদা সম্মতি।
- **D5:** 100 paise ছাড়া call শুরু হয় না।
- ভূমিকা, ভাষা, বয়স ও gender মিলিয়ে match। কাউকে না পেলে অ্যাপ জিজ্ঞেস করে, নিজে বদলায় না।
- Outgoing, “কলে সমস্যা” ও ব্লক তালিকা আলাদা screen। এক tap-এ End + Block + Report।
- ২ মিনিট ও ৩০ সেকেন্ডের সতর্কতা (লেখা; শব্দ P4-এ)। দুঃখের call-এর পরে “এখন কেমন লাগছে?” ও Help।
- Account মোছা, balance হারানোর সতর্কতাসহ।

**এখনো বাকি**
1. হিন্দি ও English লেখা native ব্যক্তি দিয়ে পড়ানো, বিশেষত Help, টাকা ও পরামর্শের অংশ।
2. Terms, Privacy ও consent notice-এর তিন ভাষার আসল লেখা।
3. Pseudo-locale test।
4. Location বাছাই (D10), Smart Matching ও Continuous Search (P6), icebreaker।
5. বাছা ভাষা ও পছন্দ ফোনে জমা রাখা।
6. `docs/design/dark-glow.html` নতুন করে export করা; আগেরটিতে পরামর্শের পাতা নেই।
7. Release signing key ও package ID (`com.voxora.voxora`) চূড়ান্ত করা। *(0.9.14-এ হয়েছে: `com.tiston.voxora`, upload key ও Play App Signing।)*

**0.6.0 (P2: Backend ও লগইন)**
- `supabase/migrations/0003_accounts_and_wallet.sql`: ফোন ছাড়া profile, 18+ ও terms version-এর রেকর্ড, test credit-সহ wallet ও অপরিবর্তনীয় ledger, কলের ইতিহাস, favourite, account মোছা। `supabase/tests/40_accounts_test.sql` পাস করেছে (PostgreSQL 16-এ চালানো)।
- অ্যাপে `Backend` ফাঁক: `SupabaseBackend` (anonymous sign-in) ও `DemoBackend` (ঠিকানা না দিলে preview)। সেটআপে নিজের বয়স জিজ্ঞেস করা হয়, কারণ matching তা দেখে।
- **বাকি:** মানুষ খোঁজা ও incoming কল (P3, `demo_server.dart` এখনো এটুকু চালায়), আসল voice (P4), টাকা কাটা ও `can_afford_call()` (P5)। Recovery code (D2-এর অর্ধেক) 0.9.10-এ লেখা হয়েছে (`0012`, `recover-account`); passkey এখনো হয়নি।
- **যাচাই:** Dart অংশ Flutter-এ চালিয়ে দেখা হয়নি (এই পরিবেশে Flutter নেই)। GitHub Actions-এর ফলাফলই প্রমাণ।

**0.7.0 (P3: আসল matching)**
- `0004_live_matching.sql`: `sync_matching()` (অ্যাপের poll ও heartbeat), নিজে থেকে চলা sweeper, আসল `can_afford_call()`, favourite-কে কল, push-এর outbox, ৬০ সেকেন্ড সাড়াহীন কল বন্ধ, deadlock এড়াতে matching-এর lock।
- অ্যাপে `MatchingApi`: খোঁজা, রিং, ধরা, কাটা ও কলের শুরু-শেষ server থেকে। `DemoServer` এখন শুধু অফলাইন preview।
- Push: payload-এ শুধু request ID; নাম বা mood নেই (Part 2, ধারা 3)। Full-screen intent ব্যবহার করা হয়নি, তাই ওই Play Store নিয়ম এখনো লাগে না।
- সেটিংসে ঐচ্ছিক নিজের লিঙ্গ (D10; এটা ছাড়া "কার সঙ্গে" বাছাই কাজ করত না) ও "পরামর্শ দিতে চান এমন মানুষের কল"।
- ঠিক করা হয়েছে: 0.6.0-এর `setup_screen.dart`-এর compile error; server-এ নাম বদল জমা না হওয়া; রিং শুরুর মুহূর্তে বাতিল চাপলে server error।
- **D13 থেকে আলাদা:** WebSocket gateway-র বদলে Supabase-এ ২ থেকে ৩ সেকেন্ডের poll। Beta-র জন্য যথেষ্ট; P4-এর signaling-এর সময় আবার দেখা হবে।
- **বাকি:** দুজন একসঙ্গে *খুঁজলে* তাঁদের মেলানো হয় না, একজনকে Online থাকতে হয়। অ্যাপ খোলা অবস্থায় রিং-এর শব্দ নেই (P4)। সাসপেন্ড করলে চলমান কল থামে না (P4)। Location বাছাই (D10) নেই। Anonymous sign-in-এ CAPTCHA অ্যাপে বসানো নেই (P8-এর আগে)।
- **যাচাই:** database-এর ৩৫২টা পরীক্ষা ও ২০ ফোনের stress test PostgreSQL 16-এ পাস। Push function-এর ৫টা পাস। Dart-এর ১৪৪টা logic test পাস, পুরো অ্যাপ Flutter 3.50.3-এর source দিয়ে type-check করা। দুটো অ্যাপ-state আসল database দিয়ে একে অপরকে কল করেছে। **করা হয়নি:** `flutter test`-এর স্ক্রিনের পরীক্ষা, APK build, আসল ফোন ও আসল Firebase।

**0.9.0 (P5: Wallet ও billing, শুধু test credit)**
- `0006_billing.sql`: versioned দাম (D8), দুজনের ₹1 reserve ও কল চলাকালে বাড়ানো (D3), শুধু সংযুক্ত সময়ের টাকা (D4, D6), শেষে একবার floor (D7), কল শেষের একই transaction-এ একবার settlement, টাকা বা দৈনিক সীমা ফুরোলে কল শেষ, test credit (D9), refund ও দাম বদল audit log-সহ, হিসাব মেলানোর পরীক্ষা।
- Heartbeat থামলে billing থামে (Part 2, ধারা 6): কোনো ফোন ১২ সেকেন্ডের বেশি চুপ থাকলে তার শেষ জানান পর্যন্তই গোনা হয়।
- অ্যাপে: কলের আগে দাম ও আনুমানিক মিনিট, কল চলাকালে আনুমানিক খরচ ও ২ মিনিট / ৩০ সেকেন্ডের সতর্কতা, শেষে server-এর আসল হিসাব। দাম আর কোডে বাঁধা নেই।
- গোপনীয়তা: অন্যজনের balance বা তাঁর টাকা শেষ হওয়ার কথা অ্যাপ কখনো পায় না।
- **বাকি:** আসল টাকা (Gate)। TURN allocation log দিয়ে সময় মেলানো (4.4-এর খোলা প্রশ্ন)। Settlement-এর notification outbox নেই; অ্যাপ poll করেই জানে।
- **যাচাই:** database-এর ৫১৮টা পরীক্ষা PostgreSQL 16-এ পাস, তার মধ্যে ১৬ ফোনের একসঙ্গে টাকা কাটার পরীক্ষা। Admin পাতা নমুনা তথ্য দিয়ে browser-এ চালানো। **করা হয়নি:** Dart compile, `flutter analyze`, `flutter test`, APK build ও আসল ফোন। GitHub Actions-এর ফলাফলই প্রমাণ।

**0.9.1 ও 0.9.2 (আসল server-এ প্রথম চালানোর পরে)**
- 0.9.1: server "না" বললে আর ইন্টারনেটের দোষ বলা হয় না; লাইনে চাপলে কারিগরি কারণ দেখায়।
- 0.9.2: `0007_supabase_where_rule.sql`। `sweep_matching()`-এ `WHERE` ছাড়া একটা `UPDATE` ছিল, Supabase-এর safeupdate সেটা আটকে দিত, তাই প্রতিটা poll ব্যর্থ হতো। ৫১৯টা database পরীক্ষা safeupdate চালু রেখেও পাস।

**0.9.3 (কল ভরসা করার মতো করা)**
- কল কাটা, ধরা, খোঁজা বন্ধের বোতাম সব মাপের ফোনে পর্দার নিচে স্থির (`ScreenBody.pinned`)।
- `CallService`: স্ক্রিন বন্ধ থাকলেও মাইক্রোফোন ও কল চলে (foreground service, type microphone)। Notification-এ কারো নাম থাকে না। Play Console-এ এর ব্যাখ্যা দিতে হবে।
- `Ringer`: অ্যাপ খোলা থাকলে ফোনের নিজের ringtone বাজে। Silent, vibrate ও do not disturb মানা হয়।
- ICE restart: সংযোগ হারালে caller ২ সেকেন্ড পরে ও তারপর প্রতি ৬ সেকেন্ডে নতুন পথ খোঁজে, নতুন TURN password দিয়ে। `0008_reconnecting.sql`।

**0.9.4 (audit-এর পরে)**
- `0009_names_and_speed.sql`: ডাকনামে ৫টার বেশি সংখ্যা, শুধু অদৃশ্য অক্ষর বা "voxora" চলে না। `profiles` টেবিলে সরাসরি লেখার অনুমতি নেই। ১,০০,০০০ পুরোনো কল ও ১০০০ জন খালি থাকলে একটা search ৫.৮ সেকেন্ড থেকে ০.০৬ সেকেন্ডে নেমেছে।
- সেভ না হওয়া বদল (block, report, favourite, সেটিংস) পর্দায় জানানো হয়, আর server সাড়া দিলে নিজে থেকেই আবার যায়।
- নেট ছাড়া অ্যাপ খুললে আগের অ্যাকাউন্ট প্রতি ৫ সেকেন্ডে আবার খোঁজা হয়।
- Admin পাতা: একটাই library, নির্দিষ্ট fingerprint-এ; তথ্য যায় শুধু Supabase-এ (CSP)।
- `build.yml`: `TEST_KEYSTORE_BASE64` secret থাকলে সব টেস্ট APK একই চাবিতে সই হয়।

**0.9.5 (Cloudflare TURN, মালিকের অনুমোদন ২০২৬-১২-২০)**
- `0010_managed_relay.sql` ও Edge Function `call-servers`: Cloudflare-এর কাছ থেকে প্রতি কলে অল্প সময়ের TURN password। গোপন token শুধু Supabase-এর secret-এ। Cloudflare-কে ব্যবহারকারীর কোনো পরিচয় পাঠানো হয় না।
- Password পায় শুধু চলমান কলের দুজন, এক কলে সর্বোচ্চ ২০০ বার।
- নিজের coturn-এর পথও আগের মতোই চলে।

**0.9.6 (Bluetooth, মালিকের অনুমোদন ২০২৬-১২-২১)**
- Bluetooth জোড়া থাকলে speaker চাপলেও আওয়াজ আসছিল না। এখন কলের বোতাম দেখায় আওয়াজ কোথায় যাচ্ছে (Bluetooth, Headphones, Phone, Speaker), আর চাপলে পরেরটায় যায়।
- Speaker আর কানের speaker Android-কে সরাসরি বলা হয় (`SoundRoute.kt`), তাই Bluetooth-এর অনুমতি না দিলেও কাজ করে।
- Android 12+ এ Bluetooth-এর অনুমতি একবারই চাওয়া হয়: online হলে বা খোঁজা শুরু করলে।

**0.9.7**
- 0.9.6 মালিকের ফোনে পরীক্ষিত: Bluetooth ও Speaker দুটোতেই কথা শোনা গেছে।
- Microphone আর Bluetooth-এর অনুমতি এখন একসাথে, একবার, home পর্দায় কলের আগেই চাওয়া হয়। কলের মুহূর্তে দুটো প্রশ্ন একসাথে এলে Android একটা ফেলে দিতে পারে।

**0.9.8**
- আওয়াজ না জুড়লে টাকা কাটে না: ফোন "connected" বলে শুধু তখনই, যখন অপর ফোনের আওয়াজের packet সত্যিই আসছে। ৩ সেকেন্ড packet না এলে আবার "reconnecting", তখন server-এর ঘড়ি থামে। Earbud-এ আওয়াজ গেলে কেউ শুনছে কি না, app সেটা বুঝতে পারে না।

## 4.7 অনুমোদন

D18 (পরামর্শ ফিচার) ও D19 (“একা লাগছে” mood) অনুমোদিত; উপরের তালিকায় আছে।
