import Testing
import Foundation
import CoreGraphics
@testable import SCRNCore

private let red = RGBA(r: 1, g: 0, b: 0)
private let blue = RGBA(r: 0, g: 0, b: 1)
private func make(_ shape: AnnotationShape, width: CGFloat = 4, fill: RGBA? = nil) -> Annotation {
    Annotation(shape: shape, style: ShapeStyle(stroke: red, lineWidth: width, fill: fill))
}
private func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
private let rect = CGRect(x: 100, y: 100, width: 200, height: 100)

// MARK: Hit testing

@Test func unfilledBoxIsHitOnItsBorderOnly() {
    let box = make(.box(rect))
    #expect(box.isHit(at: p(100, 150), tolerance: 4))
    #expect(box.isHit(at: p(95, 150), tolerance: 4))
    #expect(!box.isHit(at: p(200, 150), tolerance: 4))
    #expect(!box.isHit(at: p(80, 150), tolerance: 4))
}

@Test func insideOfAnUnfilledShapeCountsWhenAskedFor() {
    #expect(make(.box(rect)).isHit(at: p(200, 150), tolerance: 4, includingInside: true))
    #expect(make(.circle(rect)).isHit(at: p(200, 150), tolerance: 4, includingInside: true))
}

@Test func filledShapesAreHitInside() {
    #expect(make(.box(rect), fill: blue).isHit(at: p(200, 150), tolerance: 4))
    #expect(make(.circle(rect), fill: blue).isHit(at: p(200, 150), tolerance: 4))
}

@Test func circleIsHitOnTheCurveNotTheBoundingCorner() {
    let c = make(.circle(rect))
    #expect(c.isHit(at: p(100, 150), tolerance: 4))
    #expect(!c.isHit(at: p(102, 102), tolerance: 4, includingInside: true))
}

@Test func linesArrowsAndBrushesAreHitNearTheStroke() {
    #expect(make(.line(p(0, 0), p(100, 0))).isHit(at: p(50, 5), tolerance: 4))
    #expect(!make(.line(p(0, 0), p(100, 0))).isHit(at: p(50, 9), tolerance: 4))
    #expect(!make(.line(p(0, 0), p(100, 0))).isHit(at: p(120, 0), tolerance: 4))
    #expect(make(.arrow(p(0, 0), p(100, 0)), width: 20).isHit(at: p(30, 25), tolerance: 0) == true) // on the big head
    #expect(make(.brush([p(0, 0), p(50, 50), p(100, 0)])).isHit(at: p(50, 48), tolerance: 4))
    #expect(!make(.brush([p(0, 0), p(50, 50), p(100, 0)])).isHit(at: p(50, 10), tolerance: 4))
    #expect(make(.brush([p(10, 10)])).isHit(at: p(12, 12), tolerance: 4))
}

@Test func topmostAnnotationWins() {
    let list = [make(.box(rect), fill: red), make(.box(rect), fill: blue)]
    #expect(hitIndex(in: list, at: p(200, 150), tolerance: 4) == 1)
    #expect(hitIndex(in: list, at: p(0, 0), tolerance: 4) == nil)
}

@Test func clickInsideNestedBoxesPicksTheSmallest() {
    let small = make(.box(rect.insetBy(dx: 50, dy: 25))), big = make(.box(rect))
    #expect(clickIndex(in: [small, big], at: p(200, 150), tolerance: 4) == 0)
    #expect(clickIndex(in: [small, big], at: p(110, 120), tolerance: 4) == 1)
}

// MARK: Moving and resizing

@Test func movingShiftsEveryPointAndKeepsTheStyle() {
    #expect(make(.box(rect)).moved(by: CGVector(dx: 10, dy: -5)) == make(.box(rect.offsetBy(dx: 10, dy: -5))))
    #expect(make(.arrow(p(0, 0), p(5, 5))).moved(by: CGVector(dx: 1, dy: 2)) == make(.arrow(p(1, 2), p(6, 7))))
    #expect(make(.brush([p(0, 0), p(5, 5)])).moved(by: CGVector(dx: 1, dy: 2)) == make(.brush([p(1, 2), p(6, 7)])))
}

@Test func draggingACornerKeepsTheOppositeCorner() {
    let box = make(.box(rect))
    #expect(box.handles == [p(100, 100), p(300, 100), p(300, 200), p(100, 200)])
    #expect(box.resized(handle: 2, to: p(350, 260), constrain: false) == make(.box(CGRect(x: 100, y: 100, width: 250, height: 160))))
    // Dragging past the opposite corner flips it instead of making a negative size.
    #expect(box.resized(handle: 0, to: p(400, 300), constrain: false) == make(.box(CGRect(x: 300, y: 200, width: 100, height: 100))))
}

@Test func draggingAnArrowEndMovesOnlyThatEnd() {
    let a = make(.arrow(p(0, 0), p(100, 0)))
    #expect(a.handles == [p(0, 0), p(100, 0)])
    #expect(a.resized(handle: 1, to: p(50, 50), constrain: false) == make(.arrow(p(0, 0), p(50, 50))))
    #expect(a.resized(handle: 0, to: p(10, 20), constrain: false) == make(.arrow(p(10, 20), p(100, 0))))
}

@Test func shiftKeepsSquaresWhileResizing() {
    guard case .box(let r) = make(.box(rect)).resized(handle: 2, to: p(200, 130), constrain: true).shape else { Issue.record("not a box"); return }
    #expect(r.width == r.height)
}

@Test func brushHasNoHandles() {
    #expect(make(.brush([p(0, 0), p(5, 5)])).handles.isEmpty)
}

// MARK: Style changes

