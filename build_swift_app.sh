#!/bin/bash
set -e

DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD="$DIR/build"
APP="$DIR/Screenshot App.app"
CONTENTS="$APP/Contents"

echo "Compiling Swift…"
mkdir -p "$BUILD"
swiftc "$DIR/swift_src/main.swift" \
    -framework Cocoa \
    -framework PDFKit \
    -o "$BUILD/Screenshot App"

echo "Building .app bundle…"
rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS"
mkdir -p "$CONTENTS/Resources"

cp "$BUILD/Screenshot App" "$CONTENTS/MacOS/Screenshot App"
chmod +x "$CONTENTS/MacOS/Screenshot App"

# Generate icon using Python + Pillow (already installed)
/opt/homebrew/bin/python3.12 - <<'PYEOF'
import math, shutil, subprocess
from pathlib import Path
from PIL import Image, ImageDraw

HERE = Path(__file__).parent if hasattr(__file__, '__file__') else Path('.')
ICONSET = Path("/tmp/AppIcon.iconset")
ICONSET.mkdir(exist_ok=True)

def make_icon(size):
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    s = size / 68
    orange = (232, 98, 58, 255)
    white  = (255, 255, 255, 255)

    # Orange rounded background
    d.rounded_rectangle([0, 0, size-1, size-1], radius=size*0.22, fill=orange)

    # Camera body
    d.rounded_rectangle([7*s, 20*s, 61*s, 54*s], radius=5*s, fill=white)

    # Viewfinder bump
    d.rounded_rectangle([22*s, 13*s, 38*s, 22*s], radius=3*s, fill=white)

    # Lens: orange cutout
    cx, cy, lr = size/2, 37*s, 11*s
    d.ellipse([cx-lr, cy-lr, cx+lr, cy+lr], fill=orange)

    # Lens inner ring (white)
    ir = 7.5*s
    d.ellipse([cx-ir, cy-ir, cx+ir, cy+ir], fill=white)

    # Center dot — the "click"
    cr = 3.5*s
    d.ellipse([cx-cr, cy-cr, cx+cr, cy+cr], fill=orange)

    return img

for s in [16, 32, 64, 128, 256, 512, 1024]:
    make_icon(s).save(ICONSET / f"icon_{s}x{s}.png")
    if s <= 512:
        make_icon(s*2).save(ICONSET / f"icon_{s}x{s}@2x.png")

icns = Path("/tmp/AppIcon.icns")
subprocess.run(["iconutil", "-c", "icns", str(ICONSET), "-o", str(icns)], check=True)
shutil.rmtree(ICONSET)
print("Icon built:", icns)
PYEOF

cp /tmp/AppIcon.icns "$CONTENTS/Resources/AppIcon.icns"

cat > "$CONTENTS/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>             <string>Screenshot App</string>
  <key>CFBundleDisplayName</key>      <string>Screenshot App</string>
  <key>CFBundleIdentifier</key>       <string>com.local.screenshot-app</string>
  <key>CFBundleVersion</key>          <string>1.0</string>
  <key>CFBundleExecutable</key>       <string>Screenshot App</string>
  <key>CFBundleIconFile</key>         <string>AppIcon</string>
  <key>NSHighResolutionCapable</key>  <true/>
  <key>LSUIElement</key>              <true/>
  <key>NSScreenCaptureDescription</key>
    <string>Screenshot App needs screen recording to capture screenshots.</string>
</dict>
</plist>
PLIST

# Ad-hoc code sign so macOS gives it a stable identity for permissions
echo "Signing…"
codesign --force --deep --sign - "$APP"

# Install to /Applications (replaces existing)
echo "Installing to /Applications…"
rm -rf "/Applications/Screenshot App.app"
cp -R "$APP" "/Applications/Screenshot App.app"

echo "Done! Screenshot App is in /Applications."
echo "Open it from there — permissions will stick permanently."
