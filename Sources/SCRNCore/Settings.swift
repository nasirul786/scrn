import Foundation

/// UserDefaults-backed app settings.
public final class AppSettings {
    private let defaults: UserDefaults

    public static let defaultHotkeys: [CaptureMode: Hotkey] = [
        .area: Hotkey(keyCode: 19, modifiers: [.shift, .command]),       // ⇧⌘2
        .fullScreen: Hotkey(keyCode: 18, modifiers: [.shift, .command]), // ⇧⌘1
        .window: Hotkey(keyCode: 22, modifiers: [.shift, .command]),     // ⇧⌘6
    ]

    private enum Key {
        static let saveDirectory = "saveDirectory"
        static let format = "format"
        static let afterCapture = "afterCapture"
        static let playSound = "playSound"
        static let editorPreferences = "editorPreferences"
        static func hotkey(_ m: CaptureMode) -> String { "hotkey.\(m.rawValue)" }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var saveDirectory: URL? {
        get { defaults.string(forKey: Key.saveDirectory).map { URL(fileURLWithPath: $0) } }
        set { defaults.set(newValue?.path, forKey: Key.saveDirectory) }
    }

    public var format: ImageFormat {
        get { defaults.string(forKey: Key.format).flatMap(ImageFormat.init(rawValue:)) ?? .png }
        set { defaults.set(newValue.rawValue, forKey: Key.format) }
    }

    public var afterCapture: AfterCaptureAction {
        get { defaults.string(forKey: Key.afterCapture).flatMap(AfterCaptureAction.init(rawValue:)) ?? .showPreview }
        set { defaults.set(newValue.rawValue, forKey: Key.afterCapture) }
    }

    public var playSound: Bool {
        get { defaults.object(forKey: Key.playSound) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.playSound) }
    }

    public var editorPreferences: EditorPreferences {
        get {
            defaults.data(forKey: Key.editorPreferences)
                .flatMap { try? JSONDecoder().decode(EditorPreferences.self, from: $0) } ?? EditorPreferences()
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Key.editorPreferences) }
    }

    public func hotkey(for mode: CaptureMode) -> Hotkey {
        if let data = defaults.data(forKey: Key.hotkey(mode)),
           let hk = try? JSONDecoder().decode(Hotkey.self, from: data) {
            return hk
        }
        return Self.defaultHotkeys[mode]!
    }

    public func setHotkey(_ hotkey: Hotkey, for mode: CaptureMode) {
        defaults.set(try? JSONEncoder().encode(hotkey), forKey: Key.hotkey(mode))
    }

    public func resetHotkeys() {
        for m in CaptureMode.allCases { defaults.removeObject(forKey: Key.hotkey(m)) }
    }

    public var allHotkeys: [CaptureMode: Hotkey] {
        Dictionary(uniqueKeysWithValues: CaptureMode.allCases.map { ($0, hotkey(for: $0)) })
    }
}
