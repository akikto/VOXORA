# TURN server বসানো (কলের আওয়াজের জন্য)

দুটো পথ: **Cloudflare-এর TURN** (দেখাশোনা লাগে না, পরামর্শ) অথবা **নিজের coturn** (নিচে)।

## পথ ক: Cloudflare

1. Cloudflare dashboard → **Realtime → TURN Server → Create**। **Turn Token ID** আর **API Token** copy করুন। API Token গোপন: অ্যাপে, GitHub-এ বা chat-এ দেবেন না।
2. Supabase → **Edge Functions → Secrets**: `TURN_KEY_ID` (Turn Token ID) ও `TURN_KEY_API_TOKEN` (API Token)।
3. Supabase → **Edge Functions**-এ `call-servers` নামে function বানিয়ে `supabase/functions/call-servers/index.ts`-এর পুরো লেখা বসিয়ে deploy করুন। **Verify JWT with legacy secret** বন্ধ রাখুন: কে চাইছে সেটা database নিজে দেখে (`relay_ticket`)।
4. Browser-এ `https://<project>.supabase.co/functions/v1/call-servers` খুললে `{"secrets_set":true}` দেখাবে।
5. SQL Editor-এ `0010_managed_relay.sql`, তারপর দুই ফোনে 0.9.5 বা নতুন অ্যাপ বসিয়ে চালু করুন:

```sql
update public.call_config set value = 'cloudflare' where key = 'relay_provider';
update public.call_config set value = 'true' where key = 'relay_only';
```

বন্ধ করতে `relay_provider` আবার `''` করুন। Password ৬ ঘণ্টা চলে (`relay_ttl_seconds`), একটা কল তার বেশি চলে না। সমস্যা হলে function-এর **Logs** দেখুন: `cloudflare answered 401` মানে token ভুল।

## টেস্টের জন্য: Metered (কার্ড ছাড়া মাসে ৫০০ MB, কার্ড দিলে ২০ GB)

Cloudflare কার্ড চায়, তাই এখন এটা দিয়ে শুরু। উপরের ধাপগুলোই, শুধু ১ ও ২ বদলে:

1. <https://dashboard.metered.ca/signup?tool=turnserver>-এ account খুলে **TURN Server → Add Credential**।
2. Supabase secret `METERED_URL`: `https://<app>.metered.live/api/v1/turn/credentials?apiKey=<key>`

- চালু করার SQL একই। `relay_provider`-এর মান `'cloudflare'` মানে এখানে "password আনবে `call-servers`"; কোন কোম্পানি, সেটা ঠিক হয় secret দেখে।
- **সীমা:** সব কল একই password ব্যবহার করে, সেটা নিজে থেকে শেষ হয় না। কেউ বের করে নিলে ফ্রি GB ফুরিয়ে দিতে পারে। অচেনা মানুষকে অ্যাপ দেওয়ার আগে Cloudflare-এ যান।
- Cloudflare-এ যেতে `TURN_KEY_ID` ও `TURN_KEY_API_TOKEN` বসালেই হয়, অ্যাপ বদলাতে হয় না।

## পথ খ: নিজের coturn

দুই ফোনের মাঝে আওয়াজ পাঠাতে TURN server লাগে। এখানে coturn ধরা হয়েছে। VOXORA ডিফল্টে **relay only** চালায়, মানে কেউ কারো IP ঠিকানা দেখে না, আর সব আওয়াজ আপনার server দিয়ে যায়। এক কলে প্রায় ৮০ kbps লাগে, তাই ছোট VPS-এ কয়েকশো একসঙ্গে চলে।

## ১. Server

- একটা Linux VPS, public IP ও একটা domain (যেমন `turn.example.com`)।
- Firewall-এ খুলুন: `3478` (UDP ও TCP), `443` (TCP, TLS; যেসব নেটওয়ার্ক বাকি সব আটকায় তাদের জন্যও চলে), আর UDP `49152-65535`। `443`-এ আর কোনো ওয়েব server চালাবেন না।
- TLS-এর জন্য domain-এর certificate নিন (`certbot`)।

