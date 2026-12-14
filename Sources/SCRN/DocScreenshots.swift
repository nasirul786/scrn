#if DEBUG
import AppKit
import SCRNCore

/// Debug builds only: `SCRN --doc-screenshots <outDir>` renders the README images from SCRN's real windows
/// (menu, area overlay, preview, editor, settings), placed on a generated wallpaper, then quits.
/// Run it through `scripts/screenshots.sh`. Needs no Screen Recording permission: nothing is captured from the screen.
@MainActor
enum DocScreenshots {
    static func runIfRequested(app: AppDelegate) -> Bool {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--doc-screenshots"), i + 1 < args.count else { return false }
        let outDir = URL(fileURLWithPath: args[i + 1])
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        NSApp.appearance = NSAppearance(named: .darkAqua)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            MainActor.assumeIsolated { Run(app: app, outDir: outDir).start() }
        }
        return true
    }

    // MARK: - The run

    @MainActor private final class Run {
        let app: AppDelegate
        let outDir: URL
        var settingsShot: NSImage!
        var editorShot: NSImage!
        var previewShot: NSImage!
        var menuShot: NSImage!
        var capture: Capture!

        /// The desktop scene that gets "captured": wallpaper with the Settings window on it (points, top-left origin).
        let sceneSize = CGSize(width: 1180, height: 700)
        let settingsTopLeft = CGPoint(x: 560, y: 54)
        /// The area the user drags out in the scene (top-left origin).
        let selection = CGRect(x: 300, y: 34, width: 760, height: 470)

        init(app: AppDelegate, outDir: URL) {
            self.app = app
            self.outDir = outDir
        }

        func start() {
            // 1. Settings window.
            SettingsWindow.show(app: app)
            guard let settingsWindow = NSApp.windows.first(where: { $0.title == "SCRN Settings" }) else { exit(3) }
            settingsWindow.layoutIfNeeded()
            settingsWindow.displayIfNeeded()
            settingsShot = windowImage(settingsWindow)
            settingsWindow.orderOut(nil)

            // 2. The captured area, rendered from the scene at 2x like a Retina capture.
            let scene = sceneImage()
            let crop = render(size: selection.size) { r in
                scene.draw(in: CGRect(x: -self.selection.minX, y: -(self.sceneSize.height - self.selection.maxY),
                                      width: self.sceneSize.width, height: self.sceneSize.height))
            }
            guard let cg = crop.cgImage else { exit(4) }
            capture = Capture(image: cg, pointSize: selection.size)

            // 3. Editor with annotations.
            editorShot = editorImage()

            // 4. Preview panel (it slides in, so give it a moment).
            PreviewPanel.show(capture, onSave: {}, onCopy: {}, onEdit: {})
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                MainActor.assumeIsolated {
                    if let panel = NSApp.windows.first(where: { $0 is NSPanel && $0.isVisible && $0.frame.width > 200 }),
                       let view = panel.contentView {
                        self.previewShot = viewImage(view)
                        panel.orderOut(nil)
                    }
                    // 5. Menu (pops up modally; captured from inside its tracking loop).
                    self.menuShot = self.menuImage()
                    self.writeAll()
                    exit(0)
                }
            }
        }

        private func sceneImage() -> NSImage {
            render(size: sceneSize) { r in
                drawWallpaper(in: r)
                drawWindow(self.settingsShot, at: topLeftRect(self.settingsTopLeft, self.settingsShot.size, in: r))
            }
        }

        private func editorImage() -> NSImage {
            let editor = EditorWindowController(capture: capture, settings: app.settings)
            editor.present()
            guard let window = editor.window, let canvas = findCanvas(in: window.contentView) else { exit(5) }
            window.layoutIfNeeded()

            // Annotation positions in capture points (top-left origin). The Settings window sits at x 260 in the capture.
            let red = RGBA(r: 1, g: 0.23, b: 0.19), yellow = RGBA(r: 1, g: 0.8, b: 0)
            let strokes: [(Tool, ShapeStyle, [CGPoint])] = [
                // Highlight the shortcut buttons.
                (.box, ShapeStyle(stroke: red, lineWidth: 4, fill: RGBA(r: 1, g: 0.8, b: 0, a: 0.25)),
                 [CGPoint(x: 572, y: 356), CGPoint(x: 724, y: 466)]),
                // Point at "Capture Area".
                (.arrow, ShapeStyle(stroke: red, lineWidth: 6, fill: nil),
                 [CGPoint(x: 70, y: 440), CGPoint(x: 278, y: 382)]),
                // Ring the PNG / JPG switch.
                (.circle, ShapeStyle(stroke: yellow, lineWidth: 5, fill: nil),
                 [CGPoint(x: 462, y: 128), CGPoint(x: 728, y: 178)]),
                // Scribble under "Shortcuts".
                (.brush, ShapeStyle(stroke: RGBA(r: 0.2, g: 0.85, b: 0.45), lineWidth: 5, fill: nil),
                 (0...14).map { k in CGPoint(x: 288 + CGFloat(k) * 5.2, y: 358 + 3.5 * sin(CGFloat(k) / 1.3)) }),
            ]
            let r = canvas.imageRect
            let s = r.width / capture.pointSize.width
            for (tool, style, points) in strokes {
                editor.selectTool(tool)
                canvas.style = style
                let view = points.map { CGPoint(x: r.minX + $0.x * s, y: r.minY + $0.y * s) }
                mouse(.leftMouseDown, view[0], canvas)
                for p in view.dropFirst() { mouse(.leftMouseDragged, p, canvas) }
                mouse(.leftMouseUp, view.last!, canvas)
            }
            editor.selectTool(.arrow)
            window.displayIfNeeded()
            let image = windowImage(window)
            window.orderOut(nil)
            return image
        }

        private func menuImage() -> NSImage? {
            let status = StatusMenu(target: app)
            status.rebuild(hotkeys: app.settings.allHotkeys)
            guard let menu = status.statusItem.menu else { return nil }
            var shot: NSImage?
            let timer = Timer(timeInterval: 0.5, repeats: false) { _ in
                MainActor.assumeIsolated {
                    if let w = NSApp.windows.first(where: { "\(type(of: $0))".contains("Menu") && $0.isVisible }),
                       let root = w.contentView?.superview ?? w.contentView {
                        shot = layerImage(root)
                    }
                    menu.cancelTracking()
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            menu.popUp(positioning: nil, at: CGPoint(x: 400, y: 600), in: nil)
            NSStatusBar.system.removeStatusItem(status.statusItem)
            return shot
        }

        // MARK: Compositions

        private func writeAll() {
            write(hero(), "hero")
            write(area(), "area-selection")
            write(framed(editorShot, padding: 56), "editor")
            write(framed(settingsShot, padding: 56), "settings")
            if let menuShot { write(menuScene(menuShot), "menu") }
            write(previewScene(), "preview")
        }

        /// Everything at a glance: menu bar with SCRN's menu open, the editor, and the preview panel.
        private func hero() -> NSImage {
            let size = CGSize(width: 1400, height: 820)
            return render(size: size) { r in
                drawWallpaper(in: r)
                let iconX = drawMenuBar(in: r)
                let editor = topLeftRect(CGPoint(x: 64, y: 92), self.editorShot.size, in: r)
                drawWindow(self.editorShot, at: editor)
                if let menu = self.menuShot {
                    drawMenu(menu, topLeft: CGPoint(x: iconX - 14, y: 30), in: r)
                }
                let p = self.previewShot.size
                drawWindow(self.previewShot, at: CGRect(x: r.maxX - p.width - 28, y: 28, width: p.width, height: p.height))
            }
        }

        /// The real area overlay over the desktop scene, mid-drag.
        private func area() -> NSImage {
            render(size: sceneSize) { r in
                self.sceneImage().draw(in: r)
                let sel = topLeftRect(self.selection.origin, self.selection.size, in: r)
                let overlay = SelectionOverlay.docView(size: r.size, selection: sel)
                viewImage(overlay).draw(in: r)
                let cursor = NSCursor.crosshair
                let hot = cursor.hotSpot
                let c = cursor.image.size
                cursor.image.draw(in: CGRect(x: sel.maxX - hot.x, y: sel.minY - (c.height - hot.y), width: c.width, height: c.height))
            }
        }

        private func menuScene(_ menu: NSImage) -> NSImage {
            let size = CGSize(width: menu.size.width + 180, height: menu.size.height + 80)
            return render(size: size) { r in
                drawWallpaper(in: r)
                drawMenuBar(in: r, compact: true)
                drawMenu(menu, topLeft: CGPoint(x: r.maxX - menu.size.width - 12, y: 30), in: r)
            }
        }

        private func previewScene() -> NSImage {
            let p = previewShot.size
            let size = CGSize(width: p.width + 120, height: p.height + 90)
            return render(size: size) { r in
                drawWallpaper(in: r)
                drawWindow(self.previewShot, at: CGRect(x: r.maxX - p.width - 28, y: 28, width: p.width, height: p.height))
            }
        }

        private func framed(_ image: NSImage, padding: CGFloat) -> NSImage {
            let size = CGSize(width: image.size.width + padding * 2, height: image.size.height + padding * 2)
            return render(size: size) { r in
                drawWallpaper(in: r)
                drawWindow(image, at: CGRect(x: padding, y: padding, width: image.size.width, height: image.size.height))
            }
        }

        private func write(_ image: NSImage, _ name: String) {
            guard let rep = image.representations.first as? NSBitmapImageRep,
                  let data = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.9]) else { return }
            let url = outDir.appendingPathComponent("\(name).jpg")
            try? data.write(to: url)
            print("wrote \(url.lastPathComponent) \(rep.pixelsWide)x\(rep.pixelsHigh)")
        }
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

