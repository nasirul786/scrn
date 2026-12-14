import Testing
import CoreGraphics
@testable import SCRNCore

private func solidImage(width: Int, height: Int, gray: CGFloat) -> CGImage {
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(red: gray, green: gray, blue: gray, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return ctx.makeImage()!
}

/// RGBA of the pixel at (x, y) measured from the image's top-left corner.
private func pixel(_ image: CGImage, x: Int, y: Int) -> (r: UInt8, g: UInt8, b: UInt8) {
    let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let p = ctx.data!.assumingMemoryBound(to: UInt8.self)
    let i = (y * image.width + x) * 4
    return (p[i], p[i + 1], p[i + 2])
}

private let red = RGBA(r: 1, g: 0, b: 0, a: 1)

@Test func filledBoxLandsAtRetinaScaledTopLeftPosition() {
    let base = solidImage(width: 200, height: 100, gray: 1)
    let box = Annotation(shape: .box(CGRect(x: 10, y: 5, width: 10, height: 10)),
                         style: ShapeStyle(stroke: red, lineWidth: 1, fill: red))
    let out = renderAnnotated(image: base, pointSize: CGSize(width: 100, height: 50), annotations: [box])!
    #expect(out.width == 200 && out.height == 100)
    let inside = pixel(out, x: 30, y: 20)   // point (15, 10) × 2
    #expect(inside.r > 240 && inside.g < 15 && inside.b < 15)
    let mirrored = pixel(out, x: 30, y: 80) // where it would be if y were flipped
    #expect(mirrored.r > 240 && mirrored.g > 240 && mirrored.b > 240)
    let outside = pixel(out, x: 150, y: 80)
    #expect(outside.g > 240)
}

@Test func strokedBoxWithoutFillLeavesCenterUntouched() {
    let base = solidImage(width: 100, height: 100, gray: 1)
    let box = Annotation(shape: .box(CGRect(x: 20, y: 20, width: 60, height: 60)),
                         style: ShapeStyle(stroke: red, lineWidth: 4, fill: nil))
    let out = renderAnnotated(image: base, pointSize: CGSize(width: 100, height: 100), annotations: [box])!
    #expect(pixel(out, x: 50, y: 50).g > 240)
    #expect(pixel(out, x: 20, y: 50).g < 15)
}

@Test func pngAndJpegEncodingHaveCorrectMagicBytes() {
    let img = solidImage(width: 4, height: 4, gray: 0.5)
    let png = encode(img, as: .png)!
    #expect(Array(png.prefix(4)) == [0x89, 0x50, 0x4E, 0x47])
    let jpg = encode(img, as: .jpg)!
    #expect(Array(jpg.prefix(2)) == [0xFF, 0xD8])
}
