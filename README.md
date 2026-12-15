<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="SCRN app icon">
</p>

<h1 align="center">SCRN</h1>

<p align="center">
  <b>A tiny, native screenshot app that lives in your Mac's menu bar.</b><br>
  Capture an area, a window or the whole screen, then save, copy or mark it up in seconds.
</p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-black?logo=apple">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white">
  <img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-blue">
</p>

<p align="center">
  <img src="docs/images/hero.jpg" alt="SCRN over a web article: the menu bar menu, the Liquid Glass editor with an arrow, a highlighted box and a circle, and the floating preview">
</p>

## Features

- **Menu bar only.** No Dock icon and no windows in your way. Click the icon to choose a capture.
- **Three capture modes**, each with a global shortcut you can change:
  - **Area** (⇧⌘2): drag a rectangle. The size is shown in pixels as you drag.
  - **Full screen** (⇧⌘1): the screen your mouse is on.
  - **Window** (⇧⌘6): hover a window and click it. The shadow is left out.
- **Floating preview** after every shot, with **Save**, **Copy** and **Edit**. Leave it alone and the shot is saved.
- **A simple editor**: free brush, arrow, box, circle and line, with any colour, line width and an optional see-through fill. Click a drawing to move, resize, rotate, restyle or delete it. It has undo and redo, **⌘C** to copy and **⌘S** to save, and it remembers the tool and style you used last.
- **Retina-sharp.** Images are captured at full pixel resolution.
- **Your choice of output**: PNG or JPG, any save folder, and what happens after a capture (preview, save, copy or open the editor).
- **Liquid Glass** on macOS 26 and later, with a frosted look on macOS 14 and 15.
- **Native and light.** It's written in Swift with AppKit and ScreenCaptureKit, and has no dependencies.

## Screenshots

### Capture an area

Drag anywhere on the screen. The selection shows its size in real pixels. Esc, a right-click or a click without dragging cancels.

<img src="docs/images/area-selection.jpg" alt="Dragging out an area: the screen is dimmed except the selection, with a 1580 × 1060 size label">

### Mark it up

Brush, arrow, box, circle and line. Pick a colour from the swatches or any colour from the colour well. Set the line width, and fill boxes and circles if you like. Hold **Shift** for squares, perfect circles and 45° lines.

Click a drawing to select it, then drag it to move it, drag a handle to resize it, drag the round arrow to rotate it (hold **Shift** for 15° steps), or change its colour, width, fill and fill opacity in the toolbar. Hold **Option** to draw on top of a drawing instead of moving it.

<img src="docs/images/editor.jpg" alt="The SCRN editor with a red arrow, a blue circle, an orange underline and a selected box with a see-through yellow fill on a screenshot of an article">

### Menu and quick preview

| Menu bar | After a capture |
|:---:|:---:|
| <img src="docs/images/menu.jpg" alt="SCRN's menu: Capture Area, Capture Full Screen, Capture Window, Open Image in Editor, Show Screenshots Folder, Settings, Quit" width="420"> | <img src="docs/images/preview.jpg" alt="The floating preview with Save, Copy and Edit buttons" width="380"> |

### Settings

<img src="docs/images/settings.jpg" alt="SCRN Settings: save folder, PNG or JPG, after-capture action, shutter sound, shortcuts and launch at login" width="560">

## Install

### Download

