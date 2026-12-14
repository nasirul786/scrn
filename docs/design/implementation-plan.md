# SCRN Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A menu-bar-only macOS screenshot app (area / full screen / window) with global hotkeys, a post-capture Save/Copy/Edit preview, a simple annotation editor, and settings.

**Architecture:** A Swift package with two targets. `SCRNCore` is pure, unit-tested logic: file naming, settings, hotkey model, geometry, annotation shapes and the renderer that flattens shapes onto an image. `SCRN` is the AppKit executable: the status item, Carbon global hotkeys, ScreenCaptureKit capture, overlays, preview panel, editor and SwiftUI settings. `scripts/build-app.sh` wraps the release binary into an ad-hoc-signed `SCRN.app`.

**Tech Stack:** Swift 6.4 (Command Line Tools, no Xcode), SwiftPM, AppKit, SwiftUI (settings only), ScreenCaptureKit, Carbon `RegisterEventHotKey`, `SMAppService`, Swift Testing.

**Spec:** `docs/design/design.md`

## Global Constraints

- macOS 14+ deployment target (`.macOS(.v14)`); app is `LSUIElement` (no Dock icon).
- Bundle id `com.scrn.app`, app name `SCRN`.
- Default hotkeys: Area ⇧⌘2, Full Screen ⇧⌘1, Window ⇧⌘6. Never default to ⇧⌘3/4/5.
- Filename format: `SCRN yyyy-MM-dd 'at' HH.mm.ss.<ext>`; default folder: Desktop; default format PNG.
- After-capture actions: `showPreview` (default), `save`, `copy`, `edit`.
- Editor tools: Brush, Arrow, Box, Circle, Line. Editor keys: ⌘C copy, ⌘S save, ⌘Z undo, ⇧⌘Z redo, Esc close.
- The project is not a git repo, and committing is the user's call, so this plan has no commit steps.

## Review Focus

1. **Click without dragging in area mode.** Expected: treated as cancel, not a 0×0 image. Test: `normalizedRect` returns nil under 4 pt (Task 3).
2. **Two captures in the same second.** Expected: second file gets ` (2)`, nothing is overwritten. Test: `uniqueURL` (Task 2).
3. **Save folder deleted or unwritable** (e.g. an unplugged drive). Expected: falls back to Desktop and says so. Test: `resolveSaveDirectory` (Task 2).
4. **Screen Recording permission denied.** Expected: an alert with an "Open System Settings" button, not a blank or black image. Manual check (Task 4).
5. **Retina / multiple displays.** Expected: capture at the display's native pixel scale, and annotations land where they were drawn. Test: renderer scales shape coordinates by image/point ratio (Task 3); manual check on the built-in display (Task 8).

---

### Task 1: Package scaffold, bundle script, empty status item

**Files:**
- Create: `Package.swift`, `Sources/SCRN/main.swift`, `Sources/SCRN/AppDelegate.swift`, `Sources/SCRN/StatusMenu.swift`, `Sources/SCRNCore/SCRNCore.swift`, `Tests/SCRNCoreTests/SmokeTests.swift`, `scripts/build-app.sh`, `Resources/Info.plist`, `.gitignore`

**Interfaces:**
- Produces: `StatusMenu(target: AppDelegate)` building an `NSStatusItem` with SF Symbol `camera.viewfinder`, and a `Quit SCRN` item (⌘Q).

- [ ] **Step 1:** `Package.swift` with library `SCRNCore`, executable `SCRN` (depends on `SCRNCore`), test target `SCRNCoreTests`.
- [ ] **Step 2:** `Info.plist`: `LSUIElement=true`, `CFBundleIdentifier=com.scrn.app`, `CFBundleName=SCRN`, `LSMinimumSystemVersion=14.0`, `CFBundleShortVersionString=1.0`.
- [ ] **Step 3:** `build-app.sh`: `swift build -c release`, assemble `build/SCRN.app/Contents/{MacOS,Resources,Info.plist}`, `codesign --force --deep -s - build/SCRN.app`.
- [ ] **Step 4:** Run `swift test` → expect PASS; run `scripts/build-app.sh && open build/SCRN.app` → expect the icon in the menu bar and no Dock icon.

### Task 2: Core — file naming, saving, settings, hotkey model

