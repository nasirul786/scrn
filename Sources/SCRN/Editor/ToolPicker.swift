import AppKit
import SCRNCore

/// The drawing tools in a row, with a glass droplet behind the chosen one that flows to the next.
@MainActor
final class ToolPicker: NSView {
    private static let buttonSize = CGSize(width: 36, height: 28)
    private static let spacing: CGFloat = 2

    private let buttons: [(tool: Tool, button: NSButton)]
    private let highlight = Highlight()
    private let onPick: (Tool) -> Void
    private var selected: Tool
    private var pill: LiquidPill
    private var displayLink: CADisplayLink?
    private var lastFrame: CFTimeInterval = 0

    init(tools: [(Tool, String, String)], onPick: @escaping (Tool) -> Void) {
        self.onPick = onPick
        selected = tools[0].0
        pill = LiquidPill(x: 0, width: Self.buttonSize.width)
        buttons = tools.map { tool, symbol, tip in
            let b = PointerButton()
            b.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)
            b.symbolConfiguration = .init(pointSize: 14, weight: .medium)
            b.isBordered = false
            b.contentTintColor = .labelColor
            b.toolTip = tip
            b.setAccessibilityRole(.radioButton)
            return (tool, b)
        }
        super.init(frame: .zero)
        addSubview(highlight) // behind the icons
        for (_, b) in buttons {
            b.target = self
            b.action = #selector(tapped(_:))
            addSubview(b)
        }
        setAccessibilityRole(.radioGroup)
        layoutButtons()
        placeHighlight()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: NSSize {
        NSSize(width: CGFloat(buttons.count) * (Self.buttonSize.width + Self.spacing) - Self.spacing, height: Self.buttonSize.height)
    }

    var highlightFrame: CGRect { highlight.frame }

    func frame(of tool: Tool) -> CGRect {
        let i = buttons.firstIndex { $0.tool == tool } ?? 0
        return CGRect(origin: CGPoint(x: CGFloat(i) * (Self.buttonSize.width + Self.spacing), y: 0), size: Self.buttonSize)
    }

    func select(_ tool: Tool) {
        selected = tool
        for (t, b) in buttons { b.setAccessibilityValue(t == tool) }
        pill.move(to: frame(of: tool).minX)
        if window?.isVisible == true, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            startAnimation()
        } else {
            finishAnimation()
        }
    }

    /// Puts the highlight straight at the chosen tool.
    func finishAnimation() {
        stopAnimation()
        pill = LiquidPill(x: frame(of: selected).minX, width: Self.buttonSize.width)
        placeHighlight()
    }

    @objc private func tapped(_ sender: NSButton) {
        if let tool = buttons.first(where: { $0.button === sender })?.tool { onPick(tool) }
    }

    // MARK: Layout and animation

    override func layout() {
        super.layout()
        layoutButtons()
    }

    private func layoutButtons() {
        for (tool, b) in buttons { b.frame = frame(of: tool) }
    }

    private func placeHighlight() {
        // The longer the droplet stretches, the thinner it gets.
        let stretch = max(pill.width / pill.restWidth - 1, 0)
        let height = Self.buttonSize.height * (1 - min(stretch * 0.12, 0.3))
        highlight.setCapsule(CGRect(x: pill.x, y: (Self.buttonSize.height - height) / 2, width: max(pill.width, height), height: height))
    }

    private func startAnimation() {
        guard displayLink == nil else { return } // already moving: it heads for the new target
        lastFrame = 0
        let link = displayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    private func stopAnimation() {
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        pill.step(lastFrame == 0 ? 1 / 120 : CGFloat(link.timestamp - lastFrame))
        lastFrame = link.timestamp
        placeHighlight()
        if pill.isSettled { stopAnimation() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stopAnimation() } // the display link keeps this view alive while it runs
    }
}

/// The droplet itself: clear glass with a soft tint, or just the tint before macOS 26.
private final class Highlight: NSView {
    private let tint = NSView()
    private var glass: NSView?

    init() {
        super.init(frame: .zero)
        tint.wantsLayer = true
        if #available(macOS 26.0, *) {
            let g = NSGlassEffectView()
            g.style = .clear
            g.contentView = tint
            glass = g
            addSubview(g)
        } else {
            addSubview(tint)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    func setCapsule(_ rect: CGRect) {
        frame = rect
        (glass ?? tint).frame = bounds
        tint.frame = bounds
        tint.layer?.cornerRadius = rect.height / 2
        if #available(macOS 26.0, *) { (glass as? NSGlassEffectView)?.cornerRadius = rect.height / 2 }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateTint()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateTint()
    }

    private func updateTint() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            tint.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.16).cgColor
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
