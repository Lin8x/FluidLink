#!/usr/bin/env bash
# Releases FluidLink from main:
#   ./scripts/release.sh [--bump patch|minor|major|X.Y.Z] [--dry-run]
# 1. on main, clean tree, fast-forward from origin   2. tests and benchmarks   3. bumps VERSION and
# pubspec.yaml   4. CHANGELOG.md from git-cliff   5. commits, tags (SSH-signed), pushes main and the
# tag   6. CI builds, signs and publishes (release.yml), and this waits for it   7. status.sh
set -euo pipefail
cd "$(dirname "$0")/.."
dry=0; bump=auto
while [[ $# -gt 0 ]]; do case $1 in --dry-run) dry=1 ;; --bump) bump=$2; shift ;; esac; shift; done
run() { if [[ $dry == 1 ]]; then echo "[dry run] $*"; else "$@"; fi; }
[[ "$(git branch --show-current)" == main ]] || { b=$(git branch --show-current); echo "On $b: merging it into main"; run git checkout main; run git merge --ff-only "$b"; }
[[ -z "$(git status --porcelain)" ]] || { echo "Commit or stash your changes first." >&2; exit 1; }
git pull --ff-only origin main || { echo "main has diverged from GitHub; sort that out first (nothing was changed)." >&2; exit 1; }
./scripts/lint.sh
./scripts/test.sh
./scripts/bench.sh || { echo "Benchmarks got worse; fix that first." >&2; exit 1; }
cur=$(cat VERSION)
if [[ $bump == auto ]]; then
  v=$(git-cliff --bumped-version 2>/dev/null | sed 's/^v//')
  [[ -n "$v" && "$v" != "$cur" ]] || v=$cur
else
  IFS=. read -r ma mi pa <<< "$cur"
  case $bump in major) v="$((ma + 1)).0.0" ;; minor) v="$ma.$((mi + 1)).0" ;; patch) v="$ma.$mi.$((pa + 1))" ;; *) v=$bump ;; esac
fi
echo "Releasing $v (was $cur)"
if git rev-parse "v$v" > /dev/null 2>&1; then echo "v$v already exists" >&2; exit 1; fi
build=$(grep '^version:' pubspec.yaml | sed 's/.*+//'); build=$((build + 1))
run sed -i "s/^version: .*/version: $v+$build/" pubspec.yaml
run bash -c "echo $v > VERSION"
run git-cliff --tag "v$v" -o CHANGELOG.md
run git add VERSION pubspec.yaml CHANGELOG.md
run git commit -m "chore(release): v$v"
run git tag -s "v$v" -m "FluidLink $v"
run git push origin main
run git push origin "v$v"
if [[ $dry == 0 ]] && command -v gh > /dev/null; then
  sleep 10
  id=$(gh run list -R Lin8x/FluidLink --workflow release.yml --branch "v$v" --limit 1 --json databaseId -q '.[0].databaseId' || true)
  [[ -n "$id" ]] && gh run watch -R Lin8x/FluidLink "$id" --exit-status --interval 60
fi
./scripts/status.sh
