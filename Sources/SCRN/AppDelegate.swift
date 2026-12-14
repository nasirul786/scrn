import AppKit
import UniformTypeIdentifiers
import SCRNCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let settings = AppSettings()
    let hotkeys = HotkeyManager()
    private let captureService = CaptureService()
    private var statusMenu: StatusMenu?
    private var editors: [EditorWindowController] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusMenu = StatusMenu(target: self)
        hotkeys.onTrigger = { [weak self] mode in self?.startCapture(mode) }
        applyHotkeys()
        #if DEBUG
        if DocScreenshots.runIfRequested(app: self) { return }
        #endif
        handleLaunchArguments()
    }

    /// `SCRN --edit <image>` opens an image in the editor; `SCRN --settings` opens Settings.
    private func handleLaunchArguments() {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--edit"), i + 1 < args.count {
            openImage(at: URL(fileURLWithPath: args[i + 1]))
        }
        if args.contains("--settings") { SettingsWindow.show(app: self) }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        urls.forEach(openImage(at:))
    }

    private func openImage(at url: URL) {
        guard let ns = NSImage(contentsOf: url),
              let cg = ns.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        openEditor(Capture(image: cg, pointSize: ns.size))
    }

    /// Re-registers global hotkeys from settings and refreshes the menu. Returns per-mode success.
    @discardableResult
    func applyHotkeys() -> [CaptureMode: Bool] {
        let all = settings.allHotkeys
        let result = hotkeys.register(all)
        statusMenu?.rebuild(hotkeys: all)
        return result
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        for editor in editors where editor.hasUnsavedChanges {
            if !editor.confirmDiscardOrSave() { return .terminateCancel }
        }
        return .terminateNow
    }

    // MARK: Capture

    func startCapture(_ mode: CaptureMode) {
        guard !captureService.isCapturing else { return }
        Task { @MainActor in
            guard await Permissions.ensureScreenRecording() else { return }
            // Let the status menu finish closing so it isn't in the shot.
            try? await Task.sleep(nanoseconds: 120_000_000)
            guard let capture = await captureService.capture(mode) else { return }
            Output.playShutter(settings)
            handle(capture)
        }
    }

    func handle(_ capture: Capture) {
        switch settings.afterCapture {
        case .save: Output.save(capture.image, settings: settings)
        case .copy: Output.copy(capture.image, pointSize: capture.pointSize)
        case .edit: openEditor(capture)
        case .showPreview:
            PreviewPanel.show(capture,
                              onSave: { [weak self] in guard let self else { return }; Output.save(capture.image, settings: self.settings) },
                              onCopy: { Output.copy(capture.image, pointSize: capture.pointSize) },
                              onEdit: { [weak self] in self?.openEditor(capture) })
        }
    }

    func openEditor(_ capture: Capture) {
        let editor = EditorWindowController(capture: capture, settings: settings)
        editor.onClose = { [weak self, weak editor] in
            // Release after the window has finished closing.
            DispatchQueue.main.async { self?.editors.removeAll { $0 === editor || $0.window?.isVisible == false } }
        }
        editors.append(editor)
        editor.present()
    }

    // MARK: Menu actions

    @objc func captureFromMenu(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let mode = CaptureMode(rawValue: raw) else { return }
        startCapture(mode)
    }

    @objc func openImageInEditor(_ sender: Any?) {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        openImage(at: url)
    }

    @objc func showSaveFolder(_ sender: Any?) {
        let dir = resolveSaveDirectory(preferred: settings.saveDirectory, fallback: Output.desktop).url
        NSWorkspace.shared.open(dir)
    }

    @objc func openSettings(_ sender: Any?) {
        SettingsWindow.show(app: self)
    }

    @objc func quit(_ sender: Any?) {
        NSApp.terminate(nil)
    }
}
