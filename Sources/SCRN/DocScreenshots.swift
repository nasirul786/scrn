#if DEBUG
import AppKit
import WebKit
import SCRNCore

/// Debug builds only: `SCRN --doc-screenshots <demoDir> <outDir>` makes the README images, then quits. Run it through
/// `scripts/screenshots.sh`. It puts SCRN's windows over an example web page from docs/demo and takes a picture of just those
/// windows, so the Liquid Glass is real and nothing else on the screen is captured. Needs no Screen Recording
/// permission, because an app may always capture its own windows.
@MainActor
enum DocScreenshots {
    static func runIfRequested(app: AppDelegate) -> Bool {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--doc-screenshots"), i + 2 < args.count else { return false }
        let demoDir = URL(fileURLWithPath: args[i + 1]), outDir = URL(fileURLWithPath: args[i + 2])
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        NSApp.appearance = NSAppearance(named: .darkAqua)
        Task {
            await Shoot(app: app, demoDir: demoDir, outDir: outDir).run()
            exit(0)
        }
        return true
    }
}

@MainActor
private final class Shoot {
    let app: AppDelegate
    let demoDir: URL
    let outDir: URL
    let size = CGSize(width: 1400, height: 820)
    let stage: NSWindow

    private let web = WKWebView(frame: .zero)

    /// The area "captured" for the editor, on the stage (points, top-left origin).
    let selection = CGRect(x: 40, y: 58, width: 790, height: 530)

    init(app: AppDelegate, demoDir: URL, outDir: URL) {
        self.app = app
        self.demoDir = demoDir
        self.outDir = outDir
        let visible = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        stage = NSWindow(contentRect: CGRect(x: (visible.midX - size.width / 2).rounded(), y: (visible.midY - size.height / 2).rounded(),
                                             width: size.width, height: size.height),
                         styleMask: [.borderless], backing: .buffered, defer: false)
        stage.isReleasedWhenClosed = false
        stage.hasShadow = false
    }

