import AppKit
import SCRNCore

/// Shows the screenshot scaled to fit and lets the user draw annotations on it, then select, move, resize,
/// restyle or delete them.
/// Annotations are stored in image point space (top-left origin), so they render identically on export.
final class CanvasView: NSView {
    let image: NSImage
    let imagePointSize: CGSize

    var tool: Tool = .arrow
    var style = ShapeStyle(stroke: RGBA(r: 1, g: 0.23, b: 0.19), lineWidth: 4, fill: nil)
    var undo: UndoManager?
    var onChange: (() -> Void)?
    var onSelectionChange: (() -> Void)?

    private(set) var annotations: [Annotation] = []
    private(set) var selectedIndex: Int? {
        didSet {
            guard oldValue != selectedIndex else { return }
            lastRestyle = nil
            needsDisplay = true
            onSelectionChange?()
        }
    }
    var selectedAnnotation: Annotation? { selectedIndex.map { annotations[$0] } }

    /// What the current mouse drag is doing. Points are in image space.
    private enum Drag {
        /// `clickTarget` is selected instead if the mouse comes up without having moved.
        case draw(start: CGPoint, clickTarget: Int?, hadSelection: Bool)
        case move(index: Int, start: CGPoint, original: [Annotation])
        case resize(index: Int, handle: Int, original: [Annotation])
        case rotate(index: Int, startAngle: CGFloat, original: [Annotation])
    }
    private var drag: Drag?
    private var inProgress: Annotation?
    private var brushPoints: [CGPoint] = []
    /// Dragging a slider or the colour panel sends many changes; they're merged into one undo step.
    private var lastRestyle: (kind: String, time: Date)?

    init(image: NSImage, pointSize: CGSize) {
        self.image = image
        self.imagePointSize = pointSize
        super.init(frame: .zero)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .cursorUpdate, .activeInKeyWindow, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: Geometry

    /// Where the image is drawn inside the view (aspect fit, never upscaled beyond 1×).
    var imageRect: CGRect {
        let inset = bounds.insetBy(dx: 20, dy: 20)
        guard imagePointSize.width > 0, imagePointSize.height > 0, inset.width > 0, inset.height > 0 else { return .zero }
        let s = min(inset.width / imagePointSize.width, inset.height / imagePointSize.height, 1)
        let size = CGSize(width: imagePointSize.width * s, height: imagePointSize.height * s)
        return CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                      width: size.width, height: size.height).integral
    }

    private var scale: CGFloat { imageRect.width / max(imagePointSize.width, 1) }

    /// Image coordinates, also for points outside the image.
    private func toImageUnclamped(_ viewPoint: CGPoint) -> CGPoint {
        let r = imageRect
        return CGPoint(x: (viewPoint.x - r.minX) / scale, y: (viewPoint.y - r.minY) / scale)
    }

    private func toImage(_ viewPoint: CGPoint) -> CGPoint {
        let p = toImageUnclamped(viewPoint)
        return CGPoint(x: min(max(p.x, 0), imagePointSize.width), y: min(max(p.y, 0), imagePointSize.height))
    }

    private func toView(_ p: CGPoint) -> CGPoint {
        CGPoint(x: imageRect.minX + p.x * scale, y: imageRect.minY + p.y * scale)
    }

    /// Distance in image points that still counts as touching a shape (6 pt on screen).
    private var tolerance: CGFloat { 6 / max(scale, 0.01) }

    /// The selected annotation's handle at `p`. The reach shrinks for small shapes so they can still be moved.
    private func handleIndex(at p: CGPoint) -> Int? {
        guard let a = selectedAnnotation else { return nil }
        let reach = min(9 / max(scale, 0.01), max(a.bounds.width, a.bounds.height) / 4)
        return a.handles.firstIndex { hypot($0.x - p.x, $0.y - p.y) <= reach }
    }

    /// The rotation handle of the selected annotation, in image points. It goes above the shape, or below
    /// when there's no room. During a drag it stays on the side where it started.
    var rotationHandlePosition: CGPoint? {
        guard let a = selectedAnnotation else { return nil }
        let distance = 28 / max(scale, 0.01)
        guard let first = a.rotationHandle(distance: distance), let second = a.rotationHandle(distance: -distance) else { return nil }
        if !isDragging {
            let visible = bounds.insetBy(dx: 10, dy: 10)
            let (firstFits, secondFits) = (visible.contains(toView(first)), visible.contains(toView(second)))
            rotationHandleIsFlipped = firstFits == secondFits ? second.y < first.y : secondFits
        }
        return rotationHandleIsFlipped ? second : first
    }
    private var rotationHandleIsFlipped = false

    private func isOnRotationHandle(_ p: CGPoint) -> Bool {
        rotationHandlePosition.map { hypot($0.x - p.x, $0.y - p.y) * scale <= 12 } ?? false
    }

