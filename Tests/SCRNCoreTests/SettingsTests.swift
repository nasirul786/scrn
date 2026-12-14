import Testing
import Foundation
@testable import SCRNCore

private func freshDefaults() -> UserDefaults {
    let name = "scrn-tests-\(UUID().uuidString)"
    return UserDefaults(suiteName: name)!
}

@Test func settingsDefaults() {
    let s = AppSettings(defaults: freshDefaults())
    #expect(s.format == .png)
    #expect(s.afterCapture == .showPreview)
    #expect(s.playSound == true)
    #expect(s.saveDirectory == nil)
    #expect(s.hotkey(for: .area) == Hotkey(keyCode: 19, modifiers: [.shift, .command]))
    #expect(s.hotkey(for: .fullScreen) == Hotkey(keyCode: 18, modifiers: [.shift, .command]))
    #expect(s.hotkey(for: .window) == Hotkey(keyCode: 22, modifiers: [.shift, .command]))
}

@Test func settingsRoundTripThroughDefaults() {
    let d = freshDefaults()
    let s = AppSettings(defaults: d)
    s.format = .jpg
    s.afterCapture = .edit
    s.playSound = false
    s.saveDirectory = URL(fileURLWithPath: "/tmp")
    s.setHotkey(Hotkey(keyCode: 0, modifiers: [.option, .command]), for: .area)

    let again = AppSettings(defaults: d)
    #expect(again.format == .jpg)
    #expect(again.afterCapture == .edit)
    #expect(again.playSound == false)
    #expect(again.saveDirectory?.path == "/tmp")
    #expect(again.hotkey(for: .area) == Hotkey(keyCode: 0, modifiers: [.option, .command]))
    #expect(again.hotkey(for: .window) == AppSettings.defaultHotkeys[.window])
}
