#!/usr/bin/env bash
# Installs or updates FluidLink for this user, with no root needed:
#   curl -fsSL https://raw.githubusercontent.com/Lin8x/FluidLink/main/install.sh | bash
#   ... | bash -s -- --uninstall
# Linux: the tarball in ~/.local/share/fluidlink, a menu entry and ~/.local/bin/fluidlink.
# macOS: FluidLink.app in ~/Applications.
# Every download is checked against SHA256SUMS, which must carry a good signature from the
# FluidLink release key (D7B0 166C 24E8 2FD9 5568 9BE1 F5C0 C909 943F E987).
set -euo pipefail
repo=Lin8x/FluidLink
fpr=D7B0166C24E82FD955689BE1F5C0C909943FE987
base="https://github.com/$repo/releases/latest/download"
os=$(uname -s)
share="$HOME/.local/share/fluidlink"

if [[ "${1:-}" == "--uninstall" ]]; then
  if [[ $os == Darwin ]]; then rm -rf "$HOME/Applications/FluidLink.app"; else
    rm -rf "$share" "$HOME/.local/bin/fluidlink" "$HOME/.local/share/applications/io.github.lin8x.fluidlink.desktop" "$HOME/.local/share/icons/hicolor/256x256/apps/io.github.lin8x.fluidlink.png"
  fi
  echo "FluidLink removed. Your settings stay in its data folder until you delete them."
  exit 0
fi

case $os in
  Linux) [[ $(uname -m) == x86_64 ]] || { echo "FluidLink for Linux is x86-64 only for now."; exit 1; }; file=FluidLink-Linux-x86_64.tar.gz ;;
  Darwin) file=FluidLink-macOS.dmg ;;
  *) echo "Use install.ps1 on Windows."; exit 1 ;;
esac
for t in curl gpg; do command -v $t > /dev/null || { echo "Please install $t first."; exit 1; }; done
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
echo "Downloading FluidLink…"
curl -fsSLO "$base/$file"
curl -fsSLO "$base/SHA256SUMS"
curl -fsSLO "$base/SHA256SUMS.asc"
curl -fsSLo key.asc "https://raw.githubusercontent.com/$repo/main/docs/release-key.asc"
export GNUPGHOME="$tmp/gnupg"; mkdir -m 700 "$GNUPGHOME"
gpg --batch --quiet --import key.asc
gpg --batch --status-fd 1 --verify SHA256SUMS.asc SHA256SUMS 2>/dev/null | grep -q "VALIDSIG $fpr" || { echo "The release isn't signed by the FluidLink key. Stopping."; exit 1; }
grep " $file\$" SHA256SUMS | { if command -v sha256sum > /dev/null; then sha256sum -c -; else shasum -a 256 -c -; fi; } > /dev/null || { echo "Checksum mismatch. Stopping."; exit 1; }
echo "Signature and checksum OK."
if [[ $os == Linux ]]; then
  rm -rf "$share"; mkdir -p "$share" "$HOME/.local/bin" "$HOME/.local/share/applications" "$HOME/.local/share/icons/hicolor/256x256/apps"
  tar -xzf "$file" -C "$share" --strip-components=1
  ln -sf "$share/fluidlink" "$HOME/.local/bin/fluidlink"
  sed "s#^Exec=fluidlink#Exec=$share/fluidlink#" "$share/io.github.lin8x.fluidlink.desktop" > "$HOME/.local/share/applications/io.github.lin8x.fluidlink.desktop"
  cp "$share/io.github.lin8x.fluidlink.png" "$HOME/.local/share/icons/hicolor/256x256/apps/"
  ldconfig -p 2>/dev/null | grep -q libmpv.so || echo "Note: screen sharing needs libmpv (Debian/Ubuntu: sudo apt install libmpv2; Fedora: sudo dnf install mpv-libs)."
  echo "FluidLink is installed. Open it from your app menu, or run: fluidlink"
else
  mnt=$(hdiutil attach -nobrowse -readonly "$file" | awk -F'\t' '/\/Volumes\//{print $NF; exit}')
  mkdir -p "$HOME/Applications"; rm -rf "$HOME/Applications/FluidLink.app"
  ditto "$mnt/FluidLink.app" "$HOME/Applications/FluidLink.app"
  hdiutil detach -quiet "$mnt"
  xattr -dr com.apple.quarantine "$HOME/Applications/FluidLink.app" 2>/dev/null || true
  echo "FluidLink is installed in ~/Applications."
fi