**Files:**
- Create: `Sources/SCRNCore/FileNaming.swift`, `Sources/SCRNCore/Settings.swift`, `Sources/SCRNCore/Hotkey.swift`
- Test: `Tests/SCRNCoreTests/FileNamingTests.swift`, `SettingsTests.swift`, `HotkeyTests.swift`

**Interfaces:**
- Produces:
  - `enum ImageFormat: String, CaseIterable { case png, jpg }` with `var fileExtension: String`
  - `enum AfterCaptureAction: String, CaseIterable { case showPreview, save, copy, edit }`
  - `enum CaptureMode: String, CaseIterable { case area, fullScreen, window }`
  - `func screenshotBaseName(for date: Date, calendar: Calendar = .current) -> String`
  - `func uniqueURL(in dir: URL, baseName: String, ext: String, fileManager: FileManager = .default) -> URL`
  - `func resolveSaveDirectory(preferred: URL?, fallback: URL, fileManager: FileManager = .default) -> (url: URL, usedFallback: Bool)`
  - `struct Hotkey: Codable, Equatable { var keyCode: UInt32; var modifiers: ModifierSet }` with `var displayString: String` and `var carbonModifiers: UInt32`; `struct ModifierSet: OptionSet, Codable` (`command, shift, option, control`)
  - `final class AppSettings` (UserDefaults-backed, `init(defaults: UserDefaults)`) with `saveDirectory: URL?`, `format: ImageFormat`, `afterCapture: AfterCaptureAction`, `playSound: Bool`, `hotkey(for: CaptureMode) -> Hotkey`, `setHotkey(_:for:)`, `static let defaultHotkeys: [CaptureMode: Hotkey]`

- [ ] **Step 1: Write failing tests:**
  - `screenshotBaseName` for 2026-12-14 10:32:05 → `"SCRN 2026-12-14 at 10.32.05"`
  - `uniqueURL` in a temp dir already holding `X.png` → `X (2).png`; holding both → `X (3).png`
  - `resolveSaveDirectory(preferred: nonexistent, fallback: tmp)` → `(tmp, true)`; existing writable dir → `(dir, false)`; nil → fallback, true
  - `Hotkey(keyCode: 19 /* kVK_ANSI_2 */, modifiers: [.shift, .command]).displayString == "⇧⌘2"` (order ⌃⌥⇧⌘)
  - `AppSettings` on a fresh suite: format `.png`, afterCapture `.showPreview`, area hotkey ⇧⌘2, fullScreen ⇧⌘1 (keyCode 18), window ⇧⌘6 (keyCode 22); a set value round-trips through a second `AppSettings` on the same suite.
- [ ] **Step 2:** `swift test` → FAIL (symbols missing).
- [ ] **Step 3:** Implement. The `uniqueURL` suffix is ` (n)` starting at 2. Writability check uses `fileManager.isWritableFile(atPath:)` plus `fileExists(isDirectory:)`.
- [ ] **Step 4:** `swift test` → PASS.

### Task 3: Core — geometry, annotation model, renderer

**Files:**
- Create: `Sources/SCRNCore/Geometry.swift`, `Sources/SCRNCore/Annotation.swift`, `Sources/SCRNCore/Renderer.swift`
- Test: `Tests/SCRNCoreTests/GeometryTests.swift`, `RendererTests.swift`

**Interfaces:**
- Produces:
  - `func normalizedRect(from a: CGPoint, to b: CGPoint, minSize: CGFloat = 4) -> CGRect?`
  - `func arrowHeadPoints(from start: CGPoint, to end: CGPoint, length: CGFloat, angle: CGFloat = .pi / 7) -> (CGPoint, CGPoint)`
  - `struct RGBA: Codable, Equatable { r, g, b, a: CGFloat }` with `var cgColor: CGColor`
  - `struct ShapeStyle: Equatable { var stroke: RGBA; var lineWidth: CGFloat; var fill: RGBA? }`
  - `enum Tool: CaseIterable { case brush, arrow, box, circle, line }`
  - `enum AnnotationShape: Equatable { case brush([CGPoint]), arrow(CGPoint, CGPoint), box(CGRect), circle(CGRect), line(CGPoint, CGPoint) }`
  - `struct Annotation: Equatable { var shape: AnnotationShape; var style: ShapeStyle }`
  - `func draw(_ annotation: Annotation, in ctx: CGContext)` (point space)
  - `func renderAnnotated(image: CGImage, pointSize: CGSize, annotations: [Annotation]) -> CGImage?` draws the image at pixel size and scales the context by `image.width / pointSize.width` before drawing shapes. Shapes use a top-left origin, so the context is flipped.
  - `func encode(_ image: CGImage, as format: ImageFormat, jpegQuality: CGFloat = 0.9) -> Data?`

