import AppKit
import SwiftUI

/// Liquid Glass on macOS 26 and later, and the closest frosted material on macOS 14 and 15.
/// Windows get a see-through frosted backdrop; controls, panels and labels float on it as glass.
@MainActor
enum Glass {
    /// Puts `content` on a glass surface. The surface sizes itself to the content plus `insets`.
    /// A `tint` keeps text readable on glass that floats straight over other apps.
    static func surface(_ content: NSView, cornerRadius: CGFloat, insets: NSEdgeInsets = NSEdgeInsets(), tint: NSColor? = nil) -> NSView {
        let padded = NSView()
        content.translatesAutoresizingMaskIntoConstraints = false
        padded.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: padded.leadingAnchor, constant: insets.left),
            content.trailingAnchor.constraint(equalTo: padded.trailingAnchor, constant: -insets.right),
            content.topAnchor.constraint(equalTo: padded.topAnchor, constant: insets.top),
            content.bottomAnchor.constraint(equalTo: padded.bottomAnchor, constant: -insets.bottom),
        ])
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = cornerRadius
            glass.contentView = padded
            glass.tintColor = tint
            return glass
        }
        let effect = NSVisualEffectView()
        effect.material = .hudWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = cornerRadius
        effect.layer?.masksToBounds = true
        effect.addSubview(padded)
        pin(padded, to: effect)
        return effect
    }

    /// Related controls in a row on one glass capsule.
    static func group(_ views: [NSView], spacing: CGFloat = 8, inset: CGFloat = 10) -> NSView {
        let row = NSStackView(views: views)
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = spacing
        let height: CGFloat = 36
        row.heightAnchor.constraint(equalToConstant: height).isActive = true
        return surface(row, cornerRadius: height / 2, insets: NSEdgeInsets(top: 0, left: inset, bottom: 0, right: inset))
    }

    /// The frosted view behind a whole window's content.
    static func backdrop() -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        // Keeps text readable when there's something bright behind the window.
        let tint = BackdropTint()
        v.addSubview(tint)
        pin(tint, to: v)
        return v
    }

    /// Lets a window's backdrop show through, right up under its title bar.
    static func makeSeeThrough(_ window: NSWindow) {
        window.styleMask.insert(.fullSizeContentView)
        window.titlebarAppearsTransparent = true
        CenteredTitle.install(in: window)
        window.isOpaque = false
        window.backgroundColor = .clear
    }

    /// A glass button. `prominent` tints it with the accent colour.
    static func style(_ button: NSButton, prominent: Bool = false) {
        if #available(macOS 26.0, *) { button.bezelStyle = .glass } else { button.bezelStyle = .rounded }
        if prominent { button.bezelColor = .controlAccentColor }
    }

    static func pin(_ view: NSView, to parent: NSView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
            view.topAnchor.constraint(equalTo: parent.topAnchor),
            view.bottomAnchor.constraint(equalTo: parent.bottomAnchor),
        ])
    }
}

private final class BackdropTint: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.withAlphaComponent(0.4).setFill()
        dirtyRect.fill()
    }
}

/// A small line of text on a glass capsule. Mouse clicks pass through it.
final class GlassLabel: NSView {
    private let label = NSTextField(labelWithString: "")
    private let padding: CGSize

    init(font: NSFont, padding: CGSize) {
        self.padding = padding
        super.init(frame: .zero)
        label.font = font
        label.textColor = .labelColor
        let height = ceil(font.ascender - font.descender + font.leading) + padding.height * 2
        let surface = Glass.surface(label, cornerRadius: height / 2,
                                    insets: NSEdgeInsets(top: padding.height, left: padding.width, bottom: padding.height, right: padding.width))
        addSubview(surface)
        Glass.pin(surface, to: self)
    }

    required init?(coder: NSCoder) { fatalError() }

    var text: String {
        get { label.stringValue }
        set {
            label.stringValue = newValue
            let size = label.intrinsicContentSize
            setFrameSize(CGSize(width: ceil(size.width) + padding.width * 2, height: ceil(size.height) + padding.height * 2))
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// The window's title in the middle of the title bar. (macOS 26 puts its own title on the left.)
final class CenteredTitle: NSTextField {
    static func install(in window: NSWindow) {
        guard let bar = window.standardWindowButton(.closeButton)?.superview else { return }
        let label = CenteredTitle(labelWithString: window.title)
        label.font = .titleBarFont(ofSize: 0)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: bar.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
        ])
        window.titleVisibility = .hidden // still used by accessibility and Mission Control
        // Dim it with the rest of the title bar while the window is inactive.
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            NotificationCenter.default.addObserver(label, selector: #selector(updateColor), name: name, object: window)
        }
        label.updateColor()
    }

    @objc private func updateColor() { textColor = window?.isKeyWindow == true ? .labelColor : .tertiaryLabelColor }

    /// Clicks go to the title bar, so the window can be dragged by its title.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

// MARK: - SwiftUI

struct GlassBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView { Glass.backdrop() }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

extension View {
    @ViewBuilder func glassButton() -> some View {
        if #available(macOS 26.0, *) { buttonStyle(.glass).pointingHand() } else { pointingHand() }
    }
}