private extension NSImage {
    var cgImage: CGImage? { cgImage(forProposedRect: nil, context: nil, hints: nil) }
}

/// Converts a top-left-origin position to a bottom-left-origin rect inside `r`.
private func topLeftRect(_ topLeft: CGPoint, _ size: CGSize, in r: CGRect) -> CGRect {
    CGRect(x: topLeft.x, y: r.height - topLeft.y - size.height, width: size.width, height: size.height)
}

/// A soft pink / purple / blue wallpaper that matches the app icon.
private func drawWallpaper(in r: CGRect) {
    NSColor(srgbRed: 0.10, green: 0.06, blue: 0.20, alpha: 1).setFill()
    r.fill()
    let blobs: [(NSColor, CGFloat, CGFloat, CGFloat)] = [
        (NSColor(srgbRed: 0.98, green: 0.33, blue: 0.62, alpha: 0.95), 0.08, 0.10, 0.85),
        (NSColor(srgbRed: 0.52, green: 0.36, blue: 1.00, alpha: 0.95), 0.62, 0.95, 0.80),
        (NSColor(srgbRed: 0.20, green: 0.62, blue: 1.00, alpha: 0.80), 1.00, 0.20, 0.70),
        (NSColor(srgbRed: 1.00, green: 0.62, blue: 0.38, alpha: 0.55), 0.38, -0.10, 0.50),
    ]
    let d = max(r.width, r.height)
    for (color, fx, fy, fr) in blobs {
        let c = CGPoint(x: r.minX + r.width * fx, y: r.minY + r.height * fy)
        NSGradient(colors: [color, color.withAlphaComponent(0)])?
            .draw(fromCenter: c, radius: 0, toCenter: c, radius: d * fr, options: [])
    }
}

