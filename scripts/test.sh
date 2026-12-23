#!/usr/bin/env bash
# Unit and integration tests: linking (codes, pinned certificates, one-time codes, revoking),
# files with undo, permissions, the release-signature check, and screenshots of every window
# shape. With a phone or emulator: ./scripts/test.sh --device <adb serial>
set -euo pipefail
cd "$(dirname "$0")/.."
flutter test
if [[ "${1:-}" == "--device" ]]; then
  serial=${2:?adb serial, from adb devices}
  flutter build apk --debug
  adb -s "$serial" install -r build/app/outputs/flutter-apk/app-debug.apk
  FL_E2E_SERIAL=$serial flutter test test/device/phone_e2e_test.dart
fi
