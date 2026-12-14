import AppKit
import SCRNCore

/// Full-screen dimmed overlay (one window per display) for picking an area or a window.
@MainActor
final class SelectionOverlay {
    enum Mode {
        case area
        case window([PickableWindow])
    }

    enum Result {
        /// `rect` is in the screen's local Cocoa coordinates (points, bottom-left origin).
        case area(NSScreen, CGRect)
        case window(PickableWindow)
    }

    private var windows: [OverlayWindow] = []
    private var continuation: CheckedContinuation<Result?, Never>?
    private var keyMonitor: Any?
    fileprivate var hovered: PickableWindow?

    func run(_ mode: Mode) async -> Result? {
        await withCheckedContinuation { cont in
            continuation = cont
            show(mode)
        }
    }

    private func show(_ mode: Mode) {
        let mouseScreen = NSScreen.underMouse
        for screen in NSScreen.screens {
            let window = OverlayWindow(screen: screen)
            let view = OverlayView(frame: CGRect(origin: .zero, size: screen.frame.size),
                                   screen: screen, mode: mode, owner: self,
                                   showsHint: screen == mouseScreen)
            window.contentView = view
            window.orderFrontRegardless()
            windows.append(window)
            if screen == mouseScreen {
                window.makeKeyAndOrderFront(nil)
                window.makeFirstResponder(view)
            }
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Esc
                self?.finish(nil)
                return nil
            }
            return event
        }
        if case .window = mode { updateHover() }
    }

    fileprivate func finish(_ result: Result?) {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        hovered = nil
        NSCursor.arrow.set()
        let cont = continuation
        continuation = nil
        cont?.resume(returning: result)
    }

    /// Recomputes which window is under the mouse and redraws every overlay.
    fileprivate func updateHover() {
        guard let view = windows.first?.contentView as? OverlayView, case .window(let list) = view.mode else { return }
        let p = Coords.cocoaToCG(NSEvent.mouseLocation)
        hovered = list.first { $0.frame.contains(p) }
        windows.forEach { $0.contentView?.needsDisplay = true }
    }
}

