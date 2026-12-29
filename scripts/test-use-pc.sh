#!/usr/bin/env bash
# The real app being seen and used from a phone, on a virtual display on Linux (never the one in
# use) or on a Windows machine that is only for tests. See test/pc/use_pc.dart. Linux needs xvfb,
# openbox and imagemagick; ffmpeg turns the received video into pictures.
set -euo pipefail
cd "$(dirname "$0")/.."
export SHOTS=$PWD/out/shots
mkdir -p "$SHOTS"
code=0
if [[ ${OS:-} == Windows_NT ]]; then
  [[ -n ${CI:-} ]] || { echo "This moves the mouse and types: only on a test machine." >&2; exit 1; }
  flutter build windows --debug -t test/pc/use_pc.dart
  timeout 240 build/windows/x64/runner/Debug/fluidlink.exe || code=$?
  cat "$SHOTS/log.txt" || true
  # The compiler's own reporting tool stays behind and would keep the job open for good.
  taskkill //F //IM vctip.exe > /dev/null 2>&1 || true
else
  flutter build linux --debug -t test/pc/use_pc.dart
  home=$(mktemp -d)
  trap 'rm -rf "$home"' EXIT
  env -u WAYLAND_DISPLAY XDG_SESSION_TYPE=x11 HOME=$home XDG_DATA_HOME=$home/data XDG_CONFIG_HOME=$home/config LIBGL_ALWAYS_SOFTWARE=1 GDK_BACKEND=x11 \
    timeout 240 xvfb-run -a -s "-screen 0 1280x900x24" dbus-run-session -- bash -c 'openbox & sleep 1; build/linux/x64/debug/bundle/fluidlink' || code=$?
fi
if [[ -s $SHOTS/got.ivf ]] && command -v ffmpeg > /dev/null; then
  ffmpeg -loglevel error -y -sseof -1 -i "$SHOTS/got.ivf" -update 1 "$SHOTS/got-last.png" || ffmpeg -loglevel error -y -i "$SHOTS/got.ivf" -update 1 "$SHOTS/got-last.png" || code=1
fi
exit $code
