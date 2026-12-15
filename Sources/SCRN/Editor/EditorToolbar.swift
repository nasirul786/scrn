import AppKit
import SCRNCore

/// The editor's top bar: tools · stroke colour + swatches · border width · fill + opacity.
/// It reports changes and shows whatever style the editor gives it: the selected annotation's, or the one for the next drawing.
@MainActor
final class EditorToolbar: NSView {
    var onToolChange: ((Tool) -> Void)?
    var onStyleChange: ((StyleChange) -> Void)?

    private(set) var tool: Tool = .arrow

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

    private(set) var swatchButtons: [SwatchButton] = []
    private let strokeWell = PointerColorWell(style: .minimal)
    private let widthSlider = NSSlider(value: 4, minValue: 1, maxValue: 20, target: nil, action: nil)
    private let widthLabel = NSTextField(labelWithString: "4")
    private let fillCheck = PointerButton(checkboxWithTitle: "Fill", target: nil, action: nil)
    private let fillWell = PointerColorWell(style: .minimal)
    private let opacitySlider = NSSlider(value: 35, minValue: 5, maxValue: 100, target: nil, action: nil)
    private let opacityLabel = NSTextField(labelWithString: "35%")
    private(set) lazy var picker = ToolPicker(tools: Self.tools) { [weak self] in self?.select($0) }

    init() {
        super.init(frame: .zero)
        build()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func build() {
        // Stroke colour
        strokeWell.toolTip = "Border colour"
        strokeWell.target = self
        strokeWell.action = #selector(strokeColorChanged)
        swatchButtons = Self.swatches.map { name, color in
            let b = SwatchButton(color: color, target: self, action: #selector(swatchTapped(_:)))
            b.toolTip = name
            return b
        }
        let swatchStack = NSStackView(views: swatchButtons)
        swatchStack.spacing = 1

        // Width
        widthSlider.target = self
        widthSlider.action = #selector(widthChanged)
        widthSlider.toolTip = "Border width"
        widthSlider.widthAnchor.constraint(equalToConstant: 70).isActive = true
        widthLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        widthLabel.textColor = .secondaryLabelColor
        widthLabel.widthAnchor.constraint(equalToConstant: 18).isActive = true
        let widthIcon = NSImageView(image: NSImage(systemSymbolName: "lineweight", accessibilityDescription: "Width")!)
        widthIcon.contentTintColor = .secondaryLabelColor

        // Fill
        fillCheck.target = self
        fillCheck.action = #selector(fillChanged)
        fillCheck.toolTip = "Fill the inside of boxes and circles"
        fillWell.toolTip = "Fill colour"
        fillWell.target = self
        fillWell.action = #selector(fillChanged)
        opacitySlider.target = self
        opacitySlider.action = #selector(fillChanged)
        opacitySlider.toolTip = "Fill opacity"
        opacitySlider.widthAnchor.constraint(equalToConstant: 60).isActive = true
        opacityLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        opacityLabel.textColor = .secondaryLabelColor
        opacityLabel.widthAnchor.constraint(equalToConstant: 32).isActive = true

        let stack = NSStackView(views: [
            Glass.group([picker], inset: 5),
            Glass.group([strokeWell, swatchStack, widthIcon, widthSlider, widthLabel]),
            Glass.group([fillCheck, fillWell, opacitySlider, opacityLabel]),
        ])
        stack.orientation = .horizontal
        stack.spacing = 8
        stack.alignment = .centerY
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
            strokeWell.widthAnchor.constraint(equalToConstant: 36),
            fillWell.widthAnchor.constraint(equalToConstant: 36),
        ])
        show(style: EditorPreferences().style, fillColor: EditorPreferences().fillColor, isFillable: false)
    }

    // MARK: Public

    func select(_ newTool: Tool) {
        tool = newTool
        picker.select(newTool)
        onToolChange?(newTool)
    }

    /// Updates the controls without sending changes back. `fillColor` is shown while the fill is off.
    func show(style: ShapeStyle, fillColor: RGBA, isFillable: Bool) {
        // Only touch controls that differ, so a slider or colour panel in use isn't disturbed.
        if Self.rgba(strokeWell.color) != style.stroke { strokeWell.color = Self.color(style.stroke) }
        if widthSlider.doubleValue.rounded() != style.lineWidth { widthSlider.doubleValue = style.lineWidth }
        for b in swatchButtons { b.isSelected = Self.rgba(b.color).isClose(to: style.stroke) }
        widthLabel.stringValue = "\(Int(style.lineWidth))"

        fillCheck.state = style.fill != nil ? .on : .off
        let fill = style.fill ?? fillColor
        let opaque = RGBA(r: fill.r, g: fill.g, b: fill.b)
        if Self.rgba(fillWell.color) != opaque { fillWell.color = Self.color(opaque) }
        let percent = (fill.a * 100).rounded()
        if opacitySlider.doubleValue.rounded() != percent { opacitySlider.doubleValue = percent }
        opacityLabel.stringValue = "\(Int(percent))%"

        fillCheck.isEnabled = isFillable
        for control in [fillWell, opacitySlider] as [NSControl] { control.isEnabled = isFillable && style.fill != nil }
    }

    // MARK: Actions

    @objc private func strokeColorChanged() {
        onStyleChange?(.stroke(Self.rgba(strokeWell.color)))
    }

    @objc private func swatchTapped(_ sender: SwatchButton) {
        strokeWell.color = sender.color
        strokeColorChanged()
    }

    @objc private func widthChanged() {
        onStyleChange?(.lineWidth(CGFloat(widthSlider.doubleValue.rounded())))
    }

    @objc private func fillChanged() {
        var color = Self.rgba(fillWell.color)
        color.a = CGFloat(opacitySlider.doubleValue.rounded() / 100)
        onStyleChange?(.fill(fillCheck.state == .on ? color : nil))
    }

    private static func color(_ c: RGBA) -> NSColor { NSColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: c.a) }

    static func rgba(_ c: NSColor) -> RGBA {
        let s = c.usingColorSpace(.sRGB) ?? c
        return RGBA(r: s.redComponent, g: s.greenComponent, b: s.blueComponent, a: s.alphaComponent)
    }
}

/// Small round colour button, with a ring around it while its colour is in use.
final class SwatchButton: PointerButton {
    private static let size: CGFloat = 22

    let color: NSColor
    var isSelected = false {
        didSet {
            needsDisplay = true
            setAccessibilityValue(isSelected)
        }
    }

    init(color: NSColor, target: AnyObject, action: Selector) {
        self.color = color
        super.init(frame: CGRect(x: 0, y: 0, width: Self.size, height: Self.size))
        self.target = target
        self.action = action
        isBordered = false
        title = ""
        setAccessibilityRole(.radioButton)
        widthAnchor.constraint(equalToConstant: Self.size).isActive = true
        heightAnchor.constraint(equalToConstant: Self.size).isActive = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        let dot = NSBezierPath(ovalIn: bounds.insetBy(dx: 4, dy: 4))
        color.setFill()
        dot.fill()
        dot.lineWidth = 1
        NSColor.separatorColor.setStroke()
        dot.stroke()
        if isSelected {
            let ring = NSBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1))
            ring.lineWidth = 2
            NSColor.labelColor.setStroke()
            ring.stroke()
        }
    }
}

private extension RGBA {
    /// Ignores the tiny differences left by colour conversions.
    func isClose(to o: RGBA) -> Bool {
        max(abs(r - o.r), abs(g - o.g), abs(b - o.b), abs(a - o.a)) < 0.01
    }
}