/// A non-activating panel: it takes keyboard focus (for Esc) without making SCRN the active app,
/// so the user's app keeps focus after the capture.
private final class OverlayWindow: NSPanel {
    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        becomesKeyOnlyIfNeeded = false
        hidesOnDeactivate = false
        setFrame(screen.frame, display: false)
        level = .screenSaver
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = false
        acceptsMouseMovedEvents = true
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private final class OverlayView: NSView {
    let screen: NSScreen
    let mode: SelectionOverlay.Mode
    private unowned let owner: SelectionOverlay
    private let showsHint: Bool
    private var dragStart: CGPoint?
    private var dragCurrent: CGPoint?

    init(frame: CGRect, screen: NSScreen, mode: SelectionOverlay.Mode, owner: SelectionOverlay, showsHint: Bool) {
        self.screen = screen
        self.mode = mode
        self.owner = owner
        self.showsHint = showsHint
        super.init(frame: frame)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect, .cursorUpdate],
                                       owner: self, userInfo: nil))
    }

    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var cursor: NSCursor {
        if case .window = mode { return .pointingHand }
        return .crosshair
    }

    override func resetCursorRects() { addCursorRect(bounds, cursor: cursor) }
    override func cursorUpdate(with event: NSEvent) { cursor.set() }

    // MARK: Mouse

    override func mouseMoved(with event: NSEvent) {
        cursor.set()
        if case .window = mode { owner.updateHover() }
    }

    override func mouseDown(with event: NSEvent) {
        switch mode {
        case .area:
            let p = clamp(convert(event.locationInWindow, from: nil))
            dragStart = p
            dragCurrent = p
            needsDisplay = true
        case .window:
            owner.updateHover()
            if let w = owner.hovered { owner.finish(.window(w)) }
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard case .area = mode, dragStart != nil else { return }
        dragCurrent = clamp(convert(event.locationInWindow, from: nil))
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard case .area = mode, let start = dragStart else { return }
        let end = clamp(convert(event.locationInWindow, from: nil))
        dragStart = nil
        dragCurrent = nil
        if let rect = normalizedRect(from: start, to: end) {
            owner.finish(.area(screen, rect.integral))
        } else {
            owner.finish(nil) // a click without a drag cancels
        }
    }

    override func rightMouseDown(with event: NSEvent) { owner.finish(nil) }

    private func clamp(_ p: CGPoint) -> CGPoint {
        CGPoint(x: min(max(p.x, 0), bounds.width), y: min(max(p.y, 0), bounds.height))
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.35).setFill()
        bounds.fill()

        var highlight: CGRect?
        switch mode {
        case .area:
            if let a = dragStart, let b = dragCurrent {
                highlight = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
            }
        case .window:
            if let w = owner.hovered {
                let global = Coords.cgToCocoa(w.frame)
                let local = global.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY)
                if local.intersects(bounds) { highlight = local }
            }
        }

        if let r = highlight {
            NSColor.clear.setFill()
            r.fill(using: .copy)
            if case .window = mode {
                NSColor.systemBlue.withAlphaComponent(0.18).setFill()
                r.fill()
                NSColor.systemBlue.setStroke()
                let path = NSBezierPath(rect: r.insetBy(dx: 1.5, dy: 1.5))
                path.lineWidth = 3
                path.stroke()
            } else {
                NSColor.white.setStroke()
                let path = NSBezierPath(rect: r.insetBy(dx: 0.5, dy: 0.5))
                path.lineWidth = 1
                path.stroke()
                drawSizeLabel(for: r)
            }
        } else if showsHint {
            let text: String
            if case .window = mode { text = "Click a window to capture  ·  Esc to cancel" }
            else { text = "Drag to capture an area  ·  Esc to cancel" }
            drawBadge(text, centeredAt: CGPoint(x: bounds.midX, y: bounds.midY))
        }
    }

    private func drawSizeLabel(for r: CGRect) {
        let scale = screen.backingScaleFactor
        let text = "\(Int((r.width * scale).rounded())) × \(Int((r.height * scale).rounded()))"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.white,
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        var box = CGRect(x: r.maxX - size.width - 12, y: r.minY - size.height - 12, width: size.width + 12, height: size.height + 6)
        if box.minY < 4 { box.origin.y = r.minY + 6 }
        if box.minX < 4 { box.origin.x = r.minX }
        NSColor.black.withAlphaComponent(0.75).setFill()
        NSBezierPath(roundedRect: box, xRadius: 5, yRadius: 5).fill()
        (text as NSString).draw(at: CGPoint(x: box.minX + 6, y: box.minY + 3), withAttributes: attrs)
    }

    private func drawBadge(_ text: String, centeredAt c: CGPoint) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 14, weight: .medium),
            .foregroundColor: NSColor.white,
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        let box = CGRect(x: c.x - size.width / 2 - 14, y: c.y - size.height / 2 - 8, width: size.width + 28, height: size.height + 16)
        NSColor.black.withAlphaComponent(0.7).setFill()
        NSBezierPath(roundedRect: box, xRadius: 10, yRadius: 10).fill()
        (text as NSString).draw(at: CGPoint(x: box.minX + 14, y: box.minY + 8), withAttributes: attrs)
    }
}

#if DEBUG
extension SelectionOverlay {
    private static var docOwner: SelectionOverlay?

    /// Debug builds only: the real area-selection overlay with `selection` dragged out, for README screenshots.
    static func docView(size: CGSize, selection: CGRect) -> NSView {
        let owner = SelectionOverlay()
        docOwner = owner
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let view = OverlayView(frame: CGRect(origin: .zero, size: size), screen: screen, mode: .area, owner: owner, showsHint: false)
        view.setDocSelection(selection)
        return view
    }
}

extension OverlayView {
    fileprivate func setDocSelection(_ r: CGRect) {
        dragStart = CGPoint(x: r.minX, y: r.minY)
        dragCurrent = CGPoint(x: r.maxX, y: r.maxY)
    }
}
#endif
