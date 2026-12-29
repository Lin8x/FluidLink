#!/usr/bin/env bash
# Screen sharing with the real app on the one connected emulator or phone (see
# test/device/share_e2e_test.dart). Needs a debug APK: flutter build apk --debug
set -uo pipefail
cd "$(dirname "$0")/.."
serial=${1:-$(adb devices | awk 'NR>1 && $2=="device" {print $1; exit}')}
export FL_E2E_SERIAL=$serial SHOTS=out/shots
mkdir -p "$SHOTS"
adb -s "$serial" install -r build/app/outputs/flutter-apk/app-debug.apk
adb -s "$serial" logcat -c
flutter test test/device/share_e2e_test.dart
code=$?
adb -s "$serial" logcat -d > "$SHOTS/logcat.txt"
# A picture out of the video, to see that it really is the phone's screen.
if [[ -s $SHOTS/video.h264 ]] && command -v ffmpeg > /dev/null; then
  ffmpeg -loglevel error -y -f h264 -i "$SHOTS/video.h264" -vf "select=not(mod(n\,40)),scale=270:-2,pad=600:600,tile=6x3" -frames:v 1 "$SHOTS/video.png" || code=1
fi
if ((code)); then
  grep -E "FluidLink|AndroidRuntime|flutter " "$SHOTS/logcat.txt" | tail -60
fi
exit $code
