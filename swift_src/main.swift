import Cocoa
import PDFKit
import Foundation
import ScreenCaptureKit

// MARK: - Persistence

let configURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent(".screenshot_app_config.json")
let stateURL  = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent(".screenshot_app_state.json")
let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!

struct AppState {
    var folder: URL
    var sessionPaths: [URL]
}

func loadState() -> AppState {
    let defaultFolder = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Screenshots")
    if let data = try? Data(contentsOf: stateURL),
       let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
       let folderPath = json["folder"] as? String {
        let folder = URL(fileURLWithPath: folderPath)
        let paths  = (json["sessionPaths"] as? [String] ?? []).map { URL(fileURLWithPath: $0) }
        let existing = paths.filter { FileManager.default.fileExists(atPath: $0.path) }
        return AppState(folder: folder, sessionPaths: existing)
    }
    return AppState(folder: defaultFolder, sessionPaths: [])
}

func saveState(folder: URL, sessionPaths: [URL]) {
    let json: [String: Any] = [
        "folder":       folder.path,
        "sessionPaths": sessionPaths.map { $0.path }
    ]
    if let data = try? JSONSerialization.data(withJSONObject: json) {
        try? data.write(to: stateURL)
    }
}

// MARK: - Startup dialogs

func pickFolder(initial: URL) -> URL? {
    let panel = NSOpenPanel()
    panel.message            = "Where should screenshots be saved?"
    panel.prompt             = "Choose"
    panel.canChooseFiles       = false
    panel.canChooseDirectories = true
    panel.canCreateDirectories = true
    panel.directoryURL         = initial
    return panel.runModal() == .OK ? panel.url : nil
}

enum StartupChoice { case continueSession, changeFolder }

func askContinue(count: Int, folder: URL) -> StartupChoice {
    let alert = NSAlert()
    alert.messageText     = "Continue previous session?"
    alert.informativeText = "\(count) screenshot\(count == 1 ? "" : "s") in \"\(folder.lastPathComponent)\" haven't been exported to PDF yet."
    alert.addButton(withTitle: "Continue")
    alert.addButton(withTitle: "Change folder")
    return alert.runModal() == .alertFirstButtonReturn ? .continueSession : .changeFolder
}

// MARK: - Icon View

class IconView: NSView {

    private let orange    = NSColor(red: 232/255, green: 98/255,  blue: 58/255,  alpha: 1)
    private let orangeHov = NSColor(red: 255/255, green: 122/255, blue: 80/255,  alpha: 1)
    private let green     = NSColor(red: 166/255, green: 227/255, blue: 161/255, alpha: 1)
    private let purple    = NSColor(red: 124/255, green: 106/255, blue: 247/255, alpha: 1)
    private let red       = NSColor(red: 224/255, green: 108/255, blue: 117/255, alpha: 1)

    private var bgColor: NSColor
    var folder: URL
    var sessionPaths: [URL]

    private var dragStart:  NSPoint = .zero
    private var didDrag   = false
    private var downFlags: NSEvent.ModifierFlags = []
    private var isFlashing = false

    private let closeCenter = NSPoint(x: 13, y: 13)
    private let closeRadius: CGFloat = 9

    override var isFlipped: Bool { true }

    init(frame: NSRect, folder: URL, sessionPaths: [URL]) {
        self.folder       = folder
        self.sessionPaths = sessionPaths
        self.bgColor      = NSColor(red: 232/255, green: 98/255, blue: 58/255, alpha: 1)
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { fatalError() }

    // ── Drawing ──────────────────────────────────────────────────────────────

    override func draw(_ dirty: NSRect) {
        // Background
        let r  = bounds.width * 0.22
        let bg = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
                              xRadius: r, yRadius: r)
        bgColor.setFill()
        bg.fill()

        // Camera icon (coords in flipped space: 0,0 = top-left)
        let s = bounds.width / 68
        NSColor.white.setFill()

        // Body
        let body = NSRect(x: 7*s, y: 20*s, width: 54*s, height: 34*s)
        NSBezierPath(roundedRect: body, xRadius: 5*s, yRadius: 5*s).fill()

        // Viewfinder bump
        let bump = NSRect(x: 22*s, y: 13*s, width: 16*s, height: 9*s)
        NSBezierPath(roundedRect: bump, xRadius: 3*s, yRadius: 3*s).fill()

        // Lens: orange cutout circle
        let lx = bounds.midX, ly = 37*s, lr = 11*s
        bgColor.setFill()
        NSBezierPath(ovalIn: NSRect(x: lx-lr, y: ly-lr, width: lr*2, height: lr*2)).fill()

        // Lens inner ring (white)
        let ir = 7.5*s
        NSColor.white.setFill()
        NSBezierPath(ovalIn: NSRect(x: lx-ir, y: ly-ir, width: ir*2, height: ir*2)).fill()

        // Lens center dot (orange — the "click")
        let cr = 3.5*s
        bgColor.setFill()
        NSBezierPath(ovalIn: NSRect(x: lx-cr, y: ly-cr, width: cr*2, height: cr*2)).fill()

        // Close button (×)
        let closeBg = NSBezierPath(ovalIn: NSRect(
            x: closeCenter.x - closeRadius, y: closeCenter.y - closeRadius,
            width: closeRadius * 2,         height: closeRadius * 2))
        NSColor(white: 0, alpha: 0.45).setFill()
        closeBg.fill()
        let xOff: CGFloat = 4
        NSColor.white.setStroke()
        let xPath = NSBezierPath()
        xPath.move(to: NSPoint(x: closeCenter.x - xOff, y: closeCenter.y - xOff))
        xPath.line(to: NSPoint(x: closeCenter.x + xOff, y: closeCenter.y + xOff))
        xPath.move(to: NSPoint(x: closeCenter.x + xOff, y: closeCenter.y - xOff))
        xPath.line(to: NSPoint(x: closeCenter.x - xOff, y: closeCenter.y + xOff))
        xPath.lineWidth    = 1.8
        xPath.lineCapStyle = .round
        xPath.stroke()
    }

