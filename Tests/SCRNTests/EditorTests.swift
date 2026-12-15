import AppKit
import Testing
@testable import SCRN
@testable import SCRNCore

/// Drives the real editor window with synthetic mouse and key events.
@MainActor
@Suite(.serialized)
struct EditorTests {
    let settings = AppSettings(defaults: UserDefaults(suiteName: "scrn-tests-\(UUID().uuidString)")!)

    func openEditor() -> EditorWindowController {
        let size = CGSize(width: 600, height: 400)
        let ctx = CGContext(data: nil, width: 600, height: 400, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let editor = EditorWindowController(capture: Capture(image: ctx.makeImage()!, pointSize: size), settings: settings)
        editor.window!.layoutIfNeeded()
        return editor
    }

    /// Presses at the first image point, drags through the rest and releases.
    func drag(_ editor: EditorWindowController, _ points: [CGPoint], flags: NSEvent.ModifierFlags = []) {
        let canvas = editor.canvas, r = canvas.imageRect
        let s = r.width / canvas.imagePointSize.width
        func event(_ type: NSEvent.EventType, _ p: CGPoint) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: canvas.convert(CGPoint(x: r.minX + p.x * s, y: r.minY + p.y * s), to: nil),
                               modifierFlags: flags, timestamp: 0, windowNumber: editor.window!.windowNumber, context: nil,
                               eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        canvas.mouseDown(with: event(.leftMouseDown, points[0]))
        for p in points.dropFirst() { canvas.mouseDragged(with: event(.leftMouseDragged, p)) }
        canvas.mouseUp(with: event(.leftMouseUp, points.last!))
    }

    func press(_ editor: EditorWindowController, keyCode: UInt16, _ characters: String) {
        editor.window!.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                                      windowNumber: editor.window!.windowNumber, context: nil, characters: characters,
                                                      charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode)!)
    }

    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
    /// The annotation's bounds in whole points (view ↔ image conversion leaves tiny rounding errors).
    func rect(_ a: Annotation?) -> CGRect? {
        guard let r = a?.bounds else { return nil }
        return CGRect(x: r.minX.rounded(), y: r.minY.rounded(), width: r.width.rounded(), height: r.height.rounded())
    }

    /// An editor with one unfilled box at (100, 100) 200 × 100.
    func editorWithBox() -> EditorWindowController {
        let editor = openEditor()
        editor.selectTool(.box)
        drag(editor, [p(100, 100), p(300, 200)])
        return editor
    }

    @Test func nextEditorStartsWithTheLastToolAndStyle() {
        let first = openEditor()
        #expect(first.toolbar.tool == .arrow)
        first.selectTool(.circle)
        first.toolbar.onStyleChange?(.lineWidth(11))
        first.toolbar.onStyleChange?(.fill(RGBA(r: 0, g: 0, b: 1, a: 0.5)))

        let second = openEditor()
        #expect(second.toolbar.tool == .circle)
        #expect(second.canvas.tool == .circle)
        #expect(second.canvas.style.lineWidth == 11)
        #expect(second.canvas.style.fill == RGBA(r: 0, g: 0, b: 1, a: 0.5))
    }

    @Test func clickSelectsThenClickOnEmptySpaceDeselects() {
        let editor = editorWithBox()
        #expect(editor.canvas.selectedIndex == nil)
        drag(editor, [p(100, 150)])
        #expect(editor.canvas.selectedIndex == 0)
        drag(editor, [p(500, 350)])
        #expect(editor.canvas.selectedIndex == nil)
        drag(editor, [p(200, 150)]) // inside an unfilled box
        #expect(editor.canvas.selectedIndex == 0)
        #expect(editor.canvas.annotations.count == 1)
    }

    @Test func draggingAShapeMovesItInOneUndoStep() {
        let editor = editorWithBox()
        drag(editor, [p(100, 150), p(110, 160), p(130, 170)])
        #expect(editor.canvas.annotations.count == 1)
        #expect(rect(editor.canvas.annotations.first) == CGRect(x: 130, y: 120, width: 200, height: 100))
        editor.performUndo()
        #expect(rect(editor.canvas.annotations.first) == CGRect(x: 100, y: 100, width: 200, height: 100))
        editor.performUndo()
        #expect(editor.canvas.annotations.isEmpty)
        editor.performRedo()
        editor.performRedo()
        #expect(rect(editor.canvas.annotations.first) == CGRect(x: 130, y: 120, width: 200, height: 100))
    }

    @Test func draggingACornerResizes() {
        let editor = editorWithBox()
        drag(editor, [p(100, 150)])
        drag(editor, [p(300, 200), p(350, 250)])
        #expect(rect(editor.canvas.annotations.first) == CGRect(x: 100, y: 100, width: 250, height: 150))
    }

    @Test func drawingInsideAnUnfilledBoxOrWithOptionStillDraws() {
        let editor = editorWithBox()
        drag(editor, [p(150, 130), p(200, 170)])
        #expect(editor.canvas.annotations.count == 2)
        drag(editor, [p(100, 150), p(50, 50)], flags: .option)
        #expect(editor.canvas.annotations.count == 3)
        #expect(rect(editor.canvas.annotations[0]) == CGRect(x: 100, y: 100, width: 200, height: 100))
    }

    @Test func brushStrokesCanCrossButAClickSelects() {
        let editor = openEditor()
        editor.selectTool(.brush)
        drag(editor, [p(50, 50), p(150, 50), p(250, 50)])
        drag(editor, [p(150, 50), p(150, 150)]) // starts on the first stroke
        #expect(editor.canvas.annotations.count == 2)
        drag(editor, [p(60, 50)])
        #expect(editor.canvas.selectedIndex == 0)
        drag(editor, [p(60, 50), p(60, 90)])
        #expect(editor.canvas.annotations.count == 2)
        #expect(rect(editor.canvas.annotations[0])?.minY == 90)
    }

    @Test func toolbarRestylesTheSelectionOnly() {
        let editor = editorWithBox()
        drag(editor, [p(400, 250), p(500, 350)])
        drag(editor, [p(100, 150)])
        let blue = RGBA(r: 0, g: 0, b: 1), fill = RGBA(r: 0, g: 1, b: 0, a: 0.8)
        editor.toolbar.onStyleChange?(.stroke(blue))
        editor.toolbar.onStyleChange?(.lineWidth(9))
        editor.toolbar.onStyleChange?(.fill(fill))
        #expect(editor.canvas.annotations[0].style == ShapeStyle(stroke: blue, lineWidth: 9, fill: fill))
        #expect(editor.canvas.annotations[1].style == EditorPreferences().style)
        editor.toolbar.onStyleChange?(.fill(nil))
        #expect(editor.canvas.annotations[0].style.fill == nil)
    }

    @Test func draggingASliderIsOneUndoStep() {
        let editor = editorWithBox()
        drag(editor, [p(100, 150)])
        for w in 5...12 { editor.toolbar.onStyleChange?(.lineWidth(CGFloat(w))) }
        #expect(editor.canvas.annotations[0].style.lineWidth == 12)
        editor.performUndo()
        #expect(editor.canvas.annotations[0].style.lineWidth == 4)
    }

    @Test func deleteKeyRemovesTheSelectionAndUndoBringsItBack() {
        let editor = editorWithBox()
        press(editor, keyCode: 51, "\u{7f}")
        #expect(editor.canvas.annotations.count == 1) // nothing selected
        drag(editor, [p(100, 150)])
        press(editor, keyCode: 51, "\u{7f}")
        #expect(editor.canvas.annotations.isEmpty)
        #expect(editor.canvas.selectedIndex == nil)
        editor.performUndo()
        #expect(editor.canvas.annotations.count == 1)
    }

    @Test func undoingTheDrawingOfASelectedShapeIsSafe() {
        let editor = editorWithBox()
        drag(editor, [p(100, 150)])
        editor.performUndo()
        #expect(editor.canvas.annotations.isEmpty)
        #expect(editor.canvas.selectedAnnotation == nil)
    }

    @Test func escapeDropsTheSelectionFirst() {
        let editor = editorWithBox()
        drag(editor, [p(100, 150)])
        press(editor, keyCode: 53, "\u{1b}")
        #expect(editor.canvas.selectedIndex == nil)
        #expect(editor.canvas.annotations.count == 1)
    }

    @Test func actionButtonsAreBrightExactlyWhenTheyWork() {
        let editor = openEditor()
        let buttons = [editor.actionBar.deleteButton, editor.actionBar.undoButton]
        #expect(buttons.allSatisfy { !$0.isEnabled })
        editor.selectTool(.box)
        drag(editor, [p(100, 100), p(300, 200)])
        drag(editor, [p(100, 150)])
        #expect(buttons.allSatisfy { $0.isEnabled && $0.contentTintColor == .labelColor })
    }

    @Test func draggingTheRotationHandleRotatesInOneUndoStep() {
        let editor = editorWithBox()
        drag(editor, [p(100, 150)])
        let handle = editor.canvas.rotationHandlePosition! // image points
        #expect(abs(handle.x - 200) < 1 && handle.y < 100)
        drag(editor, [handle, p(260, 80), p(320, 150)]) // from straight up to straight right
        #expect(abs(editor.canvas.annotations[0].rotation - .pi / 2) < 0.02)
        #expect(editor.canvas.annotations.count == 1)
        editor.performUndo()
        #expect(editor.canvas.annotations[0].rotation == 0)
    }

    @Test func rotationHandleMovesBelowWhenThereIsNoRoomAbove() {
        let editor = openEditor()
        editor.selectTool(.box)
        drag(editor, [p(100, 2), p(300, 100)])
        drag(editor, [p(100, 50)])
        #expect(editor.canvas.rotationHandlePosition!.y > 100)
    }

    @Test func arrowRotationHandleFollowsTheMouseAllTheWayRound() {
        let editor = openEditor()
        editor.selectTool(.arrow)
        drag(editor, [p(200, 200), p(400, 200)])
        drag(editor, [p(250, 200)])
        let canvas = editor.canvas, r = canvas.imageRect, handle = canvas.rotationHandlePosition!
        #expect(handle.y < 200)
        func event(_ type: NSEvent.EventType, _ q: CGPoint) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: canvas.convert(CGPoint(x: r.minX + q.x * r.width / 600, y: r.minY + q.y * r.width / 600), to: nil),
                               modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        canvas.mouseDown(with: event(.leftMouseDown, handle))
        for degrees in stride(from: 0.0, through: 170.0, by: 10.0) {
            let a = (degrees - 90) * .pi / 180
            let mouse = p(300 + 28 * cos(a), 200 + 28 * sin(a))
            canvas.mouseDragged(with: event(.leftMouseDragged, mouse))
            let h = canvas.rotationHandlePosition!
            #expect(hypot(h.x - mouse.x, h.y - mouse.y) < 1.5, "at \(degrees)°")
        }
        canvas.mouseUp(with: event(.leftMouseUp, p(300, 228)))
    }

    @Test func actionsSitBelowTheCanvasAndToolsAbove() {
        let editor = openEditor()
        func frame(_ v: NSView) -> CGRect { v.convert(v.bounds, to: nil) } // window coordinates: y goes up
        let canvas = frame(editor.canvas)
        #expect(frame(editor.toolbar).minY >= canvas.maxY)
        #expect(frame(editor.actionBar).maxY <= canvas.minY)
    }

    @Test func titleIsCentred() {
        let window = openEditor().window!
        #expect(window.titleVisibility == .hidden)
        let bar = window.standardWindowButton(.closeButton)!.superview!
        bar.layoutSubtreeIfNeeded()
        let label = bar.subviews.compactMap { $0 as? CenteredTitle }.first!
        #expect(label.stringValue == "SCRN Editor")
        #expect(abs(label.convert(label.bounds, to: nil).midX - window.frame.width / 2) < 1)
    }

    @Test func highlightSitsBehindTheChosenTool() {
        let editor = openEditor()
        for tool in [Tool.line, .brush, .box] {
            editor.selectTool(tool)
            editor.toolbar.picker.finishAnimation()
            #expect(editor.toolbar.picker.highlightFrame == editor.toolbar.picker.frame(of: tool))
        }
    }

    @Test func everyEditorButtonShowsThePointingHand() {
        func buttons(in v: NSView) -> [NSButton] { (v as? NSButton).map { [$0] } ?? v.subviews.flatMap(buttons) }
        let all = buttons(in: openEditor().window!.contentView!)
        #expect(all.count == 5 + 7 + 1 + 3 + 2) // tools, swatches, fill, delete/undo/redo, copy/save
        #expect(all.allSatisfy { $0 is PointerButton })
    }

    @Test func ringMarksTheColourInUse() {
        let editor = editorWithBox()
        func ringed() -> [String] { editor.toolbar.swatchButtons.filter(\.isSelected).compactMap(\.toolTip) }
        func tap(_ name: String) { editor.toolbar.swatchButtons.first { $0.toolTip == name }!.performClick(nil) }
        #expect(ringed() == ["Red"])
        tap("Blue")
        #expect(ringed() == ["Blue"])
        drag(editor, [p(100, 150)]) // the red box
        #expect(ringed() == ["Red"])
        editor.canvas.deselect()
        #expect(ringed() == ["Blue"])
        editor.toolbar.onStyleChange?(.stroke(RGBA(r: 0.3, g: 0.1, b: 0.6))) // a custom colour
        #expect(ringed().isEmpty)
    }
}
