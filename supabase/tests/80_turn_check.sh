#!/usr/bin/env bash
# Checks the TURN password the database made against an independent HMAC
# written in Python, the way coturn works it out.
set -euo pipefail
DB="$1"
row=$(psql -At -F '|' -d "$DB" -c "select username, credential, secret from t.turn_check order by at desc limit 1")
[ -n "$row" ] || { echo "FAILED: no TURN password was made"; exit 1; }
IFS='|' read -r user cred secret <<<"$row"
want=$(python3 - "$user" "$secret" <<'PY'
import base64, hashlib, hmac, sys
user, secret = sys.argv[1], sys.argv[2]
print(base64.b64encode(hmac.new(secret.encode(), user.encode(), hashlib.sha1).digest()).decode())
PY
)
if [ "$cred" != "$want" ]; then
  echo "FAILED: TURN password differs from an independent HMAC-SHA1 ($cred vs $want)"; exit 1
fi
echo "NOTICE:  ok - the TURN password matches an independent HMAC-SHA1 computed in Python"