1. Get the **.dmg** file from the [latest release](https://github.com/nasirul786/scrn/releases/latest), open it, and drag **SCRN** onto **Applications**.
2. Open SCRN. macOS blocks it the first time, because the app isn't notarized by Apple. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.

You can also skip step 2's warning by running this before you open it:

```bash
xattr -dr com.apple.quarantine /Applications/SCRN.app
```

The download is for Macs with Apple silicon. On an Intel Mac, build it from source.

### Build from source

It takes about a minute and needs only the free **Xcode Command Line Tools** (version 26 or later); the full Xcode app isn't needed.

```bash
xcode-select --install
```

```bash
git clone https://github.com/nasirul786/scrn.git
```

```bash
cd scrn && scripts/build-app.sh --install
```

```bash
open ~/Applications/SCRN.app
```

`--install` builds `build/SCRN.app`, copies it to `~/Applications` and replaces any copy that is running. To have SCRN start with your Mac, turn on **Launch SCRN at login** in Settings.

### Screen Recording permission

The first capture asks for **Screen Recording** permission. Turn SCRN on in **System Settings → Privacy & Security → Screen & System Audio Recording**, then quit SCRN and open it again.

<details>
<summary><b>SCRN is switched on but still says it needs permission</b></summary>

This can happen after replacing the app. Reset the permission, open SCRN and allow it again:

```bash
tccutil reset ScreenCapture com.scrn.app
```

Builds from `scripts/build-app.sh` are signed with the designated requirement `identifier "com.scrn.app"`, so later rebuilds keep the permission.

</details>

## Usage

| Action | Shortcut |
|---|---|
| Capture area | ⇧⌘2 |
| Capture full screen | ⇧⌘1 |
| Capture window | ⇧⌘6 |
| Open an image in the editor | ⌘O (menu open) |
| Settings | ⌘, (menu open) |

The capture shortcuts work from any app. To change one, click it in **Settings → Shortcuts** and press the new keys. SCRN refuses shortcuts that would break common editing keys such as ⌘C or ⌘S, and shortcuts macOS already uses.

> [!TIP]
> The defaults ⇧⌘1 and ⇧⌘2 aren't used by macOS. ⇧⌘3, ⇧⌘4 and ⇧⌘5 stay with the built-in screenshot tool.

### Editor keys

| Key | Action |
|---|---|
| ⌘C | Copy the marked-up image and close |
| ⌘S | Save to your folder and close |
| ⌘Z / ⇧⌘Z | Undo / redo |
| B / A / R / O / L | Brush / arrow / box (rectangle) / circle (oval) / line |
| Shift + drag | Square, perfect circle, or 45° line and arrow |
| Click / drag a drawing | Select / move it (with the brush, click it first) |
| Drag the round arrow | Rotate the selected drawing (Shift for 15° steps) |
| ⌫ | Delete the selected drawing |
| Option + drag | Draw even when starting on another drawing |
| Esc | Deselect, or close if nothing is selected |
| ⌘W | Close (asks first if there are unsaved changes) |

Files are named like `SCRN 2026-12-14 at 10.32.05.png`. If the chosen folder is missing, SCRN saves to the Desktop. If it can't save at all, it copies the image to the clipboard so the shot isn't lost.

## Development

```bash
scripts/check.sh test
```

```bash
scripts/check.sh build
```

```bash
scripts/build-app.sh --release
```

```bash
scripts/screenshots.sh
```

- `check.sh test` runs the test suite and prints only the errors and the summary. `check.sh build` does the same for a debug build. With full Xcode, plain `swift build` and `swift test` work too.
- `build-app.sh --release` builds the app and packs `build/SCRN-<version>.dmg` and `.zip` for a GitHub release.
- `screenshots.sh` retakes the images in this README: SCRN's real windows over the example web pages in `docs/demo`. It only takes pictures of SCRN's own windows.

### Project layout

```
Sources/
  SCRNCore/        Pure, tested logic: file names, settings, hotkeys, geometry, annotation rendering
  SCRN/            The AppKit app
    Capture/       ScreenCaptureKit capture and the area / window selection overlay
    Editor/        Editor window, canvas and toolbar
    Settings/      SwiftUI settings window
Tests/             Swift Testing suites for the logic and the editor window
Resources/         Info.plist and the app icon
scripts/           Build, test, packaging and screenshot scripts
docs/              README images, the example pages behind them, and the original design notes
```

## Contributing

Issues and pull requests are welcome. Run `scripts/check.sh test` before you open a PR, and keep logic that can be tested in `SCRNCore`.

## License

[MIT](LICENSE)
