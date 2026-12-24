#!/usr/bin/env bash
# Makes every platform's app icon from the drawings in assets/ (logo.svg for the whole icon,
# icon-foreground.svg and icon-background.svg for the two layers Android moves and masks).
#   ./scripts/icons.sh        Needs Flutter and Python with Pillow.
# The drawings must not use SVG filters (blur, shadow): flutter_svg leaves them out.
set -euo pipefail
cd "$(dirname "$0")/.."
flutter test tool/render_icon_test.dart > /dev/null
/usr/bin/env python3 - <<'PY'
from PIL import Image
import os
src = Image.open('assets/icon.png').convert('RGBA')
def save(path, size, img=src):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.resize((size, size), Image.LANCZOS).save(path)
# Android: the whole icon for old launchers, and the layers (108 dp) for Android 8 and newer
res = 'android/app/src/main/res'
fg = Image.open('build/icon/foreground.png').convert('RGBA')
bg = Image.open('build/icon/background.png').convert('RGB')
for d, s in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}.items():
    save(f'{res}/mipmap-{d}/ic_launcher.png', s)
    save(f'{res}/mipmap-{d}/ic_launcher_foreground.png', s * 108 // 48, fg)
    save(f'{res}/mipmap-{d}/ic_launcher_background.png', s * 108 // 48, bg)
# macOS app icon set. Apple's icon grid leaves a margin: the shape is 824 of 1024.
mac = 'macos/Runner/Assets.xcassets/AppIcon.appiconset'
grid = Image.new('RGBA', (1024, 1024))
grid.paste(src.resize((824, 824), Image.LANCZOS), (100, 100))
for s in [16, 32, 64, 128, 256, 512, 1024]:
    save(f'{mac}/app_icon_{s}.png', s, grid)
# Windows .ico
src.save('windows/runner/resources/app_icon.ico', sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
# Linux
save('linux/packaging/io.github.lin8x.fluidlink.png', 256)
PY
echo "Icons updated."
