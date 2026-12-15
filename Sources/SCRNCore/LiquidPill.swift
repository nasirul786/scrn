import CoreGraphics

/// The motion of a highlight that moves like a droplet: its front edge shoots ahead on a stiff spring and its
/// back edge follows on a softer one, so it stretches on the way and settles with a small bounce.
public struct LiquidPill: Equatable, Sendable {
    public let restWidth: CGFloat
    private var left: Edge
    private var right: Edge

    private struct Edge: Equatable {
        var position: CGFloat
        var velocity: CGFloat = 0
        var target: CGFloat
        var stiffness: CGFloat = 0
        var damping: CGFloat = 0

        mutating func step(_ dt: CGFloat) {
            velocity += (stiffness * (target - position) - damping * velocity) * dt
            position += velocity * dt
        }
        var isSettled: Bool { abs(target - position) < 0.1 && abs(velocity) < 2 }
    }

    public init(x: CGFloat, width: CGFloat) {
        restWidth = width
        left = Edge(position: x, target: x)
        right = Edge(position: x + width, target: x + width)
    }

    public var x: CGFloat { left.position }
    public var width: CGFloat { right.position - left.position }
    public var isSettled: Bool { left.isSettled && right.isSettled }

    public mutating func move(to x: CGFloat) {
        let goesRight = x > left.position
        left.target = x
        right.target = x + restWidth
        (left.stiffness, left.damping) = goesRight ? (170, 22) : (520, 36)
        (right.stiffness, right.damping) = goesRight ? (520, 36) : (170, 22)
    }

    public mutating func step(_ dt: CGFloat) {
        // Small fixed steps keep the springs stable, and a long pause (a sleeping screen) counts as one short one.
        var remaining = min(dt, 0.1)
        while remaining > 0 {
            let h = min(remaining, 1 / 240)
            left.step(h)
            right.step(h)
            remaining -= h
        }
        if isSettled { self = LiquidPill(x: left.target, width: restWidth) }
    }
}
