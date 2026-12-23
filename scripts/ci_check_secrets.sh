#!/usr/bin/env bash
# Names every secret that is missing, instead of failing on the first much later.
set -euo pipefail
missing=()
for name in "$@"; do
  [ -n "${!name:-}" ] || missing+=("$name")
done
if [ ${#missing[@]} -gt 0 ]; then
  echo "::error::Add these under Settings > Secrets and variables > Actions: ${missing[*]}. See docs/DEPLOY.md."
  exit 1
fi
if [ -n "${FIREBASE_SERVICE_ACCOUNT:-}" ] && ! printf '%s' "$FIREBASE_SERVICE_ACCOUNT" | jq -e .project_id >/dev/null 2>&1; then
  echo "::error::FIREBASE_SERVICE_ACCOUNT must be the whole JSON file, not base64."
  exit 1
fi
echo "All secrets are there."
