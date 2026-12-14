import Testing
import CoreGraphics
@testable import SCRNCore

@Test func tinyDragIsTreatedAsCancel() {
    #expect(normalizedRect(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 12, y: 30)) == nil)
    #expect(normalizedRect(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 10, y: 10)) == nil)
}

@Test func dragInAnyDirectionNormalizes() {
    #expect(normalizedRect(from: CGPoint(x: 50, y: 40), to: CGPoint(x: 10, y: 0)) == CGRect(x: 10, y: 0, width: 40, height: 40))
}

@Test func arrowHeadPointsSitBehindTipSymmetrically() {
    let (a, b) = arrowHeadPoints(from: CGPoint(x: 0, y: 0), to: CGPoint(x: 100, y: 0), length: 10)
    #expect(a.x < 100 && b.x < 100)
    #expect(abs(a.y + b.y) < 0.0001)
    #expect(abs(a.y) > 1)
}

@Test func constrainSquaresRect() {
    let p = constrained(from: CGPoint(x: 0, y: 0), to: CGPoint(x: 30, y: 10), tool: .box)
    #expect(abs(p.x) == abs(p.y))
}

@Test func constrainSnapsLineTo45Degrees() {
    let p = constrained(from: CGPoint(x: 0, y: 0), to: CGPoint(x: 100, y: 5), tool: .line)
    #expect(abs(p.y) < 0.0001)
    #expect(abs(p.x - 100.1249) < 0.01)
}
