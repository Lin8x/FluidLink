#!/usr/bin/env bash
# Read-only overview: local, main on GitHub, the latest release and what's waiting to be released.
#   ./scripts/status.sh [--json] [--no-fetch]
set -uo pipefail
cd "$(dirname "$0")/.."
repo=Lin8x/FluidLink
json=0; fetch=1
for a in "$@"; do [[ $a == --json ]] && json=1; [[ $a == --no-fetch ]] && fetch=0; done
[[ $fetch == 1 ]] && { git fetch -q origin --tags 2>/dev/null || echo "Can't reach GitHub (showing what's known locally)."; }
branch=$(git branch --show-current); ver=$(cat VERSION); tag=$(git describe --tags --abbrev=0 2>/dev/null || echo none)
dirty=$(git status --porcelain | wc -l)
ahead=$(git rev-list --count origin/main..HEAD 2>/dev/null || echo ?); behind=$(git rev-list --count HEAD..origin/main 2>/dev/null || echo ?)
remote_ver=$(git show origin/main:VERSION 2>/dev/null || echo ?)
rel=$( (command -v gh > /dev/null && gh release view -R "$repo" --json tagName,publishedAt,isPrerelease,assets -q '.tagName+" "+.publishedAt+" "+(.assets|map(.name)|join(","))' 2>/dev/null) || curl -fsSL "https://api.github.com/repos/$repo/releases/latest" 2>/dev/null | /usr/bin/env python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["tag_name"], d["published_at"], ",".join(a["name"] for a in d["assets"]))' 2>/dev/null || echo "none")
expected="FluidLink-Linux-x86_64.AppImage FluidLink-Linux-amd64.deb FluidLink-Linux-x86_64.tar.gz FluidLink-Windows-x64-Setup.exe FluidLink-Windows-x64-Portable.zip FluidLink-macOS.dmg FluidLink-Android-arm64-v8a.apk FluidLink-Android-armeabi-v7a.apk FluidLink-Android-x86_64.apk latest.json"
missing=""; for f in $expected; do [[ "$rel" == *"$f"* ]] || missing="$missing $f"; done
signed=$([[ "$rel" == *SHA256SUMS.asc* ]] && echo yes || echo no)
pending=$(git log --oneline "${tag}..HEAD" 2>/dev/null | grep -E '^[0-9a-f]+ (feat|fix|perf)' | wc -l)
next=$(command -v git-cliff > /dev/null && git-cliff --bumped-version 2>/dev/null || echo ?)
mock=$(./scripts/mockup-status.sh 2>/dev/null | tail -n 1)
if [[ $json == 1 ]]; then
  printf '{"branch":"%s","version":"%s","tag":"%s","dirty":%s,"ahead":"%s","behind":"%s","mainVersion":"%s","release":"%s","missing":"%s","signed":"%s","pending":%s,"next":"%s"}\n' \
    "$branch" "$ver" "$tag" "$dirty" "$ahead" "$behind" "$remote_ver" "${rel%% *}" "${missing# }" "$signed" "$pending" "$next"
  exit 0
fi
echo "Local:          branch $branch$([[ $branch != main ]] && echo ' (not main!)'), VERSION $ver, latest tag $tag, $(git rev-parse --short HEAD), $dirty uncommitted, $ahead ahead / $behind behind origin/main"
echo "main on GitHub: VERSION $remote_ver, $(git log -1 --format='%h %s' origin/main 2>/dev/null)"
echo "Latest release: ${rel%% *}$( [[ "$rel" != none ]] && echo ", downloads: $([[ -z $missing ]] && echo all there || echo "missing$missing"), signed: $signed")"
echo "Waiting:        $pending feat/fix/perf commits since $tag → next would be $next"
echo "Mockups:        $mock"
if [[ "${rel%% *}" == "v$ver" && $ahead == 0 && $dirty == 0 ]]; then echo "Up to date: local = main = release $ver"; else echo "Local $ver, main $remote_ver, release ${rel%% *}"; fi