    func run() async {
        NSApp.activate(ignoringOtherApps: true)
        web.frame = CGRect(origin: .zero, size: size)
        stage.contentView = NSView(frame: web.frame)
        stage.contentView?.addSubview(web)
        stage.orderFrontRegardless()

        // Settings, over the first article.
        await open("bread")
        SettingsWindow.show(app: app)
        guard let settings = NSApp.windows.first(where: { $0.title == "SCRN Settings" }) else { fail("no settings window") }
        place(settings, topLeft: CGPoint(x: 460, y: 66))
        seat(settings)
        await settle()
        write(shoot([stage, settings], in: CGRect(x: 240, y: 0, width: 920, height: size.height)), "settings")
        settings.orderOut(nil)

        // The area the editor will show, at full resolution like a real capture.
        await open("lighthouses")
        let captured = Capture(image: shoot([stage], in: selection), pointSize: selection.size)

        // Dragging out that area.
        let overlay = NSWindow(contentRect: stage.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        overlay.isReleasedWhenClosed = false
        overlay.isOpaque = false
        overlay.backgroundColor = .clear
        overlay.contentView = SelectionOverlay.docView(size: size, selection: CGRect(
            x: selection.minX, y: size.height - selection.maxY, width: selection.width, height: selection.height))
        overlay.orderFrontRegardless()
        await settle()
        write(withCrosshair(shoot([stage, overlay], in: CGRect(origin: .zero, size: size))), "area-selection")
        overlay.orderOut(nil)

        // The preview after a capture.
        PreviewPanel.show(captured, onSave: {}, onCopy: {}, onEdit: {})
        await settle()
        guard let preview = NSApp.windows.first(where: { $0 is NSPanel && $0.isVisible && $0.level == .floating }) else { fail("no preview panel") }
        place(preview, topLeft: CGPoint(x: size.width - preview.frame.width - 24, y: size.height - preview.frame.height - 24))
        await settle()
        write(shoot([stage, preview], around: preview, padding: 24), "preview")

        // A menu bar along the top, with the page moved down below it.
        let bar = NSImageView(frame: CGRect(x: 0, y: size.height - 26, width: size.width, height: 26))
        bar.image = render(size: bar.frame.size) { r in
            NSColor(srgbRed: 0.07, green: 0.20, blue: 0.23, alpha: 1).setFill()
            r.fill()
            self.menuIconX = drawMenuBar(in: r)
        }
        stage.contentView?.addSubview(bar)
        web.frame.origin.y = -26
        await settle()

        // The editor, with a drawing selected.
        let editor = EditorWindowController(capture: captured, settings: AppSettings(defaults: UserDefaults(suiteName: "scrn-doc-screenshots")!))
        guard let window = editor.window else { fail("no editor window") }
        editor.present()
        place(window, topLeft: CGPoint(x: 40, y: 88))
        seat(window)
        await annotate(editor)
        await settle()
        write(shoot([stage, window], in: CGRect(x: 0, y: 26, width: 1000, height: size.height - 26)), "editor")

        // Everything together, with the menu open.
        await settle()
        shootMenu { menuWindows, menu in
            self.write(self.shoot([self.stage, window, preview] + menuWindows, in: CGRect(origin: .zero, size: self.size)), "hero")
            let left = max(self.topLeft(of: menu).x - 60, 0)
            self.write(self.shoot([self.stage] + menuWindows, in: CGRect(x: left, y: 0, width: self.size.width - left, height: menu.frame.height + 60)), "menu")
        }
    }

    // MARK: Stage

    private var menuIconX: CGFloat = 0

    private func open(_ page: String) async {
        web.loadFileURL(demoDir.appendingPathComponent("\(page).html"), allowingReadAccessTo: demoDir)
        await settle()
        while web.isLoading { await settle() }
        await settle()
    }

    /// The window's frosted backdrop blurs what's behind the window, which a picture of chosen windows can't
    /// include. So put that same piece of the page inside the window and let the same material blur it there.
    private func seat(_ window: NSWindow) {
        guard let content = window.contentView, let frame = content.superview, let backdrop = backdrop(in: content) else { fail("no backdrop") }
        let behind = NSImageView(frame: frame.bounds)
        behind.image = NSImage(cgImage: shoot([stage], in: CGRect(origin: topLeft(of: window), size: window.frame.size)), size: window.frame.size)
        behind.wantsLayer = true
        behind.layer?.cornerRadius = 16
        behind.layer?.masksToBounds = true
        frame.addSubview(behind, positioned: .below, relativeTo: content)
        backdrop.blendingMode = .withinWindow
    }

    private func backdrop(in view: NSView) -> NSVisualEffectView? {
        if let v = view as? NSVisualEffectView, v.blendingMode == .behindWindow { return v }
        for sub in view.subviews { if let v = backdrop(in: sub) { return v } }
        return nil
    }

    private func place(_ window: NSWindow, topLeft p: CGPoint) {
        window.setFrameTopLeftPoint(CGPoint(x: stage.frame.minX + p.x, y: stage.frame.maxY - p.y))
    }

    private func topLeft(of window: NSWindow) -> CGPoint {
        CGPoint(x: window.frame.minX - stage.frame.minX, y: stage.frame.maxY - window.frame.maxY)
    }

    /// Gives the window server time to draw the glass.
    private func settle() async { try? await Task.sleep(for: .milliseconds(900)) }

    private func fail(_ message: String) -> Never {
        fputs("doc-screenshots: \(message)\n", stderr)
        exit(1)
    }

    // MARK: Capturing our own windows

    private typealias CreateImage = @convention(c) (CGRect, CFArray, UInt32) -> Unmanaged<CGImage>?

    /// `windows` go from back to front. `rect` is on the stage, in points from its top left.
    private func shoot(_ windows: [NSWindow], in rect: CGRect) -> CGImage {
        // Swift hides this call in favour of ScreenCaptureKit, which would ask for Screen Recording permission
        // even for our own windows.
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImageFromArray") else { fail("window capture is unavailable") }
        let create = unsafeBitCast(symbol, to: CreateImage.self)
        let origin = CGPoint(x: stage.frame.minX + rect.minX, y: NSScreen.screens[0].frame.height - stage.frame.maxY + rect.minY)
        var ids: [UnsafeRawPointer?] = windows.reversed().map { UnsafeRawPointer(bitPattern: UInt($0.windowNumber)) }
        let list = CFArrayCreate(nil, &ids, ids.count, nil)!
        let bestResolution: UInt32 = 1 << 3
        guard let image = create(CGRect(origin: origin, size: rect.size), list, bestResolution)?.takeRetainedValue() else { fail("capture failed") }
        return image
    }

    private func shoot(_ windows: [NSWindow], around window: NSWindow, padding: CGFloat) -> CGImage {
        let rect = CGRect(origin: topLeft(of: window), size: window.frame.size).insetBy(dx: -padding, dy: -padding)
        return shoot(windows, in: rect.intersection(CGRect(origin: .zero, size: size)))
    }

    /// Opens the real menu and calls `body` with its windows while it's showing.
    private func shootMenu(_ body: @escaping (_ windows: [NSWindow], _ menu: NSWindow) -> Void) {
        let status = StatusMenu(target: app)
        status.rebuild(hotkeys: app.settings.allHotkeys)
        guard let menu = status.statusItem.menu else { fail("no menu") }
        let before = Set(NSApp.windows.map(\.windowNumber))
        let timer = Timer(timeInterval: 1, repeats: false) { _ in
            MainActor.assumeIsolated {
                let new = NSApp.windows.filter { $0.isVisible && !before.contains($0.windowNumber) && $0.frame.width > 100 }
                if let main = new.first(where: { "\(type(of: $0))".contains("Menu") }) { body(new, main) }
                menu.cancelTracking()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        menu.popUp(positioning: nil, at: CGPoint(x: stage.frame.minX + menuIconX - 14, y: stage.frame.maxY - 30), in: nil)
        NSStatusBar.system.removeStatusItem(status.statusItem)
    }

    // MARK: Content

    /// Where an element of the page is in the captured area.
    private func element(_ id: String) async -> CGRect {
        let script = "(() => { const r = document.getElementById('\(id)').getBoundingClientRect(); return [r.x, r.y, r.width, r.height] })()"
        guard let v = try? await web.evaluateJavaScript(script) as? [Double], v.count == 4 else { fail("no element \(id)") }
        return CGRect(x: v[0], y: v[1], width: v[2], height: v[3]).offsetBy(dx: -selection.minX, dy: -selection.minY)
    }

    /// Marks up the article with real mouse events.
    private func annotate(_ editor: EditorWindowController) async {
        let title = await element("blinks"), times = await element("times"), tern = await element("tern")
        let canvas = editor.canvas
        editor.window?.layoutIfNeeded()
        let r = canvas.imageRect, s = r.width / canvas.imagePointSize.width
        func drag(_ points: [CGPoint]) {
            let p = points.map { CGPoint(x: r.minX + $0.x * s, y: r.minY + $0.y * s) }
            mouse(.leftMouseDown, p[0], canvas)
            for q in p.dropFirst() { mouse(.leftMouseDragged, q, canvas) }
            mouse(.leftMouseUp, p.last!, canvas)
        }
        func draw(_ tool: Tool, _ color: RGBA, _ width: CGFloat, fill: RGBA? = nil, _ points: [CGPoint]) {
            editor.selectTool(tool)
            canvas.style = ShapeStyle(stroke: color, lineWidth: width, fill: fill)
            drag(points)
        }
        let red = RGBA(r: 1, g: 0.23, b: 0.19), blue = RGBA(r: 0, g: 0.48, b: 1), orange = RGBA(r: 1, g: 0.58, b: 0)
        draw(.brush, orange, 6, (0...30).map { k in
            CGPoint(x: title.minX + title.width * CGFloat(k) / 30, y: title.maxY + 1 + 4 * sin(CGFloat(k) / 2))
        })
        draw(.circle, blue, 4, [CGPoint(x: times.minX - 16, y: times.minY - 8), CGPoint(x: times.maxX + 16, y: times.maxY + 8)])
        draw(.arrow, red, 7, [CGPoint(x: tern.maxX - 60, y: tern.minY - 96), CGPoint(x: tern.maxX - 210, y: tern.minY - 10)])
        draw(.box, red, 4, fill: RGBA(r: 1, g: 0.8, b: 0, a: 0.3), [CGPoint(x: tern.minX - 2, y: tern.minY), CGPoint(x: tern.maxX + 2, y: tern.maxY)])
        editor.toolbar.picker.finishAnimation()
        drag([CGPoint(x: tern.midX, y: tern.midY)]) // select the box
    }

    private func withCrosshair(_ image: CGImage) -> CGImage {
        render(size: size) { r in
            NSImage(cgImage: image, size: r.size).draw(in: r)
            let cursor = NSCursor.crosshair, c = cursor.image.size
            let corner = CGPoint(x: self.selection.maxX, y: r.height - self.selection.maxY)
            cursor.image.draw(in: CGRect(x: corner.x - cursor.hotSpot.x, y: corner.y - (c.height - cursor.hotSpot.y), width: c.width, height: c.height))
        }.cgImage(forProposedRect: nil, context: nil, hints: nil)!
    }

    private func write(_ image: CGImage, _ name: String) {
        let rep = NSBitmapImageRep(cgImage: image)
        let url = outDir.appendingPathComponent("\(name).jpg")
        guard let data = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.9]), (try? data.write(to: url)) != nil else { fail("couldn't write \(name)") }
        print("wrote \(url.lastPathComponent) \(image.width)x\(image.height)")
    }
}

// MARK: - Drawing helpers

@MainActor private let scale: CGFloat = 2

/// Renders at 2x into a bitmap-backed NSImage; `draw` works in points with a bottom-left origin.
@MainActor private func render(size: CGSize, _ draw: (CGRect) -> Void) -> NSImage {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    draw(CGRect(origin: .zero, size: size))
    NSGraphicsContext.restoreGraphicsState()
    let image = NSImage(size: size)
    image.addRepresentation(rep)
    return image
}

/// A translucent menu bar along the top with SCRN's icon highlighted. Returns the icon's left x.
@discardableResult
private func drawMenuBar(in r: CGRect, compact: Bool = false) -> CGFloat {
    let height: CGFloat = 26
    let bar = CGRect(x: r.minX, y: r.maxY - height, width: r.width, height: height)
    NSColor.black.withAlphaComponent(0.28).setFill()
    bar.fill()

    let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: NSColor.white]
    var x = r.maxX - 14
    func text(_ s: String) {
        let size = (s as NSString).size(withAttributes: attrs)
        x -= size.width
        (s as NSString).draw(at: CGPoint(x: x, y: bar.midY - size.height / 2), withAttributes: attrs)
        x -= 16
    }
    func symbol(_ name: String, highlighted: Bool = false) -> CGFloat {
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium).applying(.init(paletteColors: [.white]))
        guard let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) else { return x }
        let s = img.size
        x -= s.width
        let rect = CGRect(x: x, y: bar.midY - s.height / 2, width: s.width, height: s.height)
        if highlighted {
            NSColor.white.withAlphaComponent(0.22).setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: -8, dy: -3).offsetBy(dx: 0, dy: 0), xRadius: 6, yRadius: 6).fill()
        }
        img.draw(in: rect)
        let left = x
        x -= 18
        return left
    }
    text(compact ? "10:32" : "Mon 14 Dec  10:32")
    if !compact {
        _ = symbol("magnifyingglass")
        _ = symbol("wifi")
        _ = symbol("battery.100percent")
    }
    return symbol("camera.viewfinder", highlighted: true)
}

@MainActor private func mouse(_ type: NSEvent.EventType, _ viewPoint: CGPoint, _ view: NSView) {
    let inWindow = view.convert(viewPoint, to: nil)
    guard let e = NSEvent.mouseEvent(with: type, location: inWindow, modifierFlags: [], timestamp: 0,
                                     windowNumber: view.window?.windowNumber ?? 0, context: nil,
                                     eventNumber: 0, clickCount: 1, pressure: 1) else { return }
    switch type {
    case .leftMouseDown: view.mouseDown(with: e)
    case .leftMouseDragged: view.mouseDragged(with: e)
    default: view.mouseUp(with: e)
    }
}
#endif
