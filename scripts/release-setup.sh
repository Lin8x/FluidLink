#!/usr/bin/env bash
# One-time signing setup, safe to run again. Never replaces an existing key.
#
#   ./scripts/release-setup.sh            # keys and backups only (local)
#   ./scripts/release-setup.sh --secrets  # also store them as GitHub Actions secrets
#
# 1. The GPG release key "FluidLink Releases <lin8x.github@gmail.com>" (Ed25519), its
#    revocation certificate, and docs/release-key.asc (the public half).
# 2. The Android release keystore (kept forever: Android only updates apps signed with it).
# 3. An encrypted offline backup in ~/Lin8x-signing-backup/fluidlink/.
# 4. With --secrets: RELEASE_SIGNING_KEY, RELEASE_SIGNING_PASSPHRASE, ANDROID_KEYSTORE,
#    ANDROID_KEYSTORE_PASSWORD on GitHub.
#
# The passphrase comes from LIN8X_SIGNING_PASSPHRASE or ~/.config/lin8x/signing-passphrase and
# only ever goes to gpg, keytool and gh on stdin, a file descriptor or the environment.
set -euo pipefail

repo=${FL_REPO:-Lin8x/FluidLink}
uid="FluidLink Releases <lin8x.github@gmail.com>"
pass_file="$HOME/.config/lin8x/signing-passphrase"
backup="$HOME/Lin8x-signing-backup/fluidlink"
root=$(cd "$(dirname "$0")/.." && pwd)

for t in gpg keytool; do command -v "$t" > /dev/null || { echo "Please install $t first." >&2; exit 1; }; done
if [[ -z "${LIN8X_SIGNING_PASSPHRASE:-}" && ! -r "$pass_file" ]]; then
  echo "No signing passphrase found. Put it in $pass_file (chmod 600) or set LIN8X_SIGNING_PASSPHRASE." >&2
  exit 1
fi
pass() { if [[ -n "${LIN8X_SIGNING_PASSPHRASE:-}" ]]; then printf '%s\n' "$LIN8X_SIGNING_PASSPHRASE"; else head -n 1 "$pass_file"; fi; }
gpgp() { gpg --batch --pinentry-mode loopback --passphrase-fd 3 "$@" 3< <(pass); }

mkdir -p "$backup"; chmod 700 "$backup"

# 1. GPG release key
if ! gpg --list-secret-keys "=$uid" > /dev/null 2>&1; then
  echo "Making the FluidLink release key…"
  gpgp --quick-gen-key "$uid" ed25519 sign never
fi
fpr=$(gpg --with-colons --list-secret-keys "=$uid" | awk -F: '/^fpr:/{print $10; exit}')
gpg --armor --export "$fpr" > "$root/docs/release-key.asc"
gpgp --armor --export-secret-keys "$fpr" > "$backup/release-key-secret.asc"   # locked by the passphrase
cp "$root/docs/release-key.asc" "$backup/release-key-public.asc"
# GnuPG writes a revocation certificate when it makes a key; keep a copy with the backup.
if [[ ! -s "$backup/revocation-certificate.asc" && -s "$HOME/.gnupg/openpgp-revocs.d/$fpr.rev" ]]; then
  cp "$HOME/.gnupg/openpgp-revocs.d/$fpr.rev" "$backup/revocation-certificate.asc"
fi
echo "GPG key $fpr"

# 2. Android keystore
ks="$backup/android-release.jks"
if [[ ! -s "$ks" ]]; then
  echo "Making the Android release keystore…"
  KS_PASS="$(pass)" keytool -genkeypair -v -keystore "$ks" -storetype PKCS12 -alias fluidlink -keyalg RSA -keysize 4096 -validity 36500 \
    -storepass:env KS_PASS -keypass:env KS_PASS -dname "CN=FluidLink, O=Lin8x" > /dev/null 2>&1
fi
KS_PASS="$(pass)" keytool -list -v -keystore "$ks" -storepass:env KS_PASS -alias fluidlink 2>/dev/null \
  | awk -F': ' '/SHA256:/{gsub(/:/,"",$2); print tolower($2); exit}' > "$root/android/apk-cert-sha256.txt"
echo "APK certificate SHA-256 $(cat "$root/android/apk-cert-sha256.txt")"

# 3. Encrypted offline backup (one archive, AES-256 with the passphrase)
tar -C "$backup" -cf - release-key-secret.asc revocation-certificate.asc android-release.jks \
  | gpgp --symmetric --cipher-algo AES256 --output "$backup/fluidlink-signing-backup.tar.gpg" --yes
chmod 600 "$backup"/*
echo "Backup: $backup/fluidlink-signing-backup.tar.gpg"

# 4. GitHub secrets
if [[ "${1:-}" == "--secrets" ]]; then
  command -v gh > /dev/null || { echo "Please install gh first." >&2; exit 1; }
  gpgp --armor --export-secret-keys "$fpr" | gh secret set RELEASE_SIGNING_KEY -R "$repo"
  pass | gh secret set RELEASE_SIGNING_PASSPHRASE -R "$repo"
  base64 -w0 "$ks" | gh secret set ANDROID_KEYSTORE -R "$repo"
  pass | gh secret set ANDROID_KEYSTORE_PASSWORD -R "$repo"
  echo "Secrets saved on $repo."
fi
