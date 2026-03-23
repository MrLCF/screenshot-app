#!/usr/bin/env python3
"""Screenshot App — floating icon, top-right corner"""

import json
import math
import subprocess
import tkinter as tk
from datetime import datetime
from pathlib import Path
from tkinter import filedialog

CONFIG_FILE = Path.home() / ".screenshot_app_config.json"
DEFAULT_FOLDER = Path.home() / "Screenshots"

SIZE     = 68
RADIUS   = 16
ORANGE   = "#E8623A"
ORANGE_H = "#FF7A50"
FLASH    = "#a6e3a1"
TRANSP   = "systemTransparent"
MARGIN   = 20

# ── Window level above fullscreen ─────────────────────────────────────────────
SCREEN_SAVER_LEVEL = 1000   # sits above NSFullScreenWindowLevel (14)

NSWindowCollectionBehaviorCanJoinAllSpaces = 1 << 0
NSWindowCollectionBehaviorStationary       = 1 << 4
NSWindowCollectionBehaviorIgnoresCycle     = 1 << 6


def raise_window_level(tk_root):
    """Push the Cocoa window above fullscreen spaces."""
    try:
        from AppKit import NSApp
        tk_root.update_idletasks()
        for win in NSApp.windows():
            win.setLevel_(SCREEN_SAVER_LEVEL)
            win.setCollectionBehavior_(
                NSWindowCollectionBehaviorCanJoinAllSpaces |
                NSWindowCollectionBehaviorStationary |
                NSWindowCollectionBehaviorIgnoresCycle
            )
    except Exception:
        pass


def load_config():
    if CONFIG_FILE.exists():
        try:
            return json.loads(CONFIG_FILE.read_text())
        except Exception:
            pass
    return {}


def save_config(data):
    CONFIG_FILE.write_text(json.dumps(data))


def draw_rounded_rect(canvas, x1, y1, x2, y2, r, color):
    canvas.create_rectangle(x1+r, y1,     x2-r, y2,     fill=color, outline="")
    canvas.create_rectangle(x1,   y1+r,   x2,   y2-r,   fill=color, outline="")
    canvas.create_oval(x1,      y1,      x1+2*r, y1+2*r, fill=color, outline="")
    canvas.create_oval(x2-2*r,  y1,      x2,     y1+2*r, fill=color, outline="")
    canvas.create_oval(x1,      y2-2*r,  x1+2*r, y2,     fill=color, outline="")
    canvas.create_oval(x2-2*r,  y2-2*r,  x2,     y2,     fill=color, outline="")


def draw_asterisk(canvas, cx, cy, r, color, width=3.5):
    for i in range(6):
        angle = math.radians(i * 30)
        x1 = cx + r * math.cos(angle)
        y1 = cy + r * math.sin(angle)
        x2 = cx - r * math.cos(angle)
        y2 = cy - r * math.sin(angle)
        canvas.create_line(x1, y1, x2, y2,
                           fill=color, width=width, capstyle="round")


