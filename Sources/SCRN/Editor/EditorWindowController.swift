import AppKit
import SCRNCore

/// The annotation editor: toolbar on top, canvas below. ⌘C copies, ⌘S saves, ⌘Z / ⇧⌘Z undo/redo, Esc closes.
@MainActor
final class EditorWindowController: NSWindowController, NSWindowDelegate {
    var onClose: (() -> Void)?

    private let capture: Capture
    private let settings: AppSettings
    private let canvas: CanvasView
    private let toolbar: EditorToolbar
    private let undo = UndoManager()
    private var dirty = false

    init(capture: Capture, settings: AppSettings) {
        self.capture = capture
        self.settings = settings
        canvas = CanvasView(image: capture.nsImage, pointSize: capture.pointSize)
        toolbar = EditorToolbar()

        let visible = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        let toolbarHeight: CGFloat = 52
        let w = min(max(capture.pointSize.width + 40, 760), visible.width * 0.9)
        let h = min(max(capture.pointSize.height + 40 + toolbarHeight, 480), visible.height * 0.9)
        let window = EditorWindow(contentRect: CGRect(x: 0, y: 0, width: w, height: h),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
        window.title = "SCRN Editor"
        window.minSize = CGSize(width: 760, height: 360)
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)

        window.delegate = self
        window.editor = self

        let content = NSView()
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        canvas.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(toolbar)
        content.addSubview(canvas)
        NSLayoutConstraint.activate([
            toolbar.topAnchor.constraint(equalTo: content.topAnchor),
            toolbar.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            toolbar.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            toolbar.heightAnchor.constraint(equalToConstant: toolbarHeight),
            canvas.topAnchor.constraint(equalTo: toolbar.bottomAnchor),
            canvas.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            canvas.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            canvas.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])
        window.contentView = content

        canvas.undo = undo
        canvas.onChange = { [weak self] in self?.dirty = true; self?.refreshUndoButtons() }
        toolbar.onToolChange = { [weak self] in self?.canvas.tool = $0 }
        toolbar.onStyleChange = { [weak self] in self?.canvas.style = $0 }
        toolbar.onUndo = { [weak self] in self?.performUndo() }
        toolbar.onRedo = { [weak self] in self?.performRedo() }
        toolbar.onCopy = { [weak self] in self?.copyImage() }
        toolbar.onSave = { [weak self] in self?.saveImage() }
        canvas.tool = toolbar.tool
        canvas.style = toolbar.style
        refreshUndoButtons()
    }

    required init?(coder: NSCoder) { fatalError() }

    func present() {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(canvas)
    }

    // MARK: Actions

    private func flattened() -> CGImage? {
        renderAnnotated(image: capture.image, pointSize: capture.pointSize, annotations: canvas.annotations)
    }

    /// Copies the annotated image, then closes the editor.
    func copyImage() {
        guard let img = flattened() else { return }
        Output.copy(img, pointSize: capture.pointSize)
        dirty = false
        window?.close()
    }

    /// Saves the annotated image. Closes the editor on success (stays open if saving failed).
    func saveImage(closeAfter: Bool = true) {
        guard let img = flattened() else { return }
        guard Output.save(img, settings: settings) != nil else { return }
        dirty = false
        if closeAfter { window?.close() }
    }

    func performUndo() {
        if undo.canUndo { undo.undo() }
        refreshUndoButtons()
    }

    func performRedo() {
        if undo.canRedo { undo.redo() }
        refreshUndoButtons()
    }

    func selectTool(_ tool: Tool) { toolbar.select(tool) }

    private func refreshUndoButtons() {
        toolbar.setUndoState(canUndo: undo.canUndo, canRedo: undo.canRedo)
    }

    // MARK: NSWindowDelegate

    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? { undo }

    var hasUnsavedChanges: Bool { dirty && !canvas.annotations.isEmpty }

    func windowShouldClose(_ sender: NSWindow) -> Bool { confirmDiscardOrSave() }

    /// Asks Save / Cancel / Discard if there are unsaved annotations. Returns true if it's OK to close.
    func confirmDiscardOrSave() -> Bool {
        guard hasUnsavedChanges else { return true }
        present()
        let alert = NSAlert()
        alert.messageText = "Close without saving?"
        alert.informativeText = "Your annotations haven't been saved or copied."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Discard")
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            saveImage(closeAfter: false) // the caller is already closing the window
            return !dirty
        case .alertThirdButtonReturn:
            return true
        default:
            return false
        }
    }

    func windowWillClose(_ notification: Notification) {
        onClose?()
    }
}

/// Handles editor keyboard shortcuts directly, since a menu bar app has no main menu to route them.
final class EditorWindow: NSWindow {
    weak var editor: EditorWindowController?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        guard let editor else { return super.performKeyEquivalent(with: event) }
        if flags == .command {
            switch key {
            case "c": editor.copyImage(); return true
            case "s": editor.saveImage(); return true
            case "z": editor.performUndo(); return true
            case "w": performClose(nil); return true
            default: break
            }
        } else if flags == [.command, .shift], key == "z" {
            editor.performRedo(); return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { performClose(nil); return } // Esc
        let flags = event.modifierFlags.intersection([.command, .control, .option])
        if flags.isEmpty, let editor, let key = event.charactersIgnoringModifiers?.lowercased() {
            let map: [String: Tool] = ["b": .brush, "p": .brush, "a": .arrow, "r": .box, "o": .circle, "l": .line]
            if let tool = map[key] { editor.selectTool(tool); return }
        }
        super.keyDown(with: event)
    }

    override func cancelOperation(_ sender: Any?) { performClose(nil) }
}
