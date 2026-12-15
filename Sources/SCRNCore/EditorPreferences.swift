import CoreGraphics

/// The tool and style last used in the editor, so the next screenshot starts the same way.
public struct EditorPreferences: Codable, Equatable, Sendable {
    public var tool: Tool = .arrow
    public var stroke = RGBA(r: 1, g: 0.23, b: 0.19)
    public var lineWidth: CGFloat = 4
    public var fillEnabled = false
    /// Kept while the fill is off, so turning it back on gives the same colour and opacity.
    public var fillColor = RGBA(r: 1, g: 0.8, b: 0, a: 0.35)

    public init() {}

    public var style: ShapeStyle {
        ShapeStyle(stroke: stroke, lineWidth: lineWidth, fill: fillEnabled ? fillColor : nil)
    }

    public mutating func apply(_ change: StyleChange) {
        switch change {
        case .stroke(let c): stroke = c
        case .lineWidth(let w): lineWidth = w
        case .fill(let f):
            fillEnabled = f != nil
            if let f { fillColor = f }
        }
    }
}