class ScreenshotIcon(tk.Tk):
    def __init__(self):
        super().__init__()

        cfg = load_config()
        self.folder = Path(cfg.get("folder", str(DEFAULT_FOLDER)))
        self.session_paths = []

        self.overrideredirect(True)
        self.wm_attributes("-topmost", True)
        self.wm_attributes("-transparent", True)
        self.configure(bg=TRANSP)
        self.geometry(f"{SIZE}x{SIZE}")

        self.canvas = tk.Canvas(self, width=SIZE, height=SIZE,
                                bg=TRANSP, highlightthickness=0)
        self.canvas.pack()
        self._draw(ORANGE)
        self._position_top_right()

        # Raise above fullscreen after window is ready
        self.after(100, lambda: raise_window_level(self))

        # Drag
        self._dragged = False
        self.canvas.bind("<ButtonPress-1>",   self._on_press)
        self.canvas.bind("<B1-Motion>",       self._on_drag)
        self.canvas.bind("<ButtonRelease-1>", self._on_release)

        # Right-click menu
        self.menu = tk.Menu(self, tearoff=0, bg="#2a2a3e", fg="#cdd6f4",
                            activebackground="#7c6af7", activeforeground="white",
                            bd=0, relief="flat")
        self.menu.add_command(label="Export to PDF", command=self._export_pdf)
        self.menu.add_separator()
        self.menu.add_command(label="Change folder…", command=self._change_folder)
        self.menu.add_separator()
        self.menu.add_command(label="Quit", command=self._quit)
        self.canvas.bind("<Button-2>",         self._show_menu)
        self.canvas.bind("<Control-Button-1>", self._show_menu)

    # ── Drawing ───────────────────────────────────────────────────────────────

    def _draw(self, bg_color):
        self.canvas.delete("all")
        draw_rounded_rect(self.canvas, 0, 0, SIZE, SIZE, RADIUS, bg_color)
        draw_asterisk(self.canvas, SIZE/2, SIZE/2, SIZE*0.28, "white", width=3.5)

    # ── Positioning ───────────────────────────────────────────────────────────

    def _position_top_right(self):
        self.update_idletasks()
        sw = self.winfo_screenwidth()
        self.geometry(f"{SIZE}x{SIZE}+{sw - SIZE - MARGIN}+{MARGIN}")

    # ── Drag ──────────────────────────────────────────────────────────────────

    def _on_press(self, event):
        self._drag_x = event.x
        self._drag_y = event.y
        self._dragged = False

    def _on_drag(self, event):
        dx = event.x - self._drag_x
        dy = event.y - self._drag_y
        if abs(dx) > 3 or abs(dy) > 3:
            self._dragged = True
        self.geometry(f"+{self.winfo_x() + dx}+{self.winfo_y() + dy}")

    def _on_release(self, event):
        if not self._dragged:
            self._take_screenshot()

    # ── Screenshot ────────────────────────────────────────────────────────────

    def _take_screenshot(self):
        self._draw(ORANGE_H)
        self.update()
        self.withdraw()
        self.after(250, self._do_capture)

    def _do_capture(self):
        self.folder.mkdir(parents=True, exist_ok=True)
        ts = datetime.now().strftime("%Y%m%d_%H%M%S")
        path = self.folder / f"screenshot_{ts}.png"
        try:
            subprocess.run(["screencapture", "-x", str(path)], check=True)
            self.session_paths.append(path)
        except Exception:
            pass
        self.deiconify()
        self.lift()
        raise_window_level(self)
        self._draw(FLASH)
        self.after(400, lambda: self._draw(ORANGE))

    # ── PDF export ────────────────────────────────────────────────────────────

    def _export_pdf(self):
        if not self.session_paths:
            return
        self._draw("#7c6af7")   # purple = working
        try:
            from PIL import Image
            images = [Image.open(p).convert("RGB")
                      for p in self.session_paths if p.exists()]
            if images:
                ts = datetime.now().strftime("%Y%m%d_%H%M%S")
                pdf_path = self.folder / f"screenshots_{ts}.pdf"
                images[0].save(pdf_path, save_all=True, append_images=images[1:])
                subprocess.run(["open", str(pdf_path)])
        except Exception:
            pass
        self.session_paths = []
        self._draw(ORANGE)

    # ── Helpers ───────────────────────────────────────────────────────────────

    def _change_folder(self):
        chosen = filedialog.askdirectory(
            title="Choose screenshot folder",
            initialdir=str(self.folder),
        )
        if chosen:
            self.folder = Path(chosen)
            save_config({"folder": chosen})

    def _show_menu(self, event):
        self.menu.tk_popup(event.x_root, event.y_root)

    def _quit(self):
        self.destroy()


if __name__ == "__main__":
    app = ScreenshotIcon()
    app.mainloop()