    private func angle(of p: CGPoint, around c: CGPoint) -> CGFloat { atan2(p.y - c.y, p.x - c.x) }

    // MARK: Cursor

    override func cursorUpdate(with event: NSEvent) { updateCursor(event) }
    override func mouseMoved(with event: NSEvent) { updateCursor(event) }
    override func mouseExited(with event: NSEvent) { if !isDragging { NSCursor.arrow.set() } }

    private func updateCursor(_ event: NSEvent) {
        let v = convert(event.locationInWindow, from: nil)
        if isOnRotationHandle(toImageUnclamped(v)) { NSCursor.pointingHand.set(); return }
        guard imageRect.contains(v) else { NSCursor.arrow.set(); return }
        let p = toImage(v)
        if !event.modifierFlags.contains(.option), handleIndex(at: p) == nil, grabbableIndex(at: p) != nil {
            NSCursor.openHand.set()
        } else {
            NSCursor.crosshair.set()
        }
    }

    /// The annotation a drag starting at `p` would move. The brush only grabs the selected one, so strokes
    /// can cross or touch each other.
    private func grabbableIndex(at p: CGPoint) -> Int? {
        if let i = selectedIndex, annotations[i].isHit(at: p, tolerance: tolerance) { return i }
        return tool == .brush ? nil : hitIndex(in: annotations, at: p, tolerance: tolerance)
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        let r = imageRect
        let shadow = NSShadow()
        shadow.shadowBlurRadius = 12
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        NSColor.white.setFill()
        r.fill()
        NSGraphicsContext.restoreGraphicsState()
        image.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])

        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        ctx.clip(to: r)
        ctx.translateBy(x: r.minX, y: r.minY)
        ctx.scaleBy(x: scale, y: scale)
        for a in annotations { SCRNCore.draw(a, in: ctx) }
        if let inProgress { SCRNCore.draw(inProgress, in: ctx) }
        ctx.restoreGState()
        drawSelection()
    }

    /// A dashed outline plus handles. Screen only: exports use `annotations`.
    private func drawSelection() {
        guard let a = selectedAnnotation else { return }
        switch a.shape {
        case .box, .circle, .brush:
            var pad: CGFloat = 0
            if case .brush = a.shape { pad = a.style.lineWidth / 2 + 4 / scale }
            let r = a.bounds.insetBy(dx: -pad, dy: -pad)
            let corners = [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)]
                .map { toView(a.rotatedPosition(of: $0)) }
            let outline = NSBezierPath()
            outline.move(to: corners[0])
            corners.dropFirst().forEach { outline.line(to: $0) }
            outline.close()
            outline.lineWidth = 1
            NSColor.white.setStroke()
            outline.stroke()
            outline.setLineDash([4, 4], count: 2, phase: 0)
            NSColor.controlAccentColor.setStroke()
            outline.stroke()
        case .arrow, .line:
            break
        }
        for h in a.handles.map(toView) {
            let dot = NSBezierPath(ovalIn: CGRect(x: h.x - 5, y: h.y - 5, width: 10, height: 10))
            NSColor.white.setFill()
            dot.fill()
            dot.lineWidth = 2
            NSColor.controlAccentColor.setStroke()
            dot.stroke()
        }
        if let h = rotationHandlePosition.map(toView) {
            let dot = NSBezierPath(ovalIn: CGRect(x: h.x - 9, y: h.y - 9, width: 18, height: 18))
            NSColor.controlAccentColor.setFill()
            dot.fill()
            dot.lineWidth = 1.5
            NSColor.white.setStroke()
            dot.stroke()
            let config = NSImage.SymbolConfiguration(pointSize: 9, weight: .bold).applying(.init(paletteColors: [.white]))
            if let icon = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: "Rotate")?.withSymbolConfiguration(config) {
                icon.draw(in: CGRect(x: h.x - icon.size.width / 2, y: h.y - icon.size.height / 2, width: icon.size.width, height: icon.size.height),
                          from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
        }
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let p = toImage(convert(event.locationInWindow, from: nil))
        let shift = event.modifierFlags.contains(.shift)

        // Holding Option always draws, even on top of another shape.
        let exact = toImageUnclamped(convert(event.locationInWindow, from: nil))
        if !event.modifierFlags.contains(.option), let index = selectedIndex, isOnRotationHandle(exact) {
            drag = .rotate(index: index, startAngle: angle(of: exact, around: annotations[index].center), original: annotations)
            NSCursor.closedHand.set()
            return
        }
        if !event.modifierFlags.contains(.option) {
            if let index = selectedIndex, let handle = handleIndex(at: p) {
                drag = .resize(index: index, handle: handle, original: annotations)
                return
            }
            if let index = grabbableIndex(at: p) {
                selectedIndex = index
                drag = .move(index: index, start: p, original: annotations)
                NSCursor.closedHand.set()
                return
            }
        }

        // The brush can draw dots, so only a direct hit counts as a click for it.
        let target = tool == .brush ? hitIndex(in: annotations, at: p, tolerance: tolerance)
                                    : clickIndex(in: annotations, at: p, tolerance: tolerance)
        drag = .draw(start: p, clickTarget: target, hadSelection: selectedIndex != nil)
        selectedIndex = nil
        brushPoints = [p]
        updateInProgress(from: p, to: p, shift: shift)
    }

    override func mouseDragged(with event: NSEvent) {
        let p = toImage(convert(event.locationInWindow, from: nil))
        let shift = event.modifierFlags.contains(.shift)
        switch drag {
        case .draw(let start, _, _):
            if tool == .brush { brushPoints.append(p) }
            updateInProgress(from: start, to: p, shift: shift)
        case .move(let index, let start, let original):
            annotations[index] = original[index].moved(by: CGVector(dx: p.x - start.x, dy: p.y - start.y))
            needsDisplay = true
        case .resize(let index, let handle, let original):
            annotations[index] = original[index].resized(handle: handle, to: p, constrain: shift)
            needsDisplay = true
        case .rotate(let index, let startAngle, let original):
            let exact = toImageUnclamped(convert(event.locationInWindow, from: nil))
            let turn = angle(of: exact, around: original[index].center) - startAngle
            annotations[index] = original[index].rotated(by: turn, snapping: shift)
            needsDisplay = true
        case nil:
            break
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard let finished = drag else { return }
        mouseDragged(with: event)
        drag = nil
        switch finished {
        case .draw(let start, let clickTarget, let hadSelection):
            let moved = brushPoints.contains { hypot($0.x - start.x, $0.y - start.y) >= 3 }
            if tool == .brush, !moved, clickTarget != nil || hadSelection {
                selectedIndex = clickTarget
            } else if let a = inProgress, isMeaningful(a) {
                commit(annotations + [a])
            } else {
                selectedIndex = clickTarget
            }
            inProgress = nil
            brushPoints = []
        case .move(let index, _, let original), .resize(let index, _, let original), .rotate(let index, _, let original):
            let edited = annotations
            annotations = original
            if edited != original, isMeaningful(edited[index]) { commit(edited) }
        }
        updateCursor(event)
        needsDisplay = true
    }

    private func updateInProgress(from start: CGPoint, to point: CGPoint, shift: Bool) {
        let end = shift ? constrained(from: start, to: point, tool: tool) : point
        let rect = CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
        let shape: AnnotationShape
        switch tool {
        case .brush: shape = .brush(brushPoints)
        case .arrow: shape = .arrow(start, end)
        case .line: shape = .line(start, end)
        case .box: shape = .box(rect)
        case .circle: shape = .circle(rect)
        }
        var s = style
        if tool != .box && tool != .circle { s.fill = nil }
        inProgress = Annotation(shape: shape, style: s)
        needsDisplay = true
    }

    private func isMeaningful(_ a: Annotation) -> Bool {
        switch a.shape {
        case .brush(let pts): return !pts.isEmpty
        case .arrow(let p, let q), .line(let p, let q): return hypot(q.x - p.x, q.y - p.y) >= 3
        case .box(let r), .circle(let r): return r.width >= 3 && r.height >= 3
        }
    }

    // MARK: Editing the selection

    /// True while the mouse is down; undo, delete and restyling wait until it's released.
    var isDragging: Bool { drag != nil }

    func deselect() {
        guard !isDragging else { return }
        selectedIndex = nil
    }

    func deleteSelection() {
        guard let index = selectedIndex, !isDragging else { return }
        var new = annotations
        new.remove(at: index)
        selectedIndex = nil
        commit(new)
    }

    /// Applies a toolbar change to the selected annotation, if there is one.
    func restyleSelection(_ change: StyleChange) {
        guard let index = selectedIndex, !isDragging else { return }
        var new = annotations
        new[index] = new[index].applying(change)
        guard new != annotations else { return }

        let kind: String
        switch change {
        case .stroke: kind = "stroke"
        case .lineWidth: kind = "width"
        case .fill: kind = "fill"
        }
        if let last = lastRestyle, last.kind == kind, Date().timeIntervalSince(last.time) < 1 {
            annotations = new // same undo step as the previous change
            needsDisplay = true
            onChange?()
        } else {
            commit(new)
        }
        lastRestyle = (kind, Date())
    }

    // MARK: Undo

    private func commit(_ new: [Annotation]) {
        let old = annotations
        if new.count != old.count { selectedIndex = nil }
        lastRestyle = nil
        annotations = new
        if let undo {
            // Each edit is its own undo step.
            let grouped = !undo.isUndoing && !undo.isRedoing
            if grouped { undo.beginUndoGrouping() }
            undo.registerUndo(withTarget: self) { $0.commit(old) }
            if grouped { undo.endUndoGrouping() }
        }
        needsDisplay = true
        onChange?()
    }
}
