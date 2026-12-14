import AppKit
import SCRNCore

/// Editor toolbar: tools · stroke colour + swatches · border width · fill · undo/redo · Copy / Save.
@MainActor
final class EditorToolbar: NSView {
    var onToolChange: ((Tool) -> Void)?
    var onStyleChange: ((ShapeStyle) -> Void)?
    var onUndo: (() -> Void)?
    var onRedo: (() -> Void)?
    var onCopy: (() -> Void)?
    var onSave: (() -> Void)?

    private(set) var tool: Tool = .arrow
    private(set) var style = ShapeStyle(stroke: RGBA(r: 1, g: 0.23, b: 0.19), lineWidth: 4, fill: nil)

    private static let tools: [(Tool, String, String)] = [
        (.brush, "scribble", "Brush (B)"),
        (.arrow, "arrow.up.right", "Arrow (A)"),
        (.box, "rectangle", "Box (R)"),
        (.circle, "circle", "Circle (O)"),
        (.line, "line.diagonal", "Line (L)"),
    ]

    private static let swatches: [(String, NSColor)] = [
        ("Red", NSColor(srgbRed: 1, green: 0.23, blue: 0.19, alpha: 1)),
        ("Orange", NSColor(srgbRed: 1, green: 0.58, blue: 0, alpha: 1)),
        ("Yellow", NSColor(srgbRed: 1, green: 0.8, blue: 0, alpha: 1)),
        ("Green", NSColor(srgbRed: 0.2, green: 0.78, blue: 0.35, alpha: 1)),
        ("Blue", NSColor(srgbRed: 0, green: 0.48, blue: 1, alpha: 1)),
        ("Black", NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)),
        ("White", NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)),
    ]

    private let toolControl = NSSegmentedControl()
    private let strokeWell = NSColorWell(style: .minimal)
    private let widthSlider = NSSlider(value: 4, minValue: 1, maxValue: 20, target: nil, action: nil)
    private let widthLabel = NSTextField(labelWithString: "4")
    private let fillCheck = NSButton(checkboxWithTitle: "Fill", target: nil, action: nil)
    private let fillWell = NSColorWell(style: .minimal)
    private let undoButton = NSButton()
    private let redoButton = NSButton()

    init() {
        super.init(frame: .zero)
        build()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func build() {
        wantsLayer = true

        // Tools
        toolControl.segmentCount = Self.tools.count
        toolControl.trackingMode = .selectOne
        for (i, (_, symbol, tip)) in Self.tools.enumerated() {
            toolControl.setImage(NSImage(systemSymbolName: symbol, accessibilityDescription: tip), forSegment: i)
            toolControl.setToolTip(tip, forSegment: i)
            toolControl.setWidth(34, forSegment: i)
        }
        toolControl.selectedSegment = Self.tools.firstIndex { $0.0 == tool } ?? 1
        toolControl.target = self
        toolControl.action = #selector(toolChanged)

        // Stroke colour
        strokeWell.color = NSColor(srgbRed: style.stroke.r, green: style.stroke.g, blue: style.stroke.b, alpha: style.stroke.a)
        strokeWell.toolTip = "Border colour"
        strokeWell.target = self
        strokeWell.action = #selector(strokeColorChanged)
        let swatchViews: [NSView] = Self.swatches.map { name, color in
            let b = SwatchButton(color: color, target: self, action: #selector(swatchTapped(_:)))
            b.toolTip = name
            return b
        }
        let swatchStack = NSStackView(views: swatchViews)
        swatchStack.spacing = 4

        // Width
        widthSlider.target = self
        widthSlider.action = #selector(widthChanged)
        widthSlider.toolTip = "Border width"
        widthSlider.widthAnchor.constraint(equalToConstant: 90).isActive = true
        widthLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        widthLabel.textColor = .secondaryLabelColor
        widthLabel.widthAnchor.constraint(equalToConstant: 18).isActive = true
        let widthIcon = NSImageView(image: NSImage(systemSymbolName: "lineweight", accessibilityDescription: "Width")!)
        widthIcon.contentTintColor = .secondaryLabelColor

        // Fill
        fillCheck.target = self
        fillCheck.action = #selector(fillChanged)
        fillCheck.toolTip = "Fill the inside of boxes and circles"
        fillWell.color = NSColor(srgbRed: 1, green: 0.8, blue: 0, alpha: 0.35)
        fillWell.toolTip = "Fill colour"
        fillWell.target = self
        fillWell.action = #selector(fillChanged)

        // Undo / redo
        for (b, symbol, tip, sel) in [(undoButton, "arrow.uturn.backward", "Undo (⌘Z)", #selector(undoTapped)),
                                      (redoButton, "arrow.uturn.forward", "Redo (⇧⌘Z)", #selector(redoTapped))] {
            b.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)
            b.bezelStyle = .texturedRounded
            b.toolTip = tip
            b.target = self
            b.action = sel
        }

        // Copy / Save
        let copy = NSButton(title: "Copy", image: NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: nil)!,
                            target: self, action: #selector(copyTapped))
        copy.imagePosition = .imageLeading
        copy.toolTip = "Copy to clipboard (⌘C)"
        let save = NSButton(title: "Save", image: NSImage(systemSymbolName: "square.and.arrow.down", accessibilityDescription: nil)!,
                            target: self, action: #selector(saveTapped))
        save.imagePosition = .imageLeading
        save.bezelColor = .controlAccentColor
        save.toolTip = "Save to folder (⌘S)"
        [copy, save].forEach { $0.bezelStyle = .rounded }

        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)

        let stack = NSStackView(views: [
            toolControl, divider(),
            strokeWell, swatchStack, divider(),
            widthIcon, widthSlider, widthLabel, divider(),
            fillCheck, fillWell,
            spacer,
            undoButton, redoButton, divider(),
            copy, save,
        ])
        stack.orientation = .horizontal
        stack.spacing = 8
        stack.alignment = .centerY
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            strokeWell.widthAnchor.constraint(equalToConstant: 36),
            fillWell.widthAnchor.constraint(equalToConstant: 36),
        ])

        let line = NSBox()
        line.boxType = .separator
        line.translatesAutoresizingMaskIntoConstraints = false
        addSubview(line)
        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: leadingAnchor),
            line.trailingAnchor.constraint(equalTo: trailingAnchor),
            line.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        updateFillEnabled()
    }

    private func divider() -> NSView {
        let v = NSBox()
        v.boxType = .separator
        v.heightAnchor.constraint(equalToConstant: 22).isActive = true
        return v
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
    }

    // MARK: Public

    func select(_ newTool: Tool) {
        tool = newTool
        toolControl.selectedSegment = Self.tools.firstIndex { $0.0 == newTool } ?? 0
        updateFillEnabled()
        onToolChange?(newTool)
    }

    func setUndoState(canUndo: Bool, canRedo: Bool) {
        undoButton.isEnabled = canUndo
        redoButton.isEnabled = canRedo
    }

    // MARK: Actions

    @objc private func toolChanged() {
        select(Self.tools[max(toolControl.selectedSegment, 0)].0)
    }

    @objc private func strokeColorChanged() {
        style.stroke = Self.rgba(strokeWell.color)
        onStyleChange?(style)
    }

    @objc private func swatchTapped(_ sender: SwatchButton) {
        strokeWell.color = sender.color
        strokeColorChanged()
    }

    @objc private func widthChanged() {
        style.lineWidth = CGFloat(widthSlider.doubleValue.rounded())
        widthLabel.stringValue = "\(Int(style.lineWidth))"
        onStyleChange?(style)
    }

    @objc private func fillChanged() {
        style.fill = fillCheck.state == .on ? Self.rgba(fillWell.color) : nil
        updateFillEnabled()
        onStyleChange?(style)
    }

    private func updateFillEnabled() {
        let fillable = tool == .box || tool == .circle
        fillCheck.isEnabled = fillable
        fillWell.isEnabled = fillable && fillCheck.state == .on
    }

    @objc private func undoTapped() { onUndo?() }
    @objc private func redoTapped() { onRedo?() }
    @objc private func copyTapped() { onCopy?() }
    @objc private func saveTapped() { onSave?() }

    static func rgba(_ c: NSColor) -> RGBA {
        let s = c.usingColorSpace(.sRGB) ?? c
        return RGBA(r: s.redComponent, g: s.greenComponent, b: s.blueComponent, a: s.alphaComponent)
    }
}

/// Small round colour button.
final class SwatchButton: NSButton {
    let color: NSColor

    init(color: NSColor, target: AnyObject, action: Selector) {
        self.color = color
        super.init(frame: CGRect(x: 0, y: 0, width: 18, height: 18))
        self.target = target
        self.action = action
        isBordered = false
        title = ""
        widthAnchor.constraint(equalToConstant: 18).isActive = true
        heightAnchor.constraint(equalToConstant: 18).isActive = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 1.5, dy: 1.5)
        color.setFill()
        NSBezierPath(ovalIn: r).fill()
        NSColor.separatorColor.setStroke()
        let p = NSBezierPath(ovalIn: r)
        p.lineWidth = 1
        p.stroke()
    }
}
