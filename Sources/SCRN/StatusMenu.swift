import AppKit
import SCRNCore

@MainActor
final class StatusMenu: NSObject {
    let statusItem: NSStatusItem
    private weak var target: AppDelegate?

    init(target: AppDelegate) {
        self.target = target
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "SCRN")
            button.image?.isTemplate = true
            button.toolTip = "SCRN"
        }
    }

    func rebuild(hotkeys: [CaptureMode: Hotkey]) {
        let menu = NSMenu()
        let symbols: [CaptureMode: String] = [.area: "rectangle.dashed", .fullScreen: "macwindow.on.rectangle", .window: "macwindow"]
        for mode in [CaptureMode.area, .fullScreen, .window] {
            let item = NSMenuItem(title: mode.displayName, action: #selector(AppDelegate.captureFromMenu(_:)), keyEquivalent: "")
            item.target = target
            item.representedObject = mode.rawValue
            item.image = NSImage(systemSymbolName: symbols[mode]!, accessibilityDescription: nil)
            // macOS 27 hides menu icons unless asked. Set by name, so this also builds with the macOS 26 SDK.
            if item.responds(to: Selector(("setPreferredImageVisibility:"))) {
                item.setValue(1, forKey: "preferredImageVisibility") // NSMenuItem.ImageVisibility.visible
            }
            if let hk = hotkeys[mode], let key = KeyNames.menuKeyEquivalent(for: hk.keyCode) {
                item.keyEquivalent = key
                item.keyEquivalentModifierMask = Self.flags(hk.modifiers)
            }
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let open = NSMenuItem(title: "Open Image in Editor…", action: #selector(AppDelegate.openImageInEditor(_:)), keyEquivalent: "o")
        open.target = target
        menu.addItem(open)
        let folder = NSMenuItem(title: "Show Screenshots Folder", action: #selector(AppDelegate.showSaveFolder(_:)), keyEquivalent: "")
        folder.target = target
        menu.addItem(folder)
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings…", action: #selector(AppDelegate.openSettings(_:)), keyEquivalent: ",")
        settings.target = target
        menu.addItem(settings)
        let quit = NSMenuItem(title: "Quit SCRN", action: #selector(AppDelegate.quit(_:)), keyEquivalent: "q")
        quit.target = target
        menu.addItem(quit)
        statusItem.menu = menu
    }

    static func flags(_ m: ModifierSet) -> NSEvent.ModifierFlags {
        var f: NSEvent.ModifierFlags = []
        if m.contains(.command) { f.insert(.command) }
        if m.contains(.shift) { f.insert(.shift) }
        if m.contains(.option) { f.insert(.option) }
        if m.contains(.control) { f.insert(.control) }
        return f
    }
}
