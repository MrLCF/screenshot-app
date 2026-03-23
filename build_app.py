#!/usr/bin/env python3
"""Builds Screenshot App.app in the current directory."""

import math
import shutil
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).parent
APP  = HERE / "Screenshot App.app"
RES  = APP  / "Contents/Resources"
MACOS = APP / "Contents/MacOS"

ORANGE = (232, 98, 58, 255)


def make_icon_png(size: int) -> Image.Image:
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d   = ImageDraw.Draw(img)
    r   = size * 0.22           # corner radius

    # Rounded rectangle (orange)
    d.rounded_rectangle([0, 0, size - 1, size - 1], radius=r, fill=ORANGE)

    # Asterisk (6 lines, white)
    cx, cy = size / 2, size / 2
    arm    = size * 0.28
    lw     = max(2, int(size * 0.055))
    for i in range(6):
        angle = math.radians(i * 30)
        x1 = cx + arm * math.cos(angle)
        y1 = cy + arm * math.sin(angle)
        x2 = cx - arm * math.cos(angle)
        y2 = cy - arm * math.sin(angle)
        d.line([(x1, y1), (x2, y2)], fill=(255, 255, 255, 255), width=lw)

    return img


def build_icns() -> Path:
    iconset = HERE / "AppIcon.iconset"
    iconset.mkdir(exist_ok=True)
    for size in [16, 32, 64, 128, 256, 512, 1024]:
        img = make_icon_png(size)
        img.save(iconset / f"icon_{size}x{size}.png")
        if size <= 512:
            img2 = make_icon_png(size * 2)
            img2.save(iconset / f"icon_{size}x{size}@2x.png")
    icns = HERE / "AppIcon.icns"
    subprocess.run(["iconutil", "-c", "icns", str(iconset), "-o", str(icns)], check=True)
    shutil.rmtree(iconset)
    return icns


def build_app():
    # Clean previous build
    if APP.exists():
        shutil.rmtree(APP)

    RES.mkdir(parents=True)
    MACOS.mkdir(parents=True)

    # Copy Python script into bundle
    shutil.copy(HERE / "screenshot_app.py", RES / "screenshot_app.py")

    # Launcher script
    launcher = MACOS / "Screenshot App"
    launcher.write_text(
        '#!/bin/bash\n'
        'DIR="$(cd "$(dirname "$0")/../Resources" && pwd)"\n'
        '/opt/homebrew/bin/python3.12 "$DIR/screenshot_app.py"\n'
    )
    launcher.chmod(0o755)

    # Info.plist
    (APP / "Contents/Info.plist").write_text("""<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>          <string>Screenshot App</string>
  <key>CFBundleDisplayName</key>   <string>Screenshot App</string>
  <key>CFBundleIdentifier</key>    <string>com.local.screenshot-app</string>
  <key>CFBundleVersion</key>       <string>1.0</string>
  <key>CFBundleExecutable</key>    <string>Screenshot App</string>
  <key>CFBundleIconFile</key>      <string>AppIcon</string>
  <key>LSUIElement</key>           <true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
""")

    # Icon
    icns = build_icns()
    shutil.copy(icns, RES / "AppIcon.icns")
    icns.unlink()

    print(f"Built: {APP}")
    print("Drag 'Screenshot App.app' to your Applications folder or Dock.")


if __name__ == "__main__":
    build_app()
