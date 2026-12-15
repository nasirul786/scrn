import CoreGraphics

/// One change made in the toolbar. Applied to the selected annotation and to the style used for the next one.
public enum StyleChange: Equatable, Sendable {
    case stroke(RGBA)
    case lineWidth(CGFloat)
    /// nil turns the fill off.
    case fill(RGBA?)
}

extension ShapeStyle {
    public mutating func apply(_ change: StyleChange) {
        switch change {
        case .stroke(let c): stroke = c
        case .lineWidth(let w): lineWidth = w
        case .fill(let f): fill = f
        }
    }
}

// MARK: - Editing an existing annotation

extension Annotation {
    /// Only boxes and circles have an inside to fill.
    public var isFillable: Bool {
        switch shape {
        case .box, .circle: return true
        case .brush, .arrow, .line: return false
        }
    }

    /// The shape's geometric bounds before rotation, ignoring line width.
    public var bounds: CGRect {
        switch shape {
        case .box(let r), .circle(let r):
            return r
        case .arrow(let a, let b), .line(let a, let b):
            return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
        case .brush(let points):
            guard let first = points.first else { return .null }
            return points.reduce(CGRect(origin: first, size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
        }
    }

    public var center: CGPoint { CGPoint(x: bounds.midX, y: bounds.midY) }

    /// Where a point of the unrotated shape ends up.
    public func rotatedPosition(of p: CGPoint) -> CGPoint { rotate(p, by: rotation, around: center) }

    /// The annotation turned clockwise by `delta` radians. `snapping` rounds the result to steps of 15°.
    public func rotated(by delta: CGFloat, snapping: Bool) -> Annotation {
        func target(from angle: CGFloat) -> CGFloat {
            let step = CGFloat.pi / 12
            let turned = snapping ? ((angle + delta) / step).rounded() * step : angle + delta
            return atan2(sin(turned), cos(turned)) // keep it within ±180°
        }
        var copy = self
        switch shape {
        case .arrow(let a, let b), .line(let a, let b):
            let angle = atan2(b.y - a.y, b.x - a.x)
            let turn = target(from: angle) - angle
            let (start, end) = (rotate(a, by: turn, around: center), rotate(b, by: turn, around: center))
            if case .arrow = shape { copy.shape = .arrow(start, end) } else { copy.shape = .line(start, end) }
        case .brush, .box, .circle:
            copy.rotation = target(from: rotation)
        }
        return copy
    }

    /// Where the rotation handle goes: `distance` above the shape's top edge, or below its bottom edge if negative.
    /// For a line or arrow it's that far to either side of the middle. It turns with the shape. Dots have none.
    public func rotationHandle(distance: CGFloat) -> CGPoint? {
        switch shape {
        case .arrow(let a, let b), .line(let a, let b):
            let length = hypot(b.x - a.x, b.y - a.y)
            guard length > 0 else { return nil }
            // Beside the middle of the line: on its left for a positive distance, on its right for a negative one.
            return CGPoint(x: center.x + (b.y - a.y) / length * distance, y: center.y - (b.x - a.x) / length * distance)
        case .brush, .box, .circle:
            guard bounds.width > 0 || bounds.height > 0 else { return nil }
            return rotatedPosition(of: CGPoint(x: bounds.midX, y: distance < 0 ? bounds.maxY - distance : bounds.minY - distance))
        }
    }

    public func applying(_ change: StyleChange) -> Annotation {
        if case .fill = change, !isFillable { return self }
        var copy = self
        copy.style.apply(change)
        return copy
    }

    public func moved(by d: CGVector) -> Annotation {
        func shift(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + d.dx, y: p.y + d.dy) }
        var copy = self
        switch shape {
        case .brush(let points): copy.shape = .brush(points.map(shift))
        case .arrow(let a, let b): copy.shape = .arrow(shift(a), shift(b))
        case .line(let a, let b): copy.shape = .line(shift(a), shift(b))
        case .box(let r): copy.shape = .box(r.offsetBy(dx: d.dx, dy: d.dy))
        case .circle(let r): copy.shape = .circle(r.offsetBy(dx: d.dx, dy: d.dy))
        }
        return copy
    }

    /// Points that can be dragged to resize: both ends of a line or arrow, or the corners of a box or circle
    /// (clockwise from the top left). Brush strokes have none.
    public var handles: [CGPoint] {
        switch shape {
        case .brush:
            return []
        case .arrow(let a, let b), .line(let a, let b):
            return [a, b]
        case .box(let r), .circle(let r):
            return [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
                    CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)].map(rotatedPosition)
        }
    }

