import AppKit
import ScreenCaptureKit
import SCRNCore

/// A window the user can pick in window mode, in CG global coordinates.
struct PickableWindow {
    let id: CGWindowID
    let frame: CGRect
}

@MainActor
final class CaptureService {
    private let overlay = SelectionOverlay()
    private(set) var isCapturing = false

    func capture(_ mode: CaptureMode) async -> Capture? {
        guard !isCapturing else { return nil }
        isCapturing = true
        defer { isCapturing = false }
        do {
            switch mode {
            case .fullScreen: return try await captureFullScreen()
            case .area: return try await captureArea()
            case .window: return try await captureWindow()
            }
        } catch {
            NSLog("SCRN capture failed: \(error)")
            if (error as NSError).domain == SCStreamErrorDomain,
               (error as NSError).code == SCStreamError.userDeclined.rawValue {
                Permissions.showDeniedAlert()
            } else {
                Toast.show("Capture failed")
            }
            return nil
        }
    }

    // MARK: - Modes

    private func captureFullScreen() async throws -> Capture? {
        let screen = NSScreen.underMouse
        return try await captureDisplay(of: screen, sourceRect: nil)
    }

    private func captureArea() async throws -> Capture? {
        guard case .area(let screen, let rect)? = await overlay.run(.area) else { return nil }
        // rect is in the screen's local Cocoa coords (bottom-left). ScreenCaptureKit wants top-left.
        let topLeft = CGRect(x: rect.minX, y: screen.frame.height - rect.maxY, width: rect.width, height: rect.height)
        return try await captureDisplay(of: screen, sourceRect: topLeft)
    }

    private func captureWindow() async throws -> Capture? {
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        let scByID = Dictionary(uniqueKeysWithValues: content.windows.map { ($0.windowID, $0) })
        let pickable = Self.frontToBackWindows().filter { scByID[$0.id] != nil }
        guard case .window(let picked)? = await overlay.run(.window(pickable)),
              let scWindow = scByID[picked.id] else { return nil }

        let cocoaFrame = Coords.cgToCocoa(scWindow.frame)
        let screen = NSScreen.screens.first { $0.frame.intersects(cocoaFrame) } ?? NSScreen.underMouse
        let scale = screen.backingScaleFactor
        let config = SCStreamConfiguration()
        config.width = Int(scWindow.frame.width * scale)
        config.height = Int(scWindow.frame.height * scale)
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        let filter = SCContentFilter(desktopIndependentWindow: scWindow)
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        return Capture(image: image, pointSize: scWindow.frame.size)
    }

    // MARK: - Helpers

    private func captureDisplay(of screen: NSScreen, sourceRect: CGRect?) async throws -> Capture? {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == screen.displayID }) else {
            Toast.show("Capture failed: display not found")
            return nil
        }
        let ownApps = content.applications.filter { $0.processID == getpid() }
        let filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])

        let scale = screen.backingScaleFactor
        let area = sourceRect ?? CGRect(origin: .zero, size: screen.frame.size)
        let config = SCStreamConfiguration()
        config.sourceRect = area
        config.width = Int((area.width * scale).rounded())
        config.height = Int((area.height * scale).rounded())
        config.showsCursor = false
        config.captureResolution = .best
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        return Capture(image: image, pointSize: area.size)
    }

    /// Normal app windows on screen, frontmost first, excluding SCRN's own.
    private static func frontToBackWindows() -> [PickableWindow] {
        guard let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return [] }
        let me = getpid()
        return info.compactMap { w in
            guard (w[kCGWindowLayer as String] as? Int) == 0,
                  (w[kCGWindowOwnerPID as String] as? Int32) != me,
                  (w[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let id = w[kCGWindowNumber as String] as? CGWindowID,
                  let boundsDict = w[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict),
                  bounds.width >= 40, bounds.height >= 40 else { return nil }
            return PickableWindow(id: id, frame: bounds)
        }
    }
}
