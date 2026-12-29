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
# A ufw profile, so a firewall can be opened for FluidLink with: sudo ufw allow FluidLink
mkdir -p "$d/etc/ufw/applications.d"
cat > "$d/etc/ufw/applications.d/fluidlink" <<'UFW'
[FluidLink]
title=FluidLink
description=Links your phone and computers: finding each other (UDP) and connections (TCP)
ports=47830/tcp|47830/udp
UFW
size=$(du -sk "$d/opt" | cut -f1)
cat > "$d/DEBIAN/control" <<CONTROL
Package: fluidlink
Version: $v
Section: utils
Priority: optional
Architecture: amd64
Depends: libgtk-3-0 | libgtk-3-0t64, libglib2.0-0 | libglib2.0-0t64, libmpv2 | libmpv1, libxtst6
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

# AppImage. It carries libmpv (the screen video decoder) and only the media libraries libmpv
# needs, and uses them only on systems that have no libmpv of their own. Everything else (glibc,
# GTK, GLib, X11/Wayland, graphics and audio drivers) always comes from the system: bundling those
# breaks on newer systems (0.1.0's AppImage shipped an old libmount and wouldn't start).
a=$(mktemp -d)/FluidLink.AppDir
mkdir -p "$a/usr/bin" "$a/usr/lib/mpv"
cp -r "$bundle"/. "$a/usr/bin/"
cp "$desktop" "$a/$id.desktop"
cp "$icon" "$a/$id.png"
mpv=$(ldconfig -p | awk '/libmpv.so.2 /{print $NF}' | head -n 1) || true
if [[ -n "$mpv" ]]; then
  deps() { ldd "$@" 2>/dev/null | awk '/=> \//{print $3}' | sort -u; }
  # What the app itself already gets from the system (the GTK stack and friends).
  deps "$bundle/fluidlink" "$bundle"/lib/*.so | xargs -r -n1 basename | sort -u > "$a/.host"
  never='^(ld-linux|libc\.|libm\.|libdl\.|libpthread|librt\.|libresolv|libstdc\+\+|libgcc_s|libz\.|libGL|libEGL|libGLX|libGLdispatch|libOpenGL|libgbm|libdrm|libvulkan|libva|libvdpau|libOpenCL|libnvidia|libasound|libpulse|libpipewire|libjack|libX|libxcb|libxkb|libwayland|libdecor|libdbus|libsystemd|libudev|libcap|libselinux|libmount|libblkid|libuuid|libffi|libpcre|libgio|libglib|libgobject|libgmodule|libgtk|libgdk|libatk|libatspi|libcairo|libpango|libharfbuzz|libfreetype|libfontconfig|libexpat|libpng|libjpeg|libtiff|libbrotli|libbz2|liblzma|libzstd|libgcrypt|libgpg-error|libcrypto|libssl|libgnutls|libnettle|libhogweed|libgmp|libp11|libtasn1|libidn|libunistring|libkrb5|libk5crypto|libcom_err|libgssapi|libkeyutils|libapparmor|libacl|libattr|libelf|libLLVM|libSDL2)'
  cp -L "$mpv" "$a/usr/lib/mpv/"
  for lib in $(deps "$mpv"); do
    n=$(basename "$lib")
    grep -qx "$n" "$a/.host" && continue
    [[ "$n" =~ $never ]] && continue
    cp -L "$lib" "$a/usr/lib/mpv/"
  done
  rm -f "$a/.host"
fi
cat > "$a/AppRun" <<'RUN'
#!/bin/sh
here=$(dirname "$(readlink -f "$0")")
# The bundled libmpv only when this system has none (it's only needed for screen sharing).
if ! /sbin/ldconfig -p 2>/dev/null | grep -q 'libmpv.so.2 ' && ! ldconfig -p 2>/dev/null | grep -q 'libmpv.so.2 '; then
  export LD_LIBRARY_PATH="$here/usr/lib/mpv${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi
exec "$here/usr/bin/fluidlink" "$@"
RUN
chmod +x "$a/AppRun"
chmod -R a+rX "$a"
tool=${APPIMAGETOOL:-appimagetool}
ARCH=x86_64 $tool --no-appstream -u "gh-releases-zsync|Lin8x|FluidLink|latest|FluidLink-Linux-x86_64.AppImage.zsync" "$a" out/FluidLink-Linux-x86_64.AppImage
mv -f ./*.zsync out/ 2>/dev/null || true
ls -l out