    /// The annotation with one handle dragged to `point`. `constrain` applies the Shift rules used while drawing.
    public func resized(handle: Int, to point: CGPoint, constrain: Bool) -> Annotation {
        let handles = self.handles
        guard handles.indices.contains(handle) else { return self }
        var copy = self
        switch shape {
        case .brush:
            break
        case .arrow, .line:
            let fixed = handles[1 - handle]
            let end = constrain ? constrained(from: fixed, to: point, tool: .line) : point
            let (a, b) = handle == 0 ? (end, fixed) : (fixed, end)
            if case .arrow = shape { copy.shape = .arrow(a, b) } else { copy.shape = .line(a, b) }
        case .box, .circle:
            let fixed = handles[(handle + 2) % 4]
            // Work in the shape's own upright space, with the opposite corner staying put.
            let local = rotate(point, by: -rotation, around: fixed)
            let end = constrain ? constrained(from: fixed, to: local, tool: .box) : local
            var r = CGRect(x: min(fixed.x, end.x), y: min(fixed.y, end.y), width: abs(end.x - fixed.x), height: abs(end.y - fixed.y))
            if rotation != 0 {
                // A shape turns around its centre, so put the centre where the dragged diagonal has it.
                let c = rotate(CGPoint(x: r.midX, y: r.midY), by: rotation, around: fixed)
                r.origin = CGPoint(x: c.x - r.width / 2, y: c.y - r.height / 2)
            }
            if case .box = shape { copy.shape = .box(r) } else { copy.shape = .circle(r) }
        }
        return copy
    }

    /// True if `point` is on the annotation. An unfilled box or circle is only hit on its border,
    /// unless `includingInside` is set.
    public func isHit(at point: CGPoint, tolerance: CGFloat, includingInside: Bool = false) -> Bool {
        let reach = tolerance + style.lineWidth / 2
        let point = rotate(point, by: -rotation, around: center)
        switch shape {
        case .brush(let points):
            guard points.count > 1 else { return points.first.map { distance($0, point) <= reach } ?? false }
            return zip(points, points.dropFirst()).contains { distance(from: point, toSegment: $0, $1) <= reach }
        case .line(let a, let b):
            return distance(from: point, toSegment: a, b) <= reach
        case .arrow(let a, let b):
            if distance(from: point, toSegment: a, b) <= reach { return true }
            let (p1, p2) = arrowHeadPoints(from: a, to: b, length: arrowHeadLength(lineWidth: style.lineWidth))
            let head = CGMutablePath()
            head.addLines(between: [b, p1, p2])
            head.closeSubpath()
            return head.contains(point)
        case .box(let r):
            guard r.insetBy(dx: -reach, dy: -reach).contains(point) else { return false }
            if style.fill != nil || includingInside { return true }
            return !(r.width > reach * 2 && r.height > reach * 2 && r.insetBy(dx: reach, dy: reach).contains(point))
        case .circle(let r):
            guard ellipse(r.insetBy(dx: -reach, dy: -reach), contains: point) else { return false }
            if style.fill != nil || includingInside { return true }
            return !(r.width > reach * 2 && r.height > reach * 2 && ellipse(r.insetBy(dx: reach, dy: reach), contains: point))
        }
    }
}

/// Index of the topmost annotation at `point`.
public func hitIndex(in annotations: [Annotation], at point: CGPoint, tolerance: CGFloat) -> Int? {
    annotations.lastIndex { $0.isHit(at: point, tolerance: tolerance) }
}

/// What a plain click selects: the topmost annotation under the point, or else the smallest box or circle around it.
public func clickIndex(in annotations: [Annotation], at point: CGPoint, tolerance: CGFloat) -> Int? {
    if let i = hitIndex(in: annotations, at: point, tolerance: tolerance) { return i }
    return annotations.indices
        .filter { annotations[$0].isHit(at: point, tolerance: tolerance, includingInside: true) }
        .min { annotations[$0].bounds.width * annotations[$0].bounds.height < annotations[$1].bounds.width * annotations[$1].bounds.height }
}

// MARK: - Helpers

private func rotate(_ p: CGPoint, by angle: CGFloat, around c: CGPoint) -> CGPoint {
    guard angle != 0 else { return p }
    let dx = p.x - c.x, dy = p.y - c.y
    return CGPoint(x: c.x + dx * cos(angle) - dy * sin(angle), y: c.y + dx * sin(angle) + dy * cos(angle))
}

private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

private func distance(from p: CGPoint, toSegment a: CGPoint, _ b: CGPoint) -> CGFloat {
    let dx = b.x - a.x, dy = b.y - a.y
    let lengthSquared = dx * dx + dy * dy
    guard lengthSquared > 0 else { return distance(a, p) }
    let t = min(max(((p.x - a.x) * dx + (p.y - a.y) * dy) / lengthSquared, 0), 1)
    return distance(CGPoint(x: a.x + t * dx, y: a.y + t * dy), p)
}

private func ellipse(_ r: CGRect, contains p: CGPoint) -> Bool {
    guard r.width > 0, r.height > 0 else { return false }
    let x = (p.x - r.midX) / (r.width / 2), y = (p.y - r.midY) / (r.height / 2)
    return x * x + y * y <= 1
}
