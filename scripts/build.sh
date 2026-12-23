#!/usr/bin/env bash
# Builds release packages into out/ for one platform, or this computer's platform:
#   ./scripts/build.sh [linux|windows|macos|android]
set -euo pipefail
cd "$(dirname "$0")/.."
v=$(cat VERSION)
case "$(uname)" in Linux) def=linux ;; Darwin) def=macos ;; *) def=windows ;; esac
p=${1:-$def}
case "$p" in
  linux) flutter build linux --release --build-name="$v" --dart-define=FL_VERSION="$v" && bash linux/packaging/package.sh "$v" ;;
  macos) flutter build macos --release --build-name="$v" --dart-define=FL_VERSION="$v" ;;
  windows) flutter build windows --release --build-name="$v" --dart-define=FL_VERSION="$v" ;;
  android) flutter build apk --release --split-per-abi --build-name="$v" --dart-define=FL_VERSION="$v" ;;
  *) echo "Unknown platform $p"; exit 1 ;;
esac
