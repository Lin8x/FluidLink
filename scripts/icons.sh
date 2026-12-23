#!/usr/bin/env bash
# Makes every platform's app icon from assets/logo.svg (through assets/icon.png).
#   ./scripts/icons.sh        Needs Flutter and Python with Pillow.
set -euo pipefail
cd "$(dirname "$0")/.."
flutter test tool/render_icon_test.dart > /dev/null
/usr/bin/env python3 - <<'PY'
from PIL import Image
import json, os
src = Image.open('assets/icon.png').convert('RGBA')
def save(path, size):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    src.resize((size, size), Image.LANCZOS).save(path)
# Android launcher icons
for d, s in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}.items():
    save(f'android/app/src/main/res/mipmap-{d}/ic_launcher.png', s)
# macOS app icon set
mac = 'macos/Runner/Assets.xcassets/AppIcon.appiconset'
for s in [16, 32, 64, 128, 256, 512, 1024]:
    save(f'{mac}/app_icon_{s}.png', s)
# Windows .ico
src.save('windows/runner/resources/app_icon.ico', sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
# Linux
save('linux/packaging/io.github.lin8x.fluidlink.png', 256)
PY
echo "Icons updated."
