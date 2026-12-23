#!/usr/bin/env bash
# Checks downloaded release files against SHA256SUMS and its signature by the FluidLink
# release key.   ./scripts/verify.sh [folder with the files, SHA256SUMS and SHA256SUMS.asc]
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
dir=${1:-.}
fpr=D7B0166C24E82FD955689BE1F5C0C909943FE987
cd "$dir"
export GNUPGHOME=$(mktemp -d)
gpg --batch --quiet --import "$here/docs/release-key.asc"
gpg --batch --status-fd 1 --verify SHA256SUMS.asc SHA256SUMS 2>/dev/null | grep -q "VALIDSIG $fpr" || { echo "SHA256SUMS is NOT signed by the FluidLink release key."; exit 1; }
echo "SHA256SUMS is signed by the FluidLink release key ($fpr)."
sha256sum --ignore-missing -c SHA256SUMS
rm -rf "$GNUPGHOME"
