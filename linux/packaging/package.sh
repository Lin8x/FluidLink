#!/usr/bin/env bash
# Packages the Linux release build (flutter build linux --release) into out/:
#   FluidLink-Linux-x86_64.tar.gz, FluidLink-Linux-amd64.deb and FluidLink-Linux-x86_64.AppImage
# The names never change, so releases/latest/download/<name> links always work.
#   bash linux/packaging/package.sh 0.1.0
# The AppImage carries libmpv (the video decoder for screen sharing) and what it needs; the
# .deb and the tarball use the system's (libmpv2).
set -euo pipefail
v=$1
root=$(cd "$(dirname "$0")/../.." && pwd)
cd "$root"
bundle=build/linux/x64/release/bundle
id=io.github.lin8x.fluidlink
icon=linux/packaging/$id.png
desktop=linux/packaging/$id.desktop
[[ -x "$bundle/fluidlink" ]] || { echo "Build first: flutter build linux --release" >&2; exit 1; }
mkdir -p out

# Tarball: the bundle as it is (install.sh puts it in ~/.local/share/fluidlink).
t=fluidlink
rm -rf "$t" && cp -r "$bundle" "$t"
cp LICENSE README.md NOTICE "$t/"
cp "$desktop" "$icon" "$t/"
tar -czf out/FluidLink-Linux-x86_64.tar.gz "$t"
rm -rf "$t"

# .deb: /opt/fluidlink, a command in /usr/bin and a menu entry.
d=$(mktemp -d)
mkdir -p "$d/DEBIAN" "$d/opt/fluidlink" "$d/usr/bin" "$d/usr/share/applications" "$d/usr/share/icons/hicolor/256x256/apps"
cp -r "$bundle"/. "$d/opt/fluidlink/"
ln -s /opt/fluidlink/fluidlink "$d/usr/bin/fluidlink"
cp "$desktop" "$d/usr/share/applications/"
cp "$icon" "$d/usr/share/icons/hicolor/256x256/apps/$id.png"
size=$(du -sk "$d/opt" | cut -f1)
cat > "$d/DEBIAN/control" <<CONTROL
Package: fluidlink
Version: $v
Section: utils
Priority: optional
Architecture: amd64
Depends: libgtk-3-0 | libgtk-3-0t64, libglib2.0-0 | libglib2.0-0t64, libmpv2 | libmpv1
Recommends: adb
Installed-Size: $size
Maintainer: Lin8x <lin8x.github@gmail.com>
Homepage: https://github.com/Lin8x/FluidLink
Description: Your phone and your computers, as one
 FluidLink shows and controls your Android phone's screen on your computer, opens
 its apps in their own windows, and gives you its photos, files, notifications and
 texts. Devices link directly over encrypted connections, with no account or cloud.
CONTROL
dpkg-deb --root-owner-group --build "$d" out/FluidLink-Linux-amd64.deb
rm -rf "$d"

# AppImage, with libmpv and its libraries inside (linuxdeploy finds them).
a=$(mktemp -d)/FluidLink.AppDir
mkdir -p "$a/usr/bin" "$a/usr/lib"
cp -r "$bundle"/. "$a/usr/bin/"
cp "$desktop" "$a/$id.desktop"
cp "$icon" "$a/$id.png"
cat > "$a/AppRun" <<'RUN'
#!/bin/sh
here=$(dirname "$(readlink -f "$0")")
export LD_LIBRARY_PATH="$here/usr/lib:$here/usr/bin/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
exec "$here/usr/bin/fluidlink" "$@"
RUN
chmod +x "$a/AppRun"
if [[ -n "${LINUXDEPLOY:-}" ]]; then
  $LINUXDEPLOY --appdir "$a" --library "$(ldconfig -p | awk '/libmpv.so.2 /{print $NF; exit}')" \
    --exclude-library 'libGL*' --exclude-library 'libEGL*' --exclude-library 'libvulkan*' --exclude-library 'libgtk-3*' \
    --exclude-library 'libgdk-3*' --exclude-library 'libglib-2*' --exclude-library 'libgio-2*' --exclude-library 'libgobject-2*' > /dev/null
fi
tool=${APPIMAGETOOL:-appimagetool}
ARCH=x86_64 $tool --no-appstream -u "gh-releases-zsync|Lin8x|FluidLink|latest|FluidLink-Linux-x86_64.AppImage.zsync" "$a" out/FluidLink-Linux-x86_64.AppImage
mv -f ./*.zsync out/ 2>/dev/null || true
ls -l out
