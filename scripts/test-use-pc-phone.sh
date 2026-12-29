#!/usr/bin/env bash
# A computer's screen on the one connected emulator or phone (see test/device/use_pc_e2e_test.dart).
# Needs ffmpeg and a debug APK: flutter build apk --debug
set -uo pipefail
cd "$(dirname "$0")/.."
serial=${1:-$(adb devices | awk 'NR>1 && $2=="device" {print $1; exit}')}
export FL_E2E_SERIAL=$serial SHOTS=out/shots VIDEO=$PWD/out/pc.ivf
mkdir -p "$SHOTS"
ffmpeg -loglevel error -y -f lavfi -i testsrc2=size=1280x800:rate=20 -t 10 -pix_fmt yuv420p -c:v libvpx-vp9 -deadline realtime -cpu-used 8 \
  -lag-in-frames 0 -auto-alt-ref 0 -g 40 -b:v 3M "$VIDEO" || exit 1
adb -s "$serial" install -r build/app/outputs/flutter-apk/app-debug.apk
adb -s "$serial" logcat -c
flutter test test/device/use_pc_e2e_test.dart
code=$?
adb -s "$serial" logcat -d > "$SHOTS/logcat.txt"
if ((code)); then
  grep -E "FluidLink|AndroidRuntime|flutter |MediaCodec|CCodec" "$SHOTS/logcat.txt" | tail -80
fi
exit $code
