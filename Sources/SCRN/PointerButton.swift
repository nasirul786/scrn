import AppKit
import SwiftUI

/// A button that shows the pointing hand while the mouse is over it, unless it's disabled.
class PointerButton: NSButton {
    private var hoverArea: NSTrackingArea?

    override var isEnabled: Bool {
        didSet { if oldValue != isEnabled { window?.invalidateCursorRects(for: self) } }
    }

    override func resetCursorRects() {
        if isEnabled { addCursorRect(bounds, cursor: .pointingHand) }
    }

    // Cursor rects only work in the key window, and the preview panel never is one.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: ["pointer": true])
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard event.trackingArea === hoverArea else { return super.mouseEntered(with: event) }
        if isEnabled { NSCursor.pointingHand.set() }
    }

    override func mouseExited(with event: NSEvent) {
        guard event.trackingArea === hoverArea else { return super.mouseExited(with: event) }
        NSCursor.arrow.set()
    }
}

/// A colour well with the same pointing hand.
final class PointerColorWell: NSColorWell {
    override var isEnabled: Bool {
        didSet { if oldValue != isEnabled { window?.invalidateCursorRects(for: self) } }
    }

    override func resetCursorRects() {
        if isEnabled { addCursorRect(bounds, cursor: .pointingHand) }
    }
}

extension View {
    @ViewBuilder func pointingHand() -> some View {
        if #available(macOS 15.0, *) {
            pointerStyle(.link)
        } else {
            onHover { inside in (inside ? NSCursor.pointingHand : .arrow).set() }
        }
    }
}
