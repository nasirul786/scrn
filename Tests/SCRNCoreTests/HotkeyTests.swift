import Testing
@testable import SCRNCore

@Test func displayStringOrdersModifiersLikeMacOS() {
    #expect(Hotkey(keyCode: 19, modifiers: [.shift, .command]).displayString == "⇧⌘2")
    #expect(Hotkey(keyCode: 0, modifiers: [.command, .option, .control, .shift]).displayString == "⌃⌥⇧⌘A")
}

@Test func carbonModifiersMapping() {
    #expect(Hotkey(keyCode: 19, modifiers: [.shift, .command]).carbonModifiers == 256 | 512)
    #expect(Hotkey(keyCode: 19, modifiers: [.option, .control]).carbonModifiers == 2048 | 4096)
}

@Test func reservedSystemShortcutsAreDetected() {
    #expect(Hotkey(keyCode: 20, modifiers: [.shift, .command]).isReservedBySystem) // ⇧⌘3
    #expect(Hotkey(keyCode: 21, modifiers: [.shift, .command]).isReservedBySystem) // ⇧⌘4
    #expect(Hotkey(keyCode: 23, modifiers: [.shift, .command]).isReservedBySystem) // ⇧⌘5
    #expect(!Hotkey(keyCode: 19, modifiers: [.shift, .command]).isReservedBySystem)
}
