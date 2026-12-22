#!/usr/bin/env bash
# Single pre-commit gate. Later tasks append cms/ and functions/ checks.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

echo "==> app: flutter analyze"
(cd "$ROOT/app" && flutter analyze)

echo "==> app: flutter test"
(cd "$ROOT/app" && flutter test)

echo "==> cms: npm test"
npm --prefix "$ROOT/cms" test

echo "All checks passed."