- [ ] **Step 1: Write failing tests:**
  - `normalizedRect((10,10),(12,30))` → nil; `((50,40),(10,0))` → `CGRect(x:10,y:0,width:40,height:40)`
  - `arrowHeadPoints` for a horizontal arrow (0,0)→(100,0), length 10: both points have x < 100 and y values are symmetric about 0
  - Render a 200×100 px white image at pointSize 100×50 with a red filled box at (10,10,20,20). The pixel at (40,40) (point 20,20 × 2) is red; pixel (150,80) stays white.
  - `encode(.png)` starts with bytes `89 50 4E 47`; `encode(.jpg)` starts with `FF D8`.
- [ ] **Step 2:** `swift test` → FAIL.
- [ ] **Step 3:** Implement. The brush uses a quad-smoothed `CGPath` with round caps and joins. The arrow is a line plus a filled triangle head sized `max(10, lineWidth * 4)`. Fill applies to box and circle only.
- [ ] **Step 4:** `swift test` → PASS.

### Task 4: Capture, overlays, global hotkeys, menu wiring

**Files:**
- Create: `Sources/SCRN/CaptureService.swift`, `Sources/SCRN/SelectionOverlay.swift`, `Sources/SCRN/HotkeyManager.swift`, `Sources/SCRN/Permissions.swift`
- Modify: `Sources/SCRN/StatusMenu.swift`, `Sources/SCRN/AppDelegate.swift`

**Interfaces:**
- Consumes: `CaptureMode`, `Hotkey`, `AppSettings`, `normalizedRect` (Tasks 2–3).
- Produces:
  - `struct Capture { let image: CGImage; let pointSize: CGSize }`
  - `@MainActor final class CaptureService { func capture(_ mode: CaptureMode) async -> Capture? }` (nil on cancel or failure)
  - `@MainActor final class HotkeyManager { var onTrigger: (CaptureMode) -> Void; func register(_ hotkeys: [CaptureMode: Hotkey]) -> [CaptureMode: Bool] }` (`false` = registration failed or conflict)
  - `enum Permissions { static func ensureScreenRecording() -> Bool }` (uses `CGPreflightScreenCaptureAccess` / `CGRequestScreenCaptureAccess`; on denial, shows an alert that opens `x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture`)

- [ ] **Step 1:** Full screen: `SCShareableContent` → display under the mouse → `SCScreenshotManager.captureImage` with `width/height = frame × backingScaleFactor`, excluding SCRN's own windows.
- [ ] **Step 2:** Area: a borderless `.screenSaver`-level window per screen with a dimmed overlay, crosshair cursor, clear cut-out of the selection, and a `W × H` px label. Esc cancels. On mouse-up, `normalizedRect` nil → cancel; otherwise capture that display and crop to the rect (pixel-scaled). The selection is clamped to the screen where the drag started.
- [ ] **Step 3:** Window: the same overlay highlights the `SCWindow` under the cursor (layer 0, on screen, not ours). A click captures it via `SCContentFilter(desktopIndependentWindow:)`.
- [ ] **Step 4:** Menu items show each mode with its current hotkey as `keyEquivalent`. `HotkeyManager` uses `RegisterEventHotKey` with a single `InstallEventHandler`.
- [ ] **Step 5: Manual check.** Build the app. ⇧⌘2 shows the overlay; a click without dragging cancels; a drag captures. The first run asks for Screen Recording permission; denying it shows the alert.

### Task 5: Output and post-capture preview

**Files:**
- Create: `Sources/SCRN/Output.swift`, `Sources/SCRN/PreviewPanel.swift`
- Modify: `Sources/SCRN/AppDelegate.swift`

**Interfaces:**
- Consumes: `encode`, `uniqueURL`, `resolveSaveDirectory`, `screenshotBaseName`, `AppSettings`, `Capture`.
- Produces:
  - `@MainActor enum Output { static func save(_ image: CGImage, settings: AppSettings) -> URL?; static func copy(_ image: CGImage) }`. `save` shows a brief toast "Saved to Desktop (folder unavailable)" when it had to fall back. It plays the `Grab`-style shutter sound if `playSound` is on.
  - `@MainActor final class PreviewPanel { static func show(_ capture: Capture, onSave: @escaping () -> Void, onCopy: @escaping () -> Void, onEdit: @escaping () -> Void) }`. This is a non-activating `NSPanel` at the bottom-right of the active screen: a thumbnail plus Save / Copy / Edit buttons and a close ×. It auto-dismisses after 6 s, and hovering pauses the timer.
  - `AppDelegate.handle(_ capture: Capture)` routes on `settings.afterCapture`.