    // ── Mouse ────────────────────────────────────────────────────────────────

    override func mouseDown(with e: NSEvent) {
        dragStart  = e.locationInWindow
        didDrag    = false
        downFlags  = e.modifierFlags   // capture flags at press time, not release
    }

    override func mouseDragged(with e: NSEvent) {
        didDrag = true
        let loc = e.locationInWindow
        if let w = window {
            w.setFrameOrigin(NSPoint(x: w.frame.minX + loc.x - dragStart.x,
                                     y: w.frame.minY + loc.y - dragStart.y))
        }
    }

    override func mouseUp(with e: NSEvent) {
        guard !didDrag else { return }
        let loc     = convert(e.locationInWindow, from: nil)
        let cmdHeld = downFlags.contains(.command)
        if hitClose(loc) {
            NSApp.terminate(nil)
        } else if cmdHeld {
            exportPDF()
        } else {
            takeScreenshot()
        }
    }

    override func mouseEntered(with e: NSEvent) { if !isFlashing { bgColor = orangeHov; display() } }
    override func mouseExited(with e: NSEvent)  { if !isFlashing { bgColor = orange;    display() } }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways], owner: self))
    }

    override func rightMouseDown(with e: NSEvent) {
        let menu = NSMenu()

        let exportItem = menu.addItem(withTitle: "Export to PDF  (\u{2318}+click)",
                                      action: #selector(exportPDF), keyEquivalent: "")
        exportItem.target   = self
        exportItem.isEnabled = !sessionPaths.isEmpty

        menu.addItem(.separator())

        let folderItem = menu.addItem(withTitle: "Change folder…",
                                      action: #selector(changeFolder), keyEquivalent: "")
        folderItem.target = self

        NSMenu.popUpContextMenu(menu, with: e, for: self)
    }

    // ── Helpers ───────────────────────────────────────────────────────────────

    private func hitClose(_ pt: NSPoint) -> Bool {
        let dx = pt.x - closeCenter.x
        let dy = pt.y - closeCenter.y
        return (dx * dx + dy * dy) <= (closeRadius * closeRadius)
    }

    private func flash(_ color: NSColor) {
        bgColor = color
        display()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            self.bgColor = self.orange
            self.display()
        }
    }

    private func showCaptureError(_ error: Error) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle     = .warning
        alert.messageText    = "Screenshot failed"
        let msg = error.localizedDescription.lowercased()
        if msg.contains("permission") || msg.contains("access") || msg.contains("denied") || msg.contains("not authorized") {
            alert.informativeText = "Screen Recording permission was reset. Please re-enable it in System Settings."
            alert.addButton(withTitle: "Open System Settings")
            alert.addButton(withTitle: "Cancel")
            if alert.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
            }
        } else {
            alert.informativeText = error.localizedDescription
            alert.addButton(withTitle: "OK")
            alert.runModal()
        }
    }

    // ── Screenshot ───────────────────────────────────────────────────────────

    func takeScreenshot() {
        window?.orderOut(nil)

        let ts: String = {
            let f = DateFormatter(); f.dateFormat = "yyyyMMdd_HHmmss"
            return f.string(from: Date())
        }()
        let dest = folder.appendingPathComponent("screenshot_\(ts).png")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        Task {
            var captured = false
            var captureError: Error? = nil
            do {
                let content = try await SCShareableContent.current
                guard let display = content.displays.first else { return }
                let filter = SCContentFilter(display: display,
                                             excludingApplications: [], exceptingWindows: [])
                let config = SCStreamConfiguration()
                config.width  = display.width
                config.height = display.height

                let image = try await SCScreenshotManager.captureImage(
                    contentFilter: filter, configuration: config)
                let rep = NSBitmapImageRep(cgImage: image)
                if let data = rep.representation(using: .png, properties: [:]) {
                    try data.write(to: dest)
                    captured = true
                    await MainActor.run { [weak self] in
                        self?.sessionPaths.append(dest)
                        if let self { saveState(folder: self.folder, sessionPaths: self.sessionPaths) }
                    }
                }
            } catch {
                captureError = error
            }

            await MainActor.run { [weak self] in
                guard let self else { return }
                // Set colour BEFORE the window appears so the first draw is already correct
                self.isFlashing = true
                self.bgColor = captured ? self.green : self.red
                self.window?.makeKeyAndOrderFront(nil)
                self.display()
                // Return to orange after 800ms
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                    guard let self else { return }
                    self.isFlashing = false
                    self.bgColor = self.orange
                    self.display()
                    if !captured, let err = captureError {
                        self.showCaptureError(err)
                    }
                }
            }
        }
    }

    // ── PDF export ───────────────────────────────────────────────────────────

    @objc func exportPDF() {
        guard !sessionPaths.isEmpty else {
            let alert = NSAlert()
            alert.messageText     = "No screenshots yet"
            alert.informativeText = "Take some screenshots first, then \u{2318}+click to export."
            alert.runModal()
            return
        }

        // Bring app forward so the save panel is visible
        NSApp.activate(ignoringOtherApps: true)

        let ts: String = {
            let f = DateFormatter(); f.dateFormat = "yyyyMMdd_HHmmss"
            return f.string(from: Date())
        }()

        let savePanel                    = NSSavePanel()
        savePanel.title                  = "Save Screenshots as PDF"
        savePanel.nameFieldLabel         = "File name:"
        savePanel.nameFieldStringValue   = "screenshots_\(ts)"
        savePanel.directoryURL           = documentsURL
        savePanel.canCreateDirectories   = true
        if #available(macOS 12.0, *) {
            savePanel.allowedContentTypes = [.pdf]
        } else {
            savePanel.allowedFileTypes = ["pdf"]
        }

        guard savePanel.runModal() == .OK, let pdfURL = savePanel.url else { return }

        flash(purple)

        let doc = PDFDocument()
        for (i, path) in sessionPaths.enumerated() {
            if let img = NSImage(contentsOf: path), let page = PDFPage(image: img) {
                doc.insert(page, at: i)
            }
        }
        doc.write(to: pdfURL)
        NSWorkspace.shared.open(pdfURL)

        sessionPaths = []
        saveState(folder: folder, sessionPaths: [])
    }

    @objc func changeFolder() {
        if let chosen = pickFolder(initial: folder) {
            folder = chosen
            saveState(folder: folder, sessionPaths: sessionPaths)
        }
    }
}

