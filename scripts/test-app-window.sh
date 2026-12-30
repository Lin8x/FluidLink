#!/usr/bin/env bash
# A phone app in its own window, with the real Linux app on a virtual display and the one
# connected Android emulator (never a real phone: this makes a user and removes an app for the
# first one). See test/pc/app_window.dart. Build first: flutter build linux --debug -t test/pc/app_window.dart
set -euo pipefail
cd "$(dirname "$0")/.."
serial=$(adb devices | awk 'NR>1 && $1 ~ /^emulator-/ && $2=="device" {print $1; exit}')
[[ -n $serial ]] || { echo "No emulator"; exit 1; }
export FLUIDLINK_PLAYER_LOG=$PWD/out/shots/player.log FL_E2E_SERIAL=$serial SHOTS=$PWD/out/shots APP=com.google.android.deskclock
mkdir -p "$SHOTS"
a() { adb -s "$serial" shell "$@"; }
user=$(a pm create-user Maya | grep -oE '[0-9]+' | tail -1)
a settings put --user "$user" secure user_setup_complete 1
a am switch-user "$user"
for _ in $(seq 60); do [[ $(a am get-current-user | tr -d '\r') == "$user" ]] && break; sleep 2; done
sleep 20
a pm install-existing --user "$user" "$APP"
a pm uninstall -k --user 0 "$APP"
a cmd overlay enable-exclusive --user "$user" --category com.android.internal.systemui.navbar.gestural
sleep 5
home=$(mktemp -d)
code=0
HOME=$home XDG_DATA_HOME=$home/data XDG_CONFIG_HOME=$home/config LIBGL_ALWAYS_SOFTWARE=1 GDK_BACKEND=x11 \
  timeout 700 xvfb-run -a -s "-screen 0 1280x900x24" dbus-run-session -- bash -c 'openbox & sleep 1; build/linux/x64/debug/bundle/fluidlink' || code=$?
rm -rf "$home"
adb -s "$serial" exec-out screencap -p > "$SHOTS/phone.png" || true
adb -s "$serial" logcat -d > "$SHOTS/logcat.txt" || true
grep -E " scrcpy *:" "$SHOTS/logcat.txt" | tail -20 || true
exit $code