/// Draws a window snapshot with rounded corners, a hairline edge and a soft shadow.
private func drawWindow(_ image: NSImage, at rect: CGRect, radius: CGFloat = 12) {
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.5)
    shadow.shadowBlurRadius = 34
    shadow.shadowOffset = CGSize(width: 0, height: -14)
    shadow.set()
    NSColor.black.setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.saveGraphicsState()
    path.addClip()
    NSColor(white: 0.16, alpha: 1).setFill()
    rect.fill()
    image.draw(in: rect)
    NSGraphicsContext.restoreGraphicsState()

    NSColor.white.withAlphaComponent(0.14).setStroke()
    let edge = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
    edge.lineWidth = 1
    edge.stroke()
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

/// The menu's real content on a menu-like rounded background.
private func drawMenu(_ menu: NSImage, topLeft: CGPoint, in r: CGRect) {
    let rect = topLeftRect(topLeft, menu.size, in: r)
    let path = NSBezierPath(roundedRect: rect, xRadius: 12, yRadius: 12)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
    shadow.shadowBlurRadius = 24
    shadow.shadowOffset = CGSize(width: 0, height: -8)
    shadow.set()
    NSColor(srgbRed: 0.17, green: 0.15, blue: 0.21, alpha: 0.94).setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSColor.white.withAlphaComponent(0.16).setStroke()
    path.lineWidth = 1
    path.stroke()
    NSGraphicsContext.saveGraphicsState()
    path.addClip()
    menu.draw(in: rect)
    NSGraphicsContext.restoreGraphicsState()
}

// MARK: - Snapshots of live views

/// A window including its title bar (the frame view), at 2x.
@MainActor private func windowImage(_ window: NSWindow) -> NSImage {
    viewImage(window.contentView?.superview ?? window.contentView!)
}

@MainActor private func viewImage(_ view: NSView) -> NSImage {
    let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
    view.cacheDisplay(in: view.bounds, to: rep)
    let image = NSImage(size: view.bounds.size)
    image.addRepresentation(rep)
    return image
}

/// Renders a view's layer tree (used for the menu, whose content doesn't draw through cacheDisplay).
/// Drops the top hairline the menu's frame draws.
@MainActor private func layerImage(_ view: NSView) -> NSImage? {
    guard let layer = view.layer else { return nil }
    let size = view.bounds.size
    let ctx = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8,
                        bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: scale, y: scale)
    layer.render(in: ctx)
    guard let full = ctx.makeImage(),
          let cropped = full.cropping(to: CGRect(x: 0, y: 2, width: full.width, height: full.height - 2)) else { return nil }
    return NSImage(cgImage: cropped, size: CGSize(width: size.width, height: size.height - 1))
}

@MainActor private func findCanvas(in view: NSView?) -> CanvasView? {
    guard let view else { return nil }
    if let c = view as? CanvasView { return c }
    for sub in view.subviews { if let c = findCanvas(in: sub) { return c } }
    return nil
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
