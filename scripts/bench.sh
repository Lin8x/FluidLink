#!/usr/bin/env bash
# Measures what can be measured on this machine and compares it with the targets and the last
# saved numbers (docs/bench.json). Exits 1 if anything is more than 20% worse.
#   ./scripts/bench.sh [linux|android]     Builds first if there's no release build yet.
set -euo pipefail
cd "$(dirname "$0")/.."
what=${1:-all}
out=$(mktemp)
echo '{}' > "$out"
put() { /usr/bin/env python3 - "$out" "$1" "$2" <<'PY'
import json, sys
f, k, v = sys.argv[1], sys.argv[2], float(sys.argv[3])
d = json.load(open(f)); d[k] = v; json.dump(d, open(f, 'w'))
PY
}
if [[ "$what" == all || "$what" == android ]] && [[ -d build/app/outputs/flutter-apk ]]; then
  for f in build/app/outputs/flutter-apk/app-*-release.apk; do
    [[ -f "$f" ]] || continue
    abi=$(basename "$f" | sed 's/app-\(.*\)-release.apk/\1/')
    put "android.apk_mb.$abi" "$(echo "scale=1; $(stat -c%s "$f") / 1048576" | bc)"
  done
fi
if [[ "$what" == all || "$what" == linux ]] && [[ -x build/linux/x64/release/bundle/fluidlink ]]; then
  put linux.bundle_mb "$(du -sm build/linux/x64/release/bundle | cut -f1)"
  # Opens the app for 11 seconds to measure it, so only when asked: BENCH_GUI=1.
  if [[ -n "${BENCH_GUI:-}" && -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
    home=$(mktemp -d)
    t0=$(date +%s%N)
    HOME="$home" build/linux/x64/release/bundle/fluidlink > "$home/log" 2>&1 &
    pid=$!
    sleep 6
    rss=$(awk '/VmRSS/{print $2}' "/proc/$pid/status" 2>/dev/null || echo 0)
    cpu1=$(awk '{print $14+$15}' "/proc/$pid/stat"); sleep 5; cpu2=$(awk '{print $14+$15}' "/proc/$pid/stat")
    kill "$pid" 2>/dev/null || true
    put linux.idle_ram_mb "$((rss / 1024))"
    put linux.idle_cpu_pct "$(echo "scale=1; ($cpu2 - $cpu1) / 5" | bc)"
    rm -rf "$home"
  fi
fi
/usr/bin/env python3 - "$out" docs/bench.json <<'PY'
import json, os, sys
now = json.load(open(sys.argv[1]))
prev = json.load(open(sys.argv[2])) if os.path.exists(sys.argv[2]) else {}
# Limits for 0.1.0. Idle RAM on Linux is Flutter's desktop baseline (about 220 MB); the standard's
# goal is about 100 MB, which is open work (see docs/performance.md).
targets = {'android.apk_mb.arm64-v8a': 15, 'linux.idle_ram_mb': 230, 'linux.idle_cpu_pct': 1.0}
bad = False
for k, v in sorted(now.items()):
    t, p = targets.get(k), prev.get(k)
    worse = (t is not None and v > t * 1.2) or (p and v > p * 1.2 and v - p > 1)
    bad |= bool(worse)
    print(f"{'✗' if worse else '✓'} {k:28} {v:8.1f}" + (f"   target {t}" if t else '') + (f"   last {p}" if p else ''))
if not now:
    print("Nothing built to measure yet (flutter build linux --release / flutter build apk --release --split-per-abi).")
if '--save' in sys.argv or os.environ.get('BENCH_SAVE'):
    json.dump({**prev, **now}, open(sys.argv[2], 'w'), indent=2, sort_keys=True)
sys.exit(1 if bad else 0)
PY
