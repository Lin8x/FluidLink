#!/usr/bin/env bash
# Static checks: formatting, the analyzer, and no private keys or secrets in the repo.
set -euo pipefail
cd "$(dirname "$0")/.."
dart format --output=none --set-exit-if-changed --line-length 200 lib test tool > /dev/null || { echo "Run ./scripts/format.sh"; exit 1; }
flutter analyze --no-fatal-infos
if git grep -nI -E 'BEGIN (RSA |EC |OPENSSH |DSA |PGP )?PRIVATE KEY' -- ':!scripts/lint.sh'; then
  echo "A private key is committed. Remove it." >&2
  exit 1
fi
if git ls-files | grep -E '\.(jks|keystore|p12|pfx)$|(^|/)\.env$'; then
  echo "A keystore or .env file is committed. Remove it." >&2
  exit 1
fi
echo "Lint OK"
