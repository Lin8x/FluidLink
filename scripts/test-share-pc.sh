#!/usr/bin/env bash
# The real Linux app showing a shared screen, on a virtual display (never the one in use): the
# picture has to show after Start, when control is turned on, in full screen and after leaving the
# page. Needs xvfb, imagemagick, ffmpeg and a window manager (openbox). See test/pc/share_window.dart.
set -euo pipefail
cd "$(dirname "$0")/.."
export SHOTS=$PWD/out/shots VIDEO=$PWD/out/phone.h264
mkdir -p "$SHOTS"
# A minute of video with its header only at the start and a full picture every 10 seconds, like a phone's.
./scripts/phone-video.py "$VIDEO" 576x1280 60 200
flutter build linux --debug -t test/pc/share_window.dart
home=$(mktemp -d)
trap 'rm -rf "$home"' EXIT
HOME=$home XDG_DATA_HOME=$home/data XDG_CONFIG_HOME=$home/config LIBGL_ALWAYS_SOFTWARE=1 GDK_BACKEND=x11 \
  timeout 240 xvfb-run -a -s "-screen 0 1280x900x24" dbus-run-session -- bash -c 'openbox & sleep 1; build/linux/x64/debug/bundle/fluidlink'
