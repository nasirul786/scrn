import AppKit
import SwiftUI
import ServiceManagement
import SCRNCore

@MainActor
enum SettingsWindow {
    private static var window: NSWindow?

    static func show(app: AppDelegate) {
        NSApp.activate(ignoringOtherApps: true)
        if let window {
            window.makeKeyAndOrderFront(nil)
            return
        }
        let model = SettingsModel(app: app)
        let host = NSHostingController(rootView: SettingsView(model: model))
        host.sizingOptions = [.preferredContentSize] // the window follows the form's height
        let w = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 480, height: 600),
                         styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = "SCRN Settings"
        Glass.makeSeeThrough(w)
        w.contentViewController = host
        w.setContentSize(host.view.fittingSize)
        w.isReleasedWhenClosed = false
        w.center()
        for name in [NSWindow.willCloseNotification, NSWindow.didResignKeyNotification] {
            NotificationCenter.default.addObserver(forName: name, object: w, queue: .main) { _ in
                MainActor.assumeIsolated { model.stopRecording() }
            }
        }
        w.makeKeyAndOrderFront(nil)
        window = w
    }
}

@MainActor
final class SettingsModel: ObservableObject {
    private let app: AppDelegate
    private var settings: AppSettings { app.settings }

    @Published var saveDirectory: URL?
    @Published var format: ImageFormat { didSet { settings.format = format } }
    @Published var afterCapture: AfterCaptureAction { didSet { settings.afterCapture = afterCapture } }
    @Published var playSound: Bool { didSet { settings.playSound = playSound } }
    @Published var launchAtLogin: Bool
    @Published var hotkeys: [CaptureMode: Hotkey]
    @Published var shortcutErrors: [CaptureMode: String] = [:]
    @Published var loginError: String?

    init(app: AppDelegate) {
        self.app = app
        let s = app.settings
        saveDirectory = s.saveDirectory
        format = s.format
        afterCapture = s.afterCapture
        playSound = s.playSound
        hotkeys = s.allHotkeys
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    var saveDirectoryDisplay: String {
        (saveDirectory ?? Output.desktop).path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        panel.directoryURL = saveDirectory ?? Output.desktop
        guard panel.runModal() == .OK, let url = panel.url else { return }
        saveDirectory = url
        settings.saveDirectory = url
    }

    func showFolder() {
        NSWorkspace.shared.open(resolveSaveDirectory(preferred: saveDirectory, fallback: Output.desktop).url)
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = "Couldn't change login item: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    // MARK: Shortcuts

    @Published private(set) var recordingMode: CaptureMode?
    private var keyMonitor: Any?

    func toggleRecording(_ mode: CaptureMode) {
        if recordingMode == mode { stopRecording() } else { startRecording(mode) }
    }

    private func startRecording(_ mode: CaptureMode) {
        stopRecording()
        recordingMode = mode
        shortcutErrors[mode] = nil
        app.hotkeys.suspend()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let mode = self.recordingMode else { return event }
            if event.keyCode == 53 { // Esc
                self.stopRecording()
                return nil
            }
            let f = event.modifierFlags
            var mods: ModifierSet = []
            if f.contains(.command) { mods.insert(.command) }
            if f.contains(.shift) { mods.insert(.shift) }
            if f.contains(.option) { mods.insert(.option) }
            if f.contains(.control) { mods.insert(.control) }
            self.removeMonitor()
            self.recordingMode = nil
            self.setHotkey(Hotkey(keyCode: UInt32(event.keyCode), modifiers: mods), for: mode)
            return nil
        }
    }

    func stopRecording() {
        removeMonitor()
        if recordingMode != nil {
            recordingMode = nil
            app.applyHotkeys()
        }
    }

    private func removeMonitor() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }

    func setHotkey(_ hk: Hotkey, for mode: CaptureMode) {
        shortcutErrors[mode] = nil
        if hk.modifiers.intersection([.command, .control, .option]).isEmpty {
            shortcutErrors[mode] = "Include ⌘, ⌃ or ⌥"
            app.applyHotkeys()
            return
        }
        if hk.isCommonEditingShortcut {
            shortcutErrors[mode] = "Too common — it would stop working in other apps"
            app.applyHotkeys()
            return
        }
        if hk.isReservedBySystem {
            shortcutErrors[mode] = "Reserved by macOS"
            app.applyHotkeys()
            return
        }
        if let other = CaptureMode.allCases.first(where: { $0 != mode && hotkeys[$0] == hk }) {
            shortcutErrors[mode] = "Already used for \(other.displayName)"
            app.applyHotkeys()
            return
        }
        let previous = settings.hotkey(for: mode)
        settings.setHotkey(hk, for: mode)
        let result = app.applyHotkeys()
        if result[mode] == false {
            settings.setHotkey(previous, for: mode)
            app.applyHotkeys()
            shortcutErrors[mode] = "In use by another app"
        }
        hotkeys = settings.allHotkeys
    }

    func resetShortcuts() {
        settings.resetHotkeys()
        shortcutErrors = [:]
        let result = app.applyHotkeys()
        for (mode, ok) in result where !ok { shortcutErrors[mode] = "In use by another app" }
        hotkeys = settings.allHotkeys
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Form {
            Section("Saving") {
                LabeledContent("Save to") {
                    HStack {
                        Text(model.saveDirectoryDisplay)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(.secondary)
                        Button("Choose…") { model.chooseFolder() }.glassButton()
                        Button {
                            model.showFolder()
                        } label: {
                            Image(systemName: "folder")
                        }
                        .glassButton()
                        .help("Show in Finder")
                    }
                }
                Picker("Format", selection: $model.format) {
                    ForEach(ImageFormat.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            Section("After capture") {
                Picker("Then", selection: $model.afterCapture) {
                    ForEach(AfterCaptureAction.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                Toggle("Play shutter sound", isOn: $model.playSound)
            }

            Section("Shortcuts") {
                ForEach([CaptureMode.area, .fullScreen, .window], id: \.self) { mode in
                    LabeledContent(mode.displayName) {
                        VStack(alignment: .trailing, spacing: 2) {
                            ShortcutRecorder(mode: mode, model: model)
                            if let err = model.shortcutErrors[mode] {
                                Text(err).font(.caption).foregroundStyle(.red)
                            }
                        }
                    }
                }
                HStack {
                    Text("Click a shortcut, then press the new keys. Esc cancels.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Reset to Defaults") { model.resetShortcuts() }.glassButton()
                }
            }

            Section("General") {
                Toggle("Launch SCRN at login", isOn: Binding(get: { model.launchAtLogin },
                                                              set: { model.setLaunchAtLogin($0) }))
                if let err = model.loginError {
                    Text(err).font(.caption).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .background(GlassBackdrop().ignoresSafeArea())
    }
}

/// Click to record a new global shortcut. (Recording state lives in the model: no SwiftUI @State,
/// because the Command Line Tools don't ship the SwiftUI macro plugin.)
struct ShortcutRecorder: View {
    let mode: CaptureMode
    @ObservedObject var model: SettingsModel

    var body: some View {
        let recording = model.recordingMode == mode
        Button { model.toggleRecording(mode) } label: {
            Text(recording ? "Type shortcut…" : (model.hotkeys[mode]?.displayString ?? "—"))
                .font(.system(.body, design: .rounded).weight(.medium))
                .frame(minWidth: 110)
                .foregroundStyle(recording ? Color.accentColor : Color.primary)
        }
        .glassButton()
    }
}
