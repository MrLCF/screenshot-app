# 📸 Screenshot App

A minimal, native macOS floating screenshot tool. No menubar clutter, no bloat — just a small camera icon that lives in the corner of your screen and stays out of your way until you need it.

Built in a single day using Swift + AppKit + ScreenCaptureKit.

---

## What it looks like

A small orange camera icon floats in the top-right corner of your screen — above every app, every fullscreen space, always reachable. Click it, it turns green, done.

---

## Features

- **Always on top** — sits above fullscreen apps and every Space using `NSScreenSaverWindowLevel`
- **One click = one screenshot** — hides itself before capturing so it never appears in the shot
- **Green flash feedback** — icon turns green on success, red on failure, then snaps back to orange
- **Session-based workflow** — screenshots are grouped into sessions. Start a session, take as many shots as you want, then export the whole thing as a PDF
- **⌘+click to export PDF** — opens a save dialog with a default name, saves to Documents, and opens in Preview automatically
- **Folder picker on startup** — every session starts by choosing where to save
- **Remembers unfinished sessions** — if you close the app before exporting, it asks on next launch whether to continue or start fresh
- **Draggable** — drag the icon anywhere on screen; it starts top-right by default
- **× close button** — always visible in the corner of the icon; no force-quit needed
- **Right-click menu** — export to PDF, change folder
- **Its own Screen Recording permission** — macOS grants the permission to *this app specifically*, not to Terminal or Python

---

## How to use it

### First launch
1. A folder picker appears — choose where to save your screenshots
2. The camera icon appears in the top-right corner

### Taking screenshots
- **Click** the icon → takes a full-screen screenshot, icon flashes green
- The shot is hidden (the icon disappears for ~250ms before capturing so it's never in frame)

### Exporting to PDF
- **⌘ + click** the icon → save dialog appears, name your file, pick a location (defaults to Documents)
- Or **right-click → Export to PDF**
- The PDF opens in Preview automatically

### Closing
- Click the **×** in the top-left corner of the icon

### Next session
- On next launch, if you have unexported screenshots, it asks: **Continue** or **Change folder**
- If no pending screenshots, it goes straight to the folder picker

---

## Build it yourself

Requirements:
- macOS 14+
- Xcode Command Line Tools (`xcode-select --install`)
- Homebrew Python 3.12 with Pillow (`brew install python@3.12 && pip3.12 install Pillow`)

```bash
git clone https://github.com/MrLCF/screenshot-app
cd screenshot-app
bash build_swift_app.sh
```

The script will:
1. Compile the Swift source
2. Generate the `.icns` icon at all retina sizes using Pillow
3. Bundle everything into `Screenshot App.app`
4. Ad-hoc code sign it (so macOS grants permissions to *this app*, not to Terminal)
5. Install it directly to `/Applications`

On first click, macOS will ask for Screen Recording permission — grant it once, it's permanent.

---

## How it's built

| Layer | Tech |
|---|---|
| UI | AppKit (`NSPanel`, `NSView`, `NSBezierPath`) |
| Screen capture | ScreenCaptureKit (`SCScreenshotManager`) |
| PDF generation | PDFKit (`PDFDocument`, `PDFPage`) |
| Window behaviour | `NSWindowCollectionBehavior`, `NSScreenSaverWindowLevel` |
| Icon generation | Python + Pillow (build-time only) |
| Permissions | TCC — scoped to the app's own bundle ID |

### Why AppKit and not SwiftUI?
SwiftUI doesn't give you fine-grained control over window levels, borderless panels, or the kind of drag + click + modifier-key handling this app needs. AppKit lets you drop straight down to the metal.

### Why ScreenCaptureKit?
`CGDisplayCreateImage` was deprecated in macOS 15. ScreenCaptureKit is the modern replacement and properly ties the Screen Recording permission to the app bundle rather than to whatever process launches the app.

### The permission problem (and how it's solved)
If you ran this as a Python/Shell script, macOS would grant Screen Recording to Terminal or Python — broad tools you probably don't want having that access. By compiling it as a native `.app` with its own bundle ID (`com.local.screenshot-app`) and ad-hoc code signing it, macOS scopes the permission to this app alone.

---

## Project structure

```
screenshot-app/
├── swift_src/
│   └── main.swift          # The entire app — ~370 lines of Swift
├── build_swift_app.sh      # Build, sign & install script
├── build_app.py            # Python-based icon generator (used by build script)
└── screenshot_app.py       # Original Python prototype (kept for reference)
```

---

## Possible next steps

- Launch at login support
- Configurable icon position (save position between sessions)
- Thumbnail strip showing shots taken in the current session
- Annotate screenshots before PDF export

---

*Built in one day. Sometimes the best tools are the ones you build yourself.*