- [ ] **Step 1:** Implement, then build the app.
- [ ] **Step 2: Manual check.** Capture → preview appears → Save writes `SCRN … .png` to Desktop; Copy puts the image on the pasteboard (paste into Preview with ⌘N); two saves in the same second give ` (2)`.

### Task 6: Editor

**Files:**
- Create: `Sources/SCRN/Editor/EditorWindowController.swift`, `Sources/SCRN/Editor/CanvasView.swift`, `Sources/SCRN/Editor/EditorToolbar.swift`

**Interfaces:**
- Consumes: `Annotation`, `AnnotationShape`, `ShapeStyle`, `Tool`, `draw(_:in:)`, `renderAnnotated`, `Output`.
- Produces: `@MainActor final class EditorWindowController: NSWindowController { init(capture: Capture, settings: AppSettings) }`. Multiple editors can be open at once, and the app keeps strong refs until each closes.

- [ ] **Step 1:** `CanvasView` (flipped NSView) draws the image scaled to fit, then committed annotations, then the in-progress one. It converts mouse points to image-point space. Holding Shift constrains box/circle to square/round and line/arrow to 45°.
- [ ] **Step 2:** Toolbar along the top:
  - Tool segmented control with SF Symbols (`scribble`, `arrow.up.right`, `rectangle`, `circle`, `line.diagonal`)
  - Stroke colour well plus 6 preset swatches (red, orange, yellow, green, blue, black)
  - Border width slider 1–20 (default 4)
  - Fill checkbox plus fill colour well
  - Undo / Redo
  - **Copy** and **Save** buttons on the right
- [ ] **Step 3:** Undo/redo go through `NSUndoManager` on the annotations array. Copy and Save flatten through `renderAnnotated` at full pixel resolution. Esc closes the editor, asking first if there are unsaved annotations.
- [ ] **Step 4: Manual check.** Draw each tool and change the colour, width and fill. ⌘Z undoes. ⌘C, then paste into Preview, shows the annotations at full resolution in the right place. ⌘S saves to the folder.

### Task 7: Settings window

**Files:**
- Create: `Sources/SCRN/Settings/SettingsWindow.swift`, `Sources/SCRN/Settings/ShortcutRecorder.swift`, `Sources/SCRN/LaunchAtLogin.swift`

**Interfaces:**
- Consumes: `AppSettings`, `HotkeyManager.register`, `Hotkey`.
- Produces: `SettingsWindow.show(settings:hotkeys:)`. It is a SwiftUI `Form` in an `NSWindow`, opened from the menu with ⌘,. `LaunchAtLogin.isEnabled { get set }` via `SMAppService.mainApp`.

- [ ] **Step 1:** Settings sections:
  - **General:** save folder (path plus "Choose…" `NSOpenPanel` plus "Show in Finder"), format PNG/JPG, after-capture picker, play sound, launch at login.
  - **Shortcuts:** a recorder field per mode. Click it, press a combo that includes ⌘, ⌃ or ⌥, and it saves and re-registers. Esc cancels. If registration fails, it shows a red "In use by another app" message. ⇧⌘3/4/5 are rejected with "Reserved by macOS". There's also a "Reset to defaults" button.
- [ ] **Step 2: Manual check.** Change the area shortcut to ⌥⌘A; it triggers, and the menu updates. Pick a new folder; the next save goes there. JPG saves a `.jpg`.

### Task 8: End-to-end verification

- [ ] **Step 1:** `swift test` → all pass.
- [ ] **Step 2:** `scripts/build-app.sh` → `build/SCRN.app` signed (`codesign -dv build/SCRN.app` exits 0).
- [ ] **Step 3:** Launch and run every flow in Tasks 4–7, plus Review Focus items 4–5, on the real machine. Use computer use to drive the app where possible, and report anything that needs the user's hand (the permission prompt).
- [ ] **Step 4:** Write `README.md`: build/run, shortcuts, permission note, and how to copy to `/Applications`.
