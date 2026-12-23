#!/usr/bin/env bash
# Sets up a development machine: Flutter packages, and on Linux the system libraries the
# desktop build needs (asks for sudo).
set -euo pipefail
cd "$(dirname "$0")/.."
command -v flutter > /dev/null || { echo "Install Flutter first: https://docs.flutter.dev/get-started/install"; exit 1; }
if [[ "$(uname)" == Linux ]] && command -v apt-get > /dev/null; then
  sudo apt-get install -y clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libmpv-dev libepoxy-dev adb
fi
flutter pub get
echo "Ready. Run ./scripts/dev.sh"
