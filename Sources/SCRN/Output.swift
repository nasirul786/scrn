import AppKit
import SCRNCore

@MainActor
enum Output {
    static var desktop: URL {
        FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Desktop")
    }

    /// Saves to the configured folder (falling back to Desktop). Returns the file URL.
    @discardableResult
    static func save(_ image: CGImage, settings: AppSettings) -> URL? {
        guard let data = encode(image, as: settings.format),
              let (url, usedFallback) = saveWithFallback(data, preferred: settings.saveDirectory, fallback: desktop,
                                                         baseName: screenshotBaseName(for: Date()),
                                                         ext: settings.format.fileExtension) else {
            copy(image, pointSize: CGSize(width: image.width, height: image.height), announce: false)
            Toast.show("Couldn't save — copied to clipboard instead")
            return nil
        }
        if usedFallback && settings.saveDirectory != nil {
            Toast.show("Folder unavailable — saved to Desktop")
        } else {
            Toast.show("Saved \(url.lastPathComponent)")
        }
        return url
    }

    static func copy(_ image: CGImage, pointSize: CGSize, announce: Bool = true) {
        let pb = NSPasteboard.general
        pb.clearContents()
        let rep = NSBitmapImageRep(cgImage: image)
        rep.size = pointSize
        let ns = NSImage(size: pointSize)
        ns.addRepresentation(rep)
        // PNG first (lossless, widely accepted), then TIFF via NSImage.
        if let png = rep.representation(using: .png, properties: [:]) {
            pb.declareTypes([.png, .tiff], owner: nil)
            pb.setData(png, forType: .png)
            if let tiff = ns.tiffRepresentation { pb.setData(tiff, forType: .tiff) }
        } else {
            pb.writeObjects([ns])
        }
        if announce { Toast.show("Copied to clipboard") }
    }

    static func playShutter(_ settings: AppSettings) {
        guard settings.playSound else { return }
        let path = "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/Screen Capture.aif"
        (NSSound(contentsOfFile: path, byReference: true) ?? NSSound(named: "Tink"))?.play()
    }
}

/// A small transient message near the top-centre of the screen under the mouse.
@MainActor
enum Toast {
    private static var panel: NSPanel?
    private static var hideWork: DispatchWorkItem?

    static func show(_ message: String) {
        hideWork?.cancel()
        panel?.orderOut(nil)

        let label = GlassLabel(font: .systemFont(ofSize: 13, weight: .medium), padding: CGSize(width: 18, height: 10))
        label.text = message
        let size = label.frame.size

        let screen = NSScreen.underMouse.visibleFrame
        let p = NSPanel(contentRect: CGRect(x: screen.midX - size.width / 2, y: screen.maxY - size.height - 24,
                                            width: size.width, height: size.height),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.level = .statusBar
        if #available(macOS 26.0, *) { p.hasShadow = false } else { p.hasShadow = true }
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = label
        p.orderFrontRegardless()
        panel = p

        let work = DispatchWorkItem { MainActor.assumeIsolated { panel?.orderOut(nil); panel = nil } }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: work)
    }
}
