import AppKit
import SCRNCore

/// Shows the screenshot scaled to fit and lets the user draw annotations on it.
/// Annotations are stored in image point space (top-left origin), so they render identically on export.
final class CanvasView: NSView {
    let image: NSImage
    let imagePointSize: CGSize

    var tool: Tool = .arrow
    var style = ShapeStyle(stroke: RGBA(r: 1, g: 0.23, b: 0.19), lineWidth: 4, fill: nil)
    var undo: UndoManager?
    var onChange: (() -> Void)?

    private(set) var annotations: [Annotation] = []
    private var inProgress: Annotation?
    private var dragStart: CGPoint?
    private var brushPoints: [CGPoint] = []

    init(image: NSImage, pointSize: CGSize) {
        self.image = image
        self.imagePointSize = pointSize
        super.init(frame: .zero)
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

    private func toImage(_ viewPoint: CGPoint) -> CGPoint {
        let r = imageRect
        let p = CGPoint(x: (viewPoint.x - r.minX) / scale, y: (viewPoint.y - r.minY) / scale)
        return CGPoint(x: min(max(p.x, 0), imagePointSize.width), y: min(max(p.y, 0), imagePointSize.height))
    }

    override func resetCursorRects() { addCursorRect(imageRect, cursor: .crosshair) }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        NSColor.underPageBackgroundColor.setFill()
        bounds.fill()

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
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let p = toImage(convert(event.locationInWindow, from: nil))
        dragStart = p
        brushPoints = [p]
        updateInProgress(to: p, shift: event.modifierFlags.contains(.shift))
    }

    override func mouseDragged(with event: NSEvent) {
        guard dragStart != nil else { return }
        let p = toImage(convert(event.locationInWindow, from: nil))
        if tool == .brush { brushPoints.append(p) }
        updateInProgress(to: p, shift: event.modifierFlags.contains(.shift))
    }

    override func mouseUp(with event: NSEvent) {
        guard dragStart != nil else { return }
        let p = toImage(convert(event.locationInWindow, from: nil))
        if tool == .brush { brushPoints.append(p) }
        updateInProgress(to: p, shift: event.modifierFlags.contains(.shift))
        if let a = inProgress, isMeaningful(a) { commit(annotations + [a]) }
        inProgress = nil
        dragStart = nil
        brushPoints = []
        needsDisplay = true
    }

    private func updateInProgress(to point: CGPoint, shift: Bool) {
        guard let start = dragStart else { return }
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

    // MARK: Undo

    private func commit(_ new: [Annotation]) {
        let old = annotations
        annotations = new
        undo?.registerUndo(withTarget: self) { $0.commit(old) }
        needsDisplay = true
        onChange?()
    }

    func clearAll() {
        guard !annotations.isEmpty else { return }
        commit([])
    }
}
