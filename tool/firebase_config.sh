#!/usr/bin/env bash
# Writes the Firebase settings the app needs from google-services.json, the
# file that Firebase lets you download. This does the job of Google's Gradle
# plugin, so no Gradle file has to be changed. Needs jq.
#
#   bash tool/firebase_config.sh path/to/google-services.json [package id]
set -euo pipefail
cd "$(dirname "$0")/.."
FILE="$1"
PACKAGE="${2:-com.tiston.voxora}"
OUT=android/app/src/main/res/values/voxora_firebase.xml

CLIENT=$(jq -c --arg p "$PACKAGE" \
  'first(.client[] | select(.client_info.android_client_info.package_name == $p)) // empty' "$FILE")
if [ -z "$CLIENT" ]; then
  echo "This google-services.json has no Android app named $PACKAGE." >&2
  echo "Add an Android app with that package name in the Firebase console," >&2
  echo "download google-services.json again and put it in the GOOGLE_SERVICES_JSON secret." >&2
  exit 1
fi
line() { printf '    <string name="%s" translatable="false">%s</string>\n' "$1" "$2"; }
{
  echo '<?xml version="1.0" encoding="utf-8"?>'
  echo '<resources>'
  line google_app_id "$(jq -r .client_info.mobilesdk_app_id <<<"$CLIENT")"
  line google_api_key "$(jq -r '.api_key[0].current_key' <<<"$CLIENT")"
  line gcm_defaultSenderId "$(jq -r .project_info.project_number "$FILE")"
  line project_id "$(jq -r .project_info.project_id "$FILE")"
  # Crashlytics refuses to start without a build id, which its Gradle plugin
  # would normally write. Any id that is new for each build will do.
  line com.google.firebase.crashlytics.mapping_file_id "${GITHUB_SHA:-$(cat /proc/sys/kernel/random/uuid)}"
  echo '</resources>'
} > "$OUT"
echo "Wrote $OUT"