## ২. Secret বানানো

```
openssl rand -hex 32
```

এটাই secret। **কাউকে দেবেন না, অ্যাপে বা GitHub-এ রাখবেন না।**

## ৩. coturn config (`/etc/turnserver.conf`)

```
listening-port=3478
tls-listening-port=443
fingerprint
use-auth-secret
static-auth-secret=<উপরের secret>
realm=turn.example.com
cert=/etc/letsencrypt/live/turn.example.com/fullchain.pem
pkey=/etc/letsencrypt/live/turn.example.com/privkey.pem
min-port=49152
max-port=65535

# শুধু বাইরের ঠিকানায় relay, কখনো আপনার নিজের নেটওয়ার্কে নয়
no-multicast-peers
denied-peer-ip=0.0.0.0-0.255.255.255
denied-peer-ip=10.0.0.0-10.255.255.255
denied-peer-ip=100.64.0.0-100.127.255.255
denied-peer-ip=127.0.0.0-127.255.255.255
denied-peer-ip=169.254.0.0-169.254.255.255
denied-peer-ip=172.16.0.0-172.31.255.255
denied-peer-ip=192.0.0.0-192.0.0.255
denied-peer-ip=192.168.0.0-192.168.255.255

no-cli
no-tcp-relay
user-quota=4
total-quota=2000
```

`user-quota` ও `total-quota` বদলানো যায়। **Log:** coturn ডিফল্টে IP ঠিকানা লেখে। কতদিন রাখা হবে সেটা আইনি সিদ্ধান্ত (মূল document-এর খোলা প্রশ্ন); ততদিন log বন্ধ বা ছোট মেয়াদে ঘোরান।

## ৪. Supabase-এ ঠিকানা বসানো

SQL Editor-এ (নিজের domain ও secret দিন):

```sql
update public.call_config set value = 'turn:turn.example.com:3478?transport=udp,turn:turn.example.com:3478?transport=tcp,turns:turn.example.com:443?transport=tcp' where key = 'turn_urls';
update public.call_config set value = '<উপরের secret>' where key = 'turn_secret';
-- 'true': কেউ কারো IP দেখে না (ডিফল্ট). 'false': সরাসরি সংযোগও চলে, তখন stun_urls দিন
update public.call_config set value = 'true' where key = 'relay_only';
```

## ৫. পরীক্ষা

দুই ফোনে কল করুন। কল ধরার পর কয়েক সেকেন্ডে ঘড়ি চলতে হবে। না চললে ৪৫ সেকেন্ড পর কল নিজে শেষ হবে। কারণ খুঁজতে: ফায়ারওয়াল, certificate, আর `turn_urls`-এ বানান।

## TURN ছাড়া শুধু নিজের দুই ফোনে পরীক্ষা

```sql
update public.call_config set value = 'stun:stun.l.google.com:19302' where key = 'stun_urls';
update public.call_config set value = 'false' where key = 'relay_only';
```

দুই ফোন একই Wi-Fi-তে রাখুন। **অচেনা মানুষকে অ্যাপ দেওয়ার আগে `relay_only` আবার `'true'` করুন**, নইলে দুজন একে অন্যের IP ঠিকানা পান।

## Secret বদলানো

coturn-এ নতুন secret-এর `static-auth-secret=` লাইন **যোগ** করুন (পুরোনোটা রেখে), coturn restart করুন, তারপর `call_config`-এ নতুন secret বসান। এক ঘণ্টা পরে পুরোনো লাইনটা মুছুন। তাতে চলমান কল কাটে না।

## জানা সীমা

- Relay only মানে সব আওয়াজ আপনার server-এর bandwidth খায়। খরচ ধরে রাখুন।
- ফোন Wi-Fi থেকে মোবাইল ডেটায় গেলে অ্যাপ নিজে নতুন পথ খোঁজে (ICE restart)। ২০ সেকেন্ডে না ফিরলে কল শেষ।
