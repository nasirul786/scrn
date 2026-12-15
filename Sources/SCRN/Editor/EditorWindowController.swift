import AppKit
import SCRNCore

/// The annotation editor: toolbar on top, canvas below. ⌘C copies, ⌘S saves, ⌘Z / ⇧⌘Z undo/redo, Esc closes.
@MainActor
final class EditorWindowController: NSWindowController, NSWindowDelegate {
    var onClose: (() -> Void)?

    private let capture: Capture
    private let settings: AppSettings
    let canvas: CanvasView
    let toolbar: EditorToolbar
    let actionBar = EditorActionBar()
    /// The tool and style for the next drawing. Saved, so the next screenshot starts with them.
    private var preferences: EditorPreferences {
        didSet {
            settings.editorPreferences = preferences
            canvas.tool = preferences.tool
            canvas.style = preferences.style
        }
    }
    private let undo = UndoManager()
    private var dirty = false

    init(capture: Capture, settings: AppSettings) {
        self.capture = capture
        self.settings = settings
        canvas = CanvasView(image: capture.nsImage, pointSize: capture.pointSize)
        toolbar = EditorToolbar()
        preferences = settings.editorPreferences
        undo.groupsByEvent = false // the canvas makes one undo step per edit

        let visible = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        let toolbarHeight: CGFloat = 52, actionBarHeight: CGFloat = 60
        let minWidth = toolbar.fittingSize.width.rounded(.up) + 28
        let w = max(min(capture.pointSize.width + 40, visible.width * 0.9), minWidth)
        // The content runs under the title bar, so leave room for it.
        let titlebarHeight = NSWindow.frameRect(forContentRect: .zero, styleMask: [.titled]).height
        let h = min(max(capture.pointSize.height + 40 + toolbarHeight + actionBarHeight + titlebarHeight, 480), visible.height * 0.9)
        let window = EditorWindow(contentRect: CGRect(x: 0, y: 0, width: w, height: h),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
        window.title = "SCRN Editor"
        Glass.makeSeeThrough(window)
        window.minSize = CGSize(width: minWidth, height: 360)
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)

        window.delegate = self
        window.editor = self

        let content = Glass.backdrop()
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        canvas.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(toolbar)
        content.addSubview(canvas)
        actionBar.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(actionBar)
        NSLayoutConstraint.activate([
            toolbar.topAnchor.constraint(equalTo: content.topAnchor, constant: titlebarHeight),
            toolbar.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            toolbar.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            toolbar.heightAnchor.constraint(equalToConstant: toolbarHeight),
            canvas.topAnchor.constraint(equalTo: toolbar.bottomAnchor),
            canvas.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            canvas.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            canvas.bottomAnchor.constraint(equalTo: actionBar.topAnchor),
            actionBar.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            actionBar.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            actionBar.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            actionBar.heightAnchor.constraint(equalToConstant: actionBarHeight),
        ])
        window.contentView = content

        canvas.undo = undo
        canvas.onChange = { [weak self] in self?.dirty = true; self?.refreshUndoButtons(); self?.refreshToolbar() }
        canvas.onSelectionChange = { [weak self] in self?.refreshToolbar() }
        toolbar.onToolChange = { [weak self] in
            self?.canvas.deselect()
            self?.preferences.tool = $0
            self?.refreshToolbar()
        }
        toolbar.onStyleChange = { [weak self] in
            // Turning a selected shape's fill off keeps its colour for turning it back on.
            if $0 == .fill(nil), let fill = self?.canvas.selectedAnnotation?.style.fill { self?.preferences.fillColor = fill }
            self?.preferences.apply($0)
            self?.canvas.restyleSelection($0)
            self?.refreshToolbar()
        }
        actionBar.onDelete = { [weak self] in self?.canvas.deleteSelection() }
        actionBar.onUndo = { [weak self] in self?.performUndo() }
        actionBar.onRedo = { [weak self] in self?.performRedo() }
        actionBar.onCopy = { [weak self] in self?.copyImage() }
        actionBar.onSave = { [weak self] in self?.saveImage() }
        canvas.tool = preferences.tool
        canvas.style = preferences.style
        toolbar.select(preferences.tool)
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
        guard !canvas.isDragging else { return }
        if undo.canUndo { undo.undo() }
        refreshUndoButtons()
    }

    func performRedo() {
        guard !canvas.isDragging else { return }
        if undo.canRedo { undo.redo() }
        refreshUndoButtons()
    }

    func selectTool(_ tool: Tool) { toolbar.select(tool) }

    func deleteSelection() { canvas.deleteSelection() }

    /// Esc: first drops the selection, then closes the editor.
    func escape() {
        if canvas.selectedIndex != nil { canvas.deselect() } else { window?.performClose(nil) }
    }

    /// Shows the selected annotation's style, or the style for the next drawing.
    private func refreshToolbar() {
        var style = preferences.style
        var isFillable = preferences.tool == .box || preferences.tool == .circle
        if let selected = canvas.selectedAnnotation {
            isFillable = selected.isFillable
            style.stroke = selected.style.stroke
            style.lineWidth = selected.style.lineWidth
            if isFillable { style.fill = selected.style.fill }
        }
        toolbar.show(style: style, fillColor: preferences.fillColor, isFillable: isFillable)
        actionBar.deleteButton.isEnabled = canvas.selectedIndex != nil
    }

    private func refreshUndoButtons() {
        actionBar.undoButton.isEnabled = undo.canUndo
        actionBar.redoButton.isEnabled = undo.canRedo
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
        if event.keyCode == 53 { editor?.escape(); return } // Esc
        if event.keyCode == 51 || event.keyCode == 117 { editor?.deleteSelection(); return } // ⌫ and forward delete
        let flags = event.modifierFlags.intersection([.command, .control, .option])
        if flags.isEmpty, let editor, let key = event.charactersIgnoringModifiers?.lowercased() {
            let map: [String: Tool] = ["b": .brush, "p": .brush, "a": .arrow, "r": .box, "o": .circle, "l": .line]
            if let tool = map[key] { editor.selectTool(tool); return }
        }
        super.keyDown(with: event)
    }

    override func cancelOperation(_ sender: Any?) { editor?.escape() }
}
