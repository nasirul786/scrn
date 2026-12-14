import AppKit
import ScreenCaptureKit

enum Permissions {
    /// True if SCRN may capture the screen. `CGPreflightScreenCaptureAccess` can stay false until the app
    /// restarts even after access is granted, so ScreenCaptureKit itself gets the final say.
    @MainActor
    static func ensureScreenRecording() async -> Bool {
        if CGPreflightScreenCaptureAccess() { return true }
        if (try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)) != nil { return true }

        let key = "didRequestScreenCapture"
        let firstTime = !UserDefaults.standard.bool(forKey: key)
        UserDefaults.standard.set(true, forKey: key)
        // The first request shows macOS's own prompt; only explain further on later attempts.
        if CGRequestScreenCaptureAccess() { return true }
        if !firstTime { showDeniedAlert() }
        return false
    }

    @MainActor
    static func showDeniedAlert() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "SCRN needs Screen Recording permission"
        alert.informativeText = """
        Open System Settings → Privacy & Security → Screen & System Audio Recording and turn on SCRN.

        If SCRN is already on, select it, remove it with the − button, then quit and reopen SCRN and allow it again.
        """
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Quit SCRN")
        alert.addButton(withTitle: "Cancel")
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                NSWorkspace.shared.open(url)
            }
        case .alertSecondButtonReturn:
            NSApp.terminate(nil)
        default:
            break
        }
    }
}
