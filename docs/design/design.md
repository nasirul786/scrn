# SCRN — design (approved 2026-12-14)

## Intent
A faster, simpler replacement for macOS's built-in screenshot flow: a menu-bar-only app where capturing and marking up is one step away.

## Goals
- Menu bar icon (no Dock icon) with: Capture Area (⇧⌘2), Capture Full Screen (⇧⌘1), Capture Window (⇧⌘6), Settings…, Quit.
- Global hotkeys, rebindable in Settings.
- Area capture: dimmed overlay, drag a rectangle, live pixel size, Esc cancels.
- After capture: floating preview bottom-right with Save / Copy / Edit, auto-dismiss after a few seconds. Setting: show preview / always save / always copy / always open editor.
- Editor: Brush, Arrow, Box, Circle, Line; stroke colour, border width, fill on/off + fill colour; Undo (⌘Z), Copy (⌘C), Save (⌘S), Esc closes. Buttons for Copy and Save too.
- Settings: save folder (default Desktop), PNG/JPG, after-capture action, shortcuts, launch at login, sound on/off.
- Filenames: `SCRN 2026-12-14 at 10.32.05.png`.

## Non-goals
Screen recording, OCR, cloud upload, text tool / blur (not asked for).

## Constraints
- No Xcode installed: build with Swift Package Manager + a script that wraps the binary into `SCRN.app`.
- ⇧⌘3/4/5 belong to macOS; avoid them as defaults.
- Screen Recording permission required; unsigned (ad-hoc) builds may re-prompt after rebuilds.

## Approaches
1. **Native Swift (AppKit + SwiftUI settings), SwiftPM-built** — chosen. Real menu bar app, Carbon `RegisterEventHotKey` for global shortcuts (no Accessibility permission needed), ScreenCaptureKit for capture.
2. Wrap the `screencapture` CLI — simpler capture, but its own interactive UI can't show our overlay or flow, and rebinding/feel is limited.
3. Electron/web — heavy for a menu bar utility, worse capture APIs.

## Builder's calls
- Capture via `SCScreenshotManager` (ScreenCaptureKit), per display; area overlay spans all screens.
- Window capture: hover-highlight windows on the overlay, click to capture.
- Editor keeps a list of vector shapes over the base image and flattens on export.
