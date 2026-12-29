#!/usr/bin/env bash
# The Wayland half of the screen library, against a stand-in for the desktop (its own D-Bus and
# PipeWire, nothing of the real session): the desktop's question, the remembered answer, a real
# PipeWire stream, input, and letting go of keys at the end. Needs cmake, pipewire, wireplumber,
# gstreamer with its pipewire plugin, python3-gi and ffmpeg.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ${1:-} != inside ]]; then
  cmake -S native/screen -B build/screen-test -DCMAKE_BUILD_TYPE=Release > /dev/null
  cmake --build build/screen-test -j "$(nproc)"
  c++ -std=c++17 -Wall -Wextra native/screen/test/run.cc -o build/screen-test/run -ldl
  XDG_RUNTIME_DIR=$(mktemp -d)
  export XDG_RUNTIME_DIR
  chmod 700 "$XDG_RUNTIME_DIR"
  export HOME=$XDG_RUNTIME_DIR
  exec dbus-run-session -- "$0" inside
fi
mkdir -p out/shots
trap 'kill $(jobs -p) 2> /dev/null || true' EXIT
pipewire > out/pipewire.log 2>&1 &
sleep 1
wireplumber > out/wireplumber.log 2>&1 &
sleep 2
gst-launch-1.0 -q videotestsrc is-live=true pattern=ball ! video/x-raw,format=BGRx,width=1280,height=800,framerate=30/1 ! timeoverlay ! videoconvert ! video/x-raw,format=BGRx \
  ! pipewiresink mode=provide stream-properties="props,media.class=Video/Source,node.name=fl-test" > out/gst.log 2>&1 &
node=
for _ in $(seq 20); do
  node=$(pw-dump | python3 -c 'import json,sys; print(next((o["id"] for o in json.load(sys.stdin) if ((o.get("info") or {}).get("props") or {}).get("node.name") == "fl-test"), ""))')
  [[ -n $node ]] && break
  sleep .5
done
[[ -n $node ]] || { cat out/*.log; echo "no test stream"; exit 1; }
python3 native/screen/test/portal.py "$node" > out/portal.log 2>&1 &
sleep 1
lib=$PWD/build/screen-test/libfluidlink_screen.so
code=0
timeout 40 build/screen-test/run "$lib" out/wayland.ivf | tee out/run.log || code=1
timeout 40 build/screen-test/run "$lib" out/wayland2.ivf token-1 | tee -a out/run.log || code=1
cat out/portal.log
has() { grep -qF -- "$1" "$2" && echo "OK $3" || { echo "MISSING $3: $1"; code=1; }; }
has 'types 3 persist 2 restore -' out/portal.log 'asks for mouse and keyboard, and to remember it'
has 'restore token-1' out/portal.log 'the next time with what it remembered'
has '"token":"token-2"' out/run.log 'keeps the new one'
has "NotifyPointerMotionAbsolute $node 1279 799" out/portal.log 'the pointer reaches the corner'
has 'NotifyPointerButton 272 1' out/portal.log 'left down'
has 'NotifyPointerButton 272 0' out/portal.log 'left up'
has 'NotifyPointerButton 273 0' out/portal.log 'the right button is let go at the end'
has 'NotifyPointerAxisDiscrete 0 2' out/portal.log 'the wheel'
has 'NotifyKeyboardKeysym 65507 0' out/portal.log 'Ctrl is let go at the end'
has 'NotifyKeyboardKeysym 16785580 1' out/portal.log 'any letter (€)'
has 'Close' out/portal.log 'the session is closed'
ffmpeg -loglevel error -y -i out/wayland.ivf -vf "select=eq(n\,30)" -frames:v 1 out/shots/wayland.png || code=1
[[ $code == 0 ]] || tail -n 20 out/pipewire.log out/wireplumber.log out/gst.log
exit $code
