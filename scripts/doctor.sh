#!/usr/bin/env bash
# Checks this machine for building and releasing FluidLink, and suggests fixes. Changes nothing.
set -uo pipefail
cd "$(dirname "$0")/.."
ok() { printf '  ✓ %s\n' "$1"; }
no() { printf '  ✗ %s — %s\n' "$1" "$2"; }
echo "Tools"
for t in flutter git gh gpg adb git-cliff; do command -v "$t" > /dev/null && ok "$t" || no "$t" "install it"; done
[[ "$(uname)" == Linux ]] && { pkg-config --exists mpv && ok "libmpv (dev)" || no "libmpv-dev" "sudo apt install libmpv-dev"; }
echo "Repository"
[[ "$(git branch --show-current)" == main ]] && ok "on main" || no "branch" "switch to main"
git fetch -q origin 2>/dev/null && { b=$(git rev-list --count HEAD..origin/main); a=$(git rev-list --count origin/main..HEAD); ok "$a ahead, $b behind origin/main"; } || no "origin" "can't reach GitHub"
echo "Network"
(ss -lun 2>/dev/null || netstat -an 2>/dev/null) | grep -q ':47830 ' && ok "port 47830 in use (FluidLink running?)" || ok "port 47830 free"
echo "Signing"
[[ -s "$HOME/.config/lin8x/signing-passphrase" || -n "${LIN8X_SIGNING_PASSPHRASE:-}" ]] && ok "signing passphrase present" || no "signing passphrase" "create ~/.config/lin8x/signing-passphrase (chmod 600)"
gpg --list-secret-keys D7B0166C24E82FD955689BE1F5C0C909943FE987 > /dev/null 2>&1 && ok "release key in your keyring" || no "release key" "restore it from ~/Lin8x-signing-backup/fluidlink/"
[[ -s "$HOME/Lin8x-signing-backup/fluidlink/android-release.jks" ]] && ok "Android keystore backed up" || no "Android keystore" "run ./scripts/release-setup.sh"