@Test func styleChangeTouchesOnlyItsOwnProperty() {
    let box = make(.box(rect), width: 10, fill: blue)
    #expect(box.applying(.stroke(blue)).style == ShapeStyle(stroke: blue, lineWidth: 10, fill: blue))
    #expect(box.applying(.lineWidth(2)).style == ShapeStyle(stroke: red, lineWidth: 2, fill: blue))
    #expect(box.applying(.fill(nil)).style == ShapeStyle(stroke: red, lineWidth: 10, fill: nil))
}

@Test func arrowsNeverGetAFill() {
    #expect(make(.arrow(p(0, 0), p(9, 9))).applying(.fill(blue)).style.fill == nil)
}

// MARK: Remembered tool and style

@Test func editorPreferencesDefaultThenRoundTrip() {
    let d = UserDefaults(suiteName: "scrn-tests-\(UUID().uuidString)")!
    let s = AppSettings(defaults: d)
    #expect(s.editorPreferences == EditorPreferences())
    #expect(s.editorPreferences.tool == .arrow)

    var prefs = s.editorPreferences
    prefs.tool = .circle
    prefs.apply(.stroke(blue))
    prefs.apply(.lineWidth(9))
    prefs.apply(.fill(RGBA(r: 0, g: 1, b: 0, a: 0.6)))
    s.editorPreferences = prefs

    let again = AppSettings(defaults: d).editorPreferences
    #expect(again.tool == .circle)
    #expect(again.style == ShapeStyle(stroke: blue, lineWidth: 9, fill: RGBA(r: 0, g: 1, b: 0, a: 0.6)))
}

@Test func turningFillOffRemembersItsColour() {
    var prefs = EditorPreferences()
    let green = RGBA(r: 0, g: 1, b: 0, a: 0.6)
    prefs.apply(.fill(green))
    prefs.apply(.fill(nil))
    #expect(prefs.style.fill == nil)
    #expect(prefs.fillColor == green)
}

// MARK: Rotation

private func near(_ a: CGPoint, _ b: CGPoint) -> Bool { hypot(a.x - b.x, a.y - b.y) < 0.001 }

@Test func rotatingABoxTurnsItsHandlesAroundTheCentre() {
    let box = make(.box(rect)).rotated(by: .pi / 2, snapping: false) // 200 × 100 around (200, 150), clockwise
    #expect(box.shape == .box(rect))
    #expect(near(box.handles[0], p(250, 50)))
    #expect(near(box.handles[2], p(150, 250)))
}

@Test func rotatedShapesAreHitWhereTheyAreDrawn() {
    let box = make(.box(rect), fill: blue).rotated(by: .pi / 2, snapping: false)
    #expect(box.isHit(at: p(200, 240), tolerance: 4))
    #expect(!box.isHit(at: p(290, 150), tolerance: 4))
    let stroke = make(.brush([p(0, 100), p(200, 100)])).rotated(by: .pi / 2, snapping: false)
    #expect(stroke.isHit(at: p(100, 20), tolerance: 4))
    #expect(!stroke.isHit(at: p(20, 100), tolerance: 4))
}

@Test func rotatingALineTurnsItsEnds() {
    guard case .arrow(let a, let b) = make(.arrow(p(0, 100), p(200, 100))).rotated(by: .pi / 2, snapping: false).shape else { Issue.record("not an arrow"); return }
    #expect(near(a, p(100, 0)) && near(b, p(100, 200)))
}

@Test func snappingRotatesInStepsOf15Degrees() {
    let degree = CGFloat.pi / 180
    #expect(abs(make(.box(rect)).rotated(by: 50 * degree, snapping: true).rotation - 45 * degree) < 0.0001)
    #expect(abs(make(.box(rect)).rotated(by: 350 * degree, snapping: false).rotation + 10 * degree) < 0.0001)
}

@Test func resizingARotatedBoxKeepsTheOppositeCornerInPlace() {
    let box = make(.box(rect)).rotated(by: 0.6, snapping: false)
    let target = CGPoint(x: box.handles[2].x + 40, y: box.handles[2].y + 25)
    let resized = box.resized(handle: 2, to: target, constrain: false)
    #expect(near(resized.handles[0], box.handles[0]))
    #expect(near(resized.handles[2], target))
    #expect(resized.rotation == box.rotation)
}

@Test func movingKeepsTheRotation() {
    let box = make(.box(rect)).rotated(by: 0.6, snapping: false).moved(by: CGVector(dx: 5, dy: 5))
    #expect(box.rotation == 0.6)
}

@Test func rotationHandleSitsAboveTheShapeAndTurnsWithIt() {
    let box = make(.box(rect))
    #expect(near(box.rotationHandle(distance: 20)!, p(200, 80)))
    #expect(near(box.rotationHandle(distance: -20)!, p(200, 220)))
    #expect(near(box.rotated(by: .pi / 2, snapping: false).rotationHandle(distance: 20)!, p(270, 150)))
    #expect(make(.brush([p(5, 5)])).rotationHandle(distance: 20) == nil) // a dot
}

@Test func exportDrawsTheRotatedShape() {
    let ctx = CGContext(data: nil, width: 400, height: 300, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: 400, height: 300))
    let box = make(.box(rect), fill: blue).rotated(by: .pi / 2, snapping: false)
    let out = renderAnnotated(image: ctx.makeImage()!, pointSize: CGSize(width: 400, height: 300), annotations: [box])!
    let data = out.dataProvider!.data! as Data
    func isWhite(_ x: Int, _ y: Int) -> Bool { data[y * out.bytesPerRow + x * 4] > 200 && data[y * out.bytesPerRow + x * 4 + 1] > 200 }
    #expect(!isWhite(200, 230)) // inside only once it's upright
    #expect(isWhite(280, 150))  // inside only while it lay flat
}
