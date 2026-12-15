import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Draws one annotation in point space. The context must already be in a top-left-origin (flipped) space.
public func draw(_ annotation: Annotation, in ctx: CGContext) {
    let style = annotation.style
    ctx.saveGState()
    defer { ctx.restoreGState() }
    ctx.setLineWidth(style.lineWidth)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setStrokeColor(style.stroke.cgColor)
    if annotation.rotation != 0 {
        let c = annotation.center
        ctx.translateBy(x: c.x, y: c.y)
        ctx.rotate(by: annotation.rotation)
        ctx.translateBy(x: -c.x, y: -c.y)
    }

    switch annotation.shape {
    case .brush(let points):
        guard let first = points.first else { return }
        if points.count == 1 {
            let d = style.lineWidth
            ctx.setFillColor(style.stroke.cgColor)
            ctx.fillEllipse(in: CGRect(x: first.x - d / 2, y: first.y - d / 2, width: d, height: d))
            return
        }
        let path = CGMutablePath()
        path.move(to: first)
        for i in 1..<points.count {
            let mid = CGPoint(x: (points[i - 1].x + points[i].x) / 2, y: (points[i - 1].y + points[i].y) / 2)
            path.addQuadCurve(to: mid, control: points[i - 1])
        }
        path.addLine(to: points[points.count - 1])
        ctx.addPath(path)
        ctx.strokePath()

    case .line(let a, let b):
        ctx.move(to: a)
        ctx.addLine(to: b)
        ctx.strokePath()

    case .arrow(let a, let b):
        let headLength = arrowHeadLength(lineWidth: style.lineWidth)
        let (p1, p2) = arrowHeadPoints(from: a, to: b, length: headLength)
        // Stop the shaft inside the head so the round cap doesn't poke past the tip.
        let base = CGPoint(x: (p1.x + p2.x) / 2, y: (p1.y + p2.y) / 2)
        ctx.move(to: a)
        ctx.addLine(to: base)
        ctx.strokePath()
        ctx.setFillColor(style.stroke.cgColor)
        ctx.move(to: b)
        ctx.addLine(to: p1)
        ctx.addLine(to: p2)
        ctx.closePath()
        ctx.fillPath()

    case .box(let rect):
        if let fill = style.fill {
            ctx.setFillColor(fill.cgColor)
            ctx.fill(rect)
        }
        ctx.stroke(rect)

    case .circle(let rect):
        if let fill = style.fill {
            ctx.setFillColor(fill.cgColor)
            ctx.fillEllipse(in: rect)
        }
        ctx.strokeEllipse(in: rect)
    }
}

/// Flattens annotations (in point space, top-left origin) onto `image` at its full pixel size.
public func renderAnnotated(image: CGImage, pointSize: CGSize, annotations: [Annotation]) -> CGImage? {
    let w = image.width, h = image.height
    let space = image.colorSpace ?? CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                              space: space.model == .rgb ? space : CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    // Flip to top-left origin, then scale points → pixels.
    ctx.translateBy(x: 0, y: CGFloat(h))
    ctx.scaleBy(x: 1, y: -1)
    if pointSize.width > 0, pointSize.height > 0 {
        ctx.scaleBy(x: CGFloat(w) / pointSize.width, y: CGFloat(h) / pointSize.height)
    }
    for a in annotations { draw(a, in: ctx) }
    return ctx.makeImage()
}

public func encode(_ image: CGImage, as format: ImageFormat, jpegQuality: CGFloat = 0.9) -> Data? {
    var image = image
    if format == .jpg, let opaque = flattenedOnWhite(image) { image = opaque } // JPEG has no alpha: avoid black corners
    let data = NSMutableData()
    let type = (format == .png ? UTType.png : UTType.jpeg).identifier as CFString
    guard let dest = CGImageDestinationCreateWithData(data, type, 1, nil) else { return nil }
    var props: [CFString: Any] = [:]
    if format == .jpg { props[kCGImageDestinationLossyCompressionQuality] = jpegQuality }
    CGImageDestinationAddImage(dest, image, props as CFDictionary)
    guard CGImageDestinationFinalize(dest) else { return nil }
    return data as Data
}

/// Composites the image over white (for formats without transparency).
func flattenedOnWhite(_ image: CGImage) -> CGImage? {
    let w = image.width, h = image.height
    guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    return ctx.makeImage()
}
