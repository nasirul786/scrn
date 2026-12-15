import AppKit

/// The editor's bottom bar: delete · undo · redo on the left, Copy and Save on the right.
@MainActor
final class EditorActionBar: NSView {
    var onDelete: (() -> Void)?
    var onUndo: (() -> Void)?
    var onRedo: (() -> Void)?
    var onCopy: (() -> Void)?
    var onSave: (() -> Void)?

    let deleteButton = PointerButton()
    let undoButton = PointerButton()
    let redoButton = PointerButton()

    init() {
        super.init(frame: .zero)
        for (b, symbol, tip, action) in [(deleteButton, "trash", "Delete the selected drawing (⌫)", #selector(deleteTapped)),
                                         (undoButton, "arrow.uturn.backward", "Undo (⌘Z)", #selector(undoTapped)),
                                         (redoButton, "arrow.uturn.forward", "Redo (⇧⌘Z)", #selector(redoTapped))] {
            b.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)
            b.symbolConfiguration = .init(pointSize: 14, weight: .medium)
            b.isBordered = false
            b.contentTintColor = .labelColor // white in dark mode; dimmed by the system while disabled
            b.toolTip = tip
            b.target = self
            b.action = action
            b.widthAnchor.constraint(equalToConstant: 30).isActive = true
            b.heightAnchor.constraint(equalToConstant: 28).isActive = true
        }

        let copy = PointerButton(title: "Copy", image: NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: nil)!,
                            target: self, action: #selector(copyTapped))
        copy.toolTip = "Copy to clipboard (⌘C)"
        let save = PointerButton(title: "Save", image: NSImage(systemSymbolName: "square.and.arrow.down", accessibilityDescription: nil)!,
                            target: self, action: #selector(saveTapped))
        save.toolTip = "Save to folder (⌘S)"
        Glass.style(copy)
        Glass.style(save, prominent: true)
        for b in [copy, save] {
            b.imagePosition = .imageLeading
            b.controlSize = .large
        }

        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        let stack = NSStackView(views: [Glass.group([deleteButton, undoButton, redoButton], spacing: 2), spacer, copy, save])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
        addSubview(stack)
        Glass.pin(stack, to: self)
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func deleteTapped() { onDelete?() }
    @objc private func undoTapped() { onUndo?() }
    @objc private func redoTapped() { onRedo?() }
    @objc private func copyTapped() { onCopy?() }
    @objc private func saveTapped() { onSave?() }
}
