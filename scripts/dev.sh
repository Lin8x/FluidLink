#!/usr/bin/env bash
# Runs FluidLink with hot reload on this computer (or pass a device id: ./scripts/dev.sh <id>).
set -euo pipefail
cd "$(dirname "$0")/.."
case "$(uname)" in Linux) d=linux ;; Darwin) d=macos ;; *) d=windows ;; esac
flutter run -d "${1:-$d}"
