import CoreGraphics
import Foundation

/// Rect spanning two drag points, or nil if smaller than `minSize` on either side (a click, not a drag).
public func normalizedRect(from a: CGPoint, to b: CGPoint, minSize: CGFloat = 4) -> CGRect? {
    let r = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    return (r.width < minSize || r.height < minSize) ? nil : r
}

public func arrowHeadLength(lineWidth: CGFloat) -> CGFloat { max(10, lineWidth * 4) }

/// The two back corners of an arrow head whose tip is at `end`.
public func arrowHeadPoints(from start: CGPoint, to end: CGPoint, length: CGFloat, angle: CGFloat = .pi / 7) -> (CGPoint, CGPoint) {
    let theta = atan2(end.y - start.y, end.x - start.x)
    let p1 = CGPoint(x: end.x - length * cos(theta - angle), y: end.y - length * sin(theta - angle))
    let p2 = CGPoint(x: end.x - length * cos(theta + angle), y: end.y - length * sin(theta + angle))
    return (p1, p2)
}

/// Shift-key constraint: squares/circles for box & circle, 45° snapping for line & arrow.
public func constrained(from start: CGPoint, to end: CGPoint, tool: Tool) -> CGPoint {
    let dx = end.x - start.x, dy = end.y - start.y
    switch tool {
    case .box, .circle:
        let side = max(abs(dx), abs(dy))
        return CGPoint(x: start.x + (dx < 0 ? -side : side), y: start.y + (dy < 0 ? -side : side))
    case .line, .arrow:
        let length = hypot(dx, dy)
        let step = CGFloat.pi / 4
        let angle = (atan2(dy, dx) / step).rounded() * step
        return CGPoint(x: start.x + length * cos(angle), y: start.y + length * sin(angle))
    case .brush:
        return end
    }
}
