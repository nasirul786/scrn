import AppKit

/// Floating thumbnail in the bottom-right corner with Save / Copy / Edit. Auto-dismisses; hovering pauses it.
@MainActor
final class PreviewPanel: NSObject {
    private static var current: PreviewPanel?

    private let panel: NSPanel
    private var dismissWork: DispatchWorkItem?
    private let actions: (save: () -> Void, copy: () -> Void, edit: () -> Void)
    private var handled = false
    private static let lifetime: TimeInterval = 6

    static func show(_ capture: Capture, onSave: @escaping () -> Void, onCopy: @escaping () -> Void, onEdit: @escaping () -> Void) {
        current?.dismissKeepingShot()
        let p = PreviewPanel(capture: capture, actions: (onSave, onCopy, onEdit))
        current = p
        p.present()
    }

    private init(capture: Capture, actions: (save: () -> Void, copy: () -> Void, edit: () -> Void)) {
        self.actions = actions
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        build(capture)
    }

    private func build(_ capture: Capture) {
        let padding: CGFloat = 10
        let maxThumb = CGSize(width: 260, height: 170)
        let ratio = min(maxThumb.width / capture.pointSize.width, maxThumb.height / capture.pointSize.height, 1)
        let thumbSize = CGSize(width: max(120, capture.pointSize.width * ratio), height: max(40, capture.pointSize.height * ratio))
        let buttonRow: CGFloat = 30
        let size = CGSize(width: max(thumbSize.width, 266) + padding * 2, height: thumbSize.height + buttonRow + padding * 3)

        let root = HoverView(frame: CGRect(origin: .zero, size: size))
        let content = NSView()
        let glass = Glass.surface(content, cornerRadius: 20, tint: .windowBackgroundColor.withAlphaComponent(0.6))
        root.addSubview(glass)
        Glass.pin(glass, to: root)
        root.onHoverChange = { [weak self] inside in
            if inside { self?.dismissWork?.cancel() } else { self?.scheduleDismiss() }
        }

        let imageView = ClickableImageView(frame: CGRect(x: (size.width - thumbSize.width) / 2, y: buttonRow + padding * 2,
                                                         width: thumbSize.width, height: thumbSize.height))
        imageView.image = capture.nsImage
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.wantsLayer = true
        imageView.layer?.cornerRadius = 10 // concentric with the panel's corners
        imageView.layer?.masksToBounds = true
        imageView.layer?.borderWidth = 1
        imageView.layer?.borderColor = NSColor.white.withAlphaComponent(0.25).cgColor
        imageView.toolTip = "Click to edit"
        imageView.onClick = { [weak self] in self?.perform(self?.actions.edit) }
        content.addSubview(imageView)

        let save = Self.button("Save", symbol: "square.and.arrow.down", target: self, action: #selector(saveTapped))
        let copy = Self.button("Copy", symbol: "doc.on.doc", target: self, action: #selector(copyTapped))
        let edit = Self.button("Edit", symbol: "pencil.tip.crop.circle", target: self, action: #selector(editTapped))
        let stack = NSStackView(views: [save, copy, edit])
        stack.distribution = .fillEqually
        stack.spacing = 6
        stack.frame = CGRect(x: padding, y: padding, width: size.width - padding * 2 - 32, height: buttonRow)
        content.addSubview(stack)

        let close = PointerButton(image: NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Close")!,
                             target: self, action: #selector(closeTapped))
        close.isBordered = false
        close.contentTintColor = .secondaryLabelColor
        close.frame = CGRect(x: size.width - padding - 22, y: padding + 4, width: 22, height: 22)
        close.toolTip = "Discard"
        content.addSubview(close)

        panel.contentView = root
        panel.setContentSize(size)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        if #available(macOS 26.0, *) { panel.hasShadow = false } else { panel.hasShadow = true } // glass draws its own edge
        panel.level = .floating
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
    }

    private static func button(_ title: String, symbol: String, target: AnyObject, action: Selector) -> NSButton {
        let b = PointerButton(title: title, image: NSImage(systemSymbolName: symbol, accessibilityDescription: title)!,
                         target: target, action: action)
        b.imagePosition = .imageLeading
        b.bezelStyle = .rounded // a filled capsule: a glass button on a glass panel is hard to read
        b.controlSize = .regular
        return b
    }

    private func present() {
        let visible = NSScreen.underMouse.visibleFrame
        let size = panel.frame.size
        let final = CGRect(x: visible.maxX - size.width - 16, y: visible.minY + 16, width: size.width, height: size.height)
        panel.setFrame(final.offsetBy(dx: 40, dy: 0), display: false)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            panel.animator().setFrame(final, display: true)
            panel.animator().alphaValue = 1
        }
        scheduleDismiss()
    }

    private func scheduleDismiss() {
        dismissWork?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.dismissKeepingShot() } }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.lifetime, execute: work)
    }

    private func perform(_ action: (() -> Void)?) {
        handled = true
        close()
        action?()
    }

    /// Timed out or replaced by a newer capture without the user choosing: save it, like macOS's own thumbnail.
    private func dismissKeepingShot() {
        let save = handled ? nil : actions.save
        handled = true
        close()
        save?()
    }

    func close() {
        dismissWork?.cancel()
        panel.orderOut(nil)
        // Release on the next run-loop turn, not from inside our own button action.
        if Self.current === self { DispatchQueue.main.async { if Self.current === self { Self.current = nil } } }
    }

    @objc private func saveTapped() { perform(actions.save) }
    @objc private func copyTapped() { perform(actions.copy) }
    @objc private func editTapped() { perform(actions.edit) }
    @objc private func closeTapped() { handled = true; close() }
}

private final class HoverView: NSView {
    var onHoverChange: ((Bool) -> Void)?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { onHoverChange?(true) }
    override func mouseExited(with event: NSEvent) { onHoverChange?(false) }
}

private final class ClickableImageView: NSImageView {
    var onClick: (() -> Void)?
    override func mouseDown(with event: NSEvent) { onClick?() }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}
