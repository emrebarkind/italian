#!/usr/bin/env bash
# Single pre-commit gate: app, cms, functions and tools.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# Homebrew OpenJDK is keg-only; expose it for the Firestore emulator.
if [ -d /opt/homebrew/opt/openjdk/bin ]; then PATH="/opt/homebrew/opt/openjdk/bin:$PATH"; fi

echo "==> app: flutter analyze"
(cd "$ROOT/app" && flutter analyze)

echo "==> app: flutter test"
(cd "$ROOT/app" && flutter test)

echo "==> cms: npm test"
npm --prefix "$ROOT/cms" test

echo "==> functions: typecheck"
npm --prefix "$ROOT/functions" run typecheck

echo "==> functions: tests (Firestore emulator)"
if command -v java >/dev/null 2>&1 && java -version >/dev/null 2>&1; then
  (cd "$ROOT" && npx -y firebase-tools@16.0.1 emulators:exec --project demo-viaggio --only firestore "npm --prefix functions test")
else
  echo "SKIP firestore rules tests (no java)"
fi

echo "==> cost-report: typecheck"
npm --prefix "$ROOT/tools/cost-report" run typecheck

echo "==> cost-report: tests"
npm --prefix "$ROOT/tools/cost-report" test

echo "==> content: typecheck"
npm --prefix "$ROOT/tools/content" run typecheck

echo "==> content: tests"
npm --prefix "$ROOT/tools/content" test

echo "All checks passed."
