import Testing
import CoreGraphics
@testable import SCRNCore

private func run(_ pill: inout LiquidPill, seconds: CGFloat) -> [LiquidPill] {
    var frames: [LiquidPill] = []
    for _ in 0..<Int(seconds * 60) { pill.step(1 / 60); frames.append(pill) }
    return frames
}

@Test func pillStretchesTowardsTheTargetThenSettlesOnIt() {
    for target in [CGFloat(144), 0] {
        var pill = LiquidPill(x: 72, width: 34)
        pill.move(to: target)
        let frames = run(&pill, seconds: 1)
        #expect(frames.map(\.width).max()! > 34 * 1.4)
        #expect(frames.map(\.width).min()! > 34 * 0.6)
        #expect(pill.isSettled)
        #expect(pill.x == target && pill.width == 34)
    }
}

@Test func pillOnlyBouncesALittle() {
    var pill = LiquidPill(x: 0, width: 34)
    pill.move(to: 144)
    #expect(run(&pill, seconds: 1).map { $0.x + $0.width }.max()! < 178 + 6)
}

@Test func pillCanChangeItsMindMidway() {
    var pill = LiquidPill(x: 0, width: 34)
    pill.move(to: 144)
    _ = run(&pill, seconds: 0.1)
    pill.move(to: 36)
    _ = run(&pill, seconds: 1)
    #expect(pill.isSettled && pill.x == 36)
}

@Test func pillSurvivesALongPauseBetweenFrames() {
    var pill = LiquidPill(x: 0, width: 34)
    pill.move(to: 144)
    pill.step(5)
    #expect(pill.x.isFinite && abs(pill.x - 144) < 200)
}