// MARK: - App Delegate

class AppDelegate: NSObject, NSApplicationDelegate {
    var panel: NSPanel!

    func applicationDidFinishLaunching(_ note: Notification) {
        let state = loadState()
        var folder       = state.folder
        var sessionPaths = state.sessionPaths

        if !sessionPaths.isEmpty {
            // Pending screenshots — ask user
            switch askContinue(count: sessionPaths.count, folder: folder) {
            case .continueSession:
                break   // keep folder + sessionPaths as-is
            case .changeFolder:
                guard let chosen = pickFolder(initial: folder) else { NSApp.terminate(nil); return }
                folder       = chosen
                sessionPaths = []
            }
        } else {
            // Fresh start — always ask for folder
            guard let chosen = pickFolder(initial: folder) else { NSApp.terminate(nil); return }
            folder = chosen
        }

        saveState(folder: folder, sessionPaths: sessionPaths)
        setupPanel(folder: folder, sessionPaths: sessionPaths)
    }

    func applicationWillTerminate(_ note: Notification) {
        if let view = panel?.contentView as? IconView {
            saveState(folder: view.folder, sessionPaths: view.sessionPaths)
        }
    }

    private func setupPanel(folder: URL, sessionPaths: [URL]) {
        let size: CGFloat = 68
        guard let screen = NSScreen.main else { return }

        let x = screen.frame.maxX - size - 20
        let y = screen.frame.maxY - size - 20

        panel = NSPanel(
            contentRect: NSRect(x: x, y: y, width: size, height: size),
            styleMask:   [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing:     .buffered,
            defer:       false
        )
        panel.level              = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)))
        panel.isOpaque           = false
        panel.backgroundColor    = .clear
        panel.hasShadow          = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

        panel.contentView = IconView(frame: NSRect(x: 0, y: 0, width: size, height: size),
                                     folder: folder, sessionPaths: sessionPaths)
        panel.makeKeyAndOrderFront(nil)
    }
}

// MARK: - Entry point

let app      = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
