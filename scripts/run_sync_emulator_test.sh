#!/usr/bin/env bash
#
# Runs the two-client convergence test (integration_test/sync_convergence_test.dart)
# against the Firebase emulators defined in firebase.json.
#
# Requirements:
#   - firebase-tools:  npm install -g firebase-tools
#   - A device/emulator target for `flutter test` (the firebase plugins use
#     platform channels, so this does NOT run on the headless Dart VM).
#
# Usage:
#   scripts/run_sync_emulator_test.sh
#
# `emulators:exec` starts the emulators, runs the command, and shuts them down
# on exit (including on failure). The "demo-" project id keeps everything local
# — no real Firebase project or credentials are touched.

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_ROOT"

if ! command -v firebase >/dev/null 2>&1; then
  echo "error: firebase-tools not found. Install with: npm install -g firebase-tools" >&2
  exit 1
fi

exec firebase emulators:exec \
  --only auth,firestore \
  --project demo-fitvoice \
  "flutter test integration_test/sync_convergence_test.dart"
