#!/usr/bin/env bash
# Updates packages to their newest compatible versions, runs the tests, and commits to main.
# If anything breaks, it puts pubspec.lock back and says so.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "$(git branch --show-current)" == main ]] || { echo "Switch to main first."; exit 1; }
cp pubspec.lock /tmp/fluidlink-pubspec.lock
flutter pub upgrade
if ./scripts/test.sh && ./scripts/bench.sh; then
  git add pubspec.lock
  git diff --cached --quiet || git commit -m "build(deps): update packages"
else
  cp /tmp/fluidlink-pubspec.lock pubspec.lock
  flutter pub get
  echo "The update broke something; pubspec.lock is back as it was." >&2
  exit 1
fi
