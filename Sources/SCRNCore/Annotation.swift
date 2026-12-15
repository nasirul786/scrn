import CoreGraphics

public struct RGBA: Codable, Equatable, Hashable, Sendable {
    public var r, g, b, a: CGFloat
    public init(r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat = 1) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }
    public var cgColor: CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
}

public struct ShapeStyle: Equatable, Sendable {
    public var stroke: RGBA
    public var lineWidth: CGFloat
    /// Fill colour for box/circle; nil = no fill.
    public var fill: RGBA?
    public init(stroke: RGBA, lineWidth: CGFloat, fill: RGBA?) {
        self.stroke = stroke; self.lineWidth = lineWidth; self.fill = fill
    }
}

public enum Tool: String, Codable, CaseIterable, Sendable {
    case brush, arrow, box, circle, line
}

public enum AnnotationShape: Equatable, Sendable {
    case brush([CGPoint])
    case arrow(CGPoint, CGPoint)
    case box(CGRect)
    case circle(CGRect)
    case line(CGPoint, CGPoint)
}

public struct Annotation: Equatable, Sendable {
    public var shape: AnnotationShape
    public var style: ShapeStyle
    /// Clockwise turn in radians around the centre of the shape's bounds. Used by boxes, circles and brush
    /// strokes; lines and arrows are rotated by moving their ends.
    public var rotation: CGFloat
    public init(shape: AnnotationShape, style: ShapeStyle, rotation: CGFloat = 0) {
        self.shape = shape; self.style = style; self.rotation = rotation
    }
}
