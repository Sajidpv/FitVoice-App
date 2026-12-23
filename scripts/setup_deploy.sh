#!/usr/bin/env bash
# Run once, on your own computer, in the project folder:
#
#   bash scripts/setup_deploy.sh path/to/service-account.json ANDROID_APP_ID
#
# Puts everything the deploy workflow needs into the GitHub repository's
# secrets. It does not make a key: create android/app/release.keystore and fill
# in android/key.properties first (docs/release.md). Needs gh, signed in with
# `gh auth login`. No password is printed.
set -euo pipefail

account="${1:?Give the service account JSON file first}"
app_id="${2:?Then the Firebase Android app ID, like 1:123:android:abc}"
props=android/key.properties

gh auth status >/dev/null 2>&1 || { echo "Run: gh auth login"; exit 1; }
grep -q '"project_id"' "$account" || { echo "$account is not a service account file."; exit 1; }
[[ "$app_id" == 1:*:android:* ]] || { echo "That is not an Android app ID: $app_id"; exit 1; }
[ -f "$props" ] || { echo "$props is missing. See docs/release.md."; exit 1; }

prop() { sed -n "s/^$1=//p" "$props" | tail -1 | tr -d '\r'; }
store_password="$(prop storePassword)"
key_password="$(prop keyPassword)"
alias="$(prop keyAlias)"
keystore="android/app/$(prop storeFile)"

for value in "$store_password" "$key_password" "$alias"; do
  if [ -z "$value" ] || [ "$value" = CHANGE_ME ]; then
    echo "Fill in storePassword, keyPassword and keyAlias in $props first."
    exit 1
  fi
done
[ -f "$keystore" ] || { echo "$keystore is missing."; exit 1; }
# Fails here, not after a 20-minute CI build, if a password is wrong.
KS_PASS="$store_password" keytool -list -keystore "$keystore" -alias "$alias" -storepass:env KS_PASS >/dev/null \
  || { echo "The store password or alias in $props does not open $keystore."; exit 1; }

base64 < "$keystore" | tr -d '\n' | gh secret set ANDROID_KEYSTORE_BASE64
printf '%s' "$store_password" | gh secret set ANDROID_STORE_PASSWORD
printf '%s' "$key_password" | gh secret set ANDROID_KEY_PASSWORD
printf '%s' "$alias" | gh secret set ANDROID_KEY_ALIAS
printf '%s' "$app_id" | gh secret set FIREBASE_ANDROID_APP_ID
gh secret set FIREBASE_SERVICE_ACCOUNT < "$account"

cat <<TEXT

Done. Keep $keystore and its passwords in a password manager, outside the
project: without them no later version can update the app.
TEXT
