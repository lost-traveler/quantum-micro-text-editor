# quantum micro text editor

A minimalist, native macOS plain-text editor built in Swift and AppKit for Apple Silicon (`arm64`) with zero third-party dependencies.

> **Note:** This is a personal project built to cover my own day-to-day writing needs. I'm sharing it openly in case anyone else finds its simplicity useful.

![quantum icon](Resources/AppIcon_preview.png)

## Features

- **Single linked plain-text file (UTF-8):** On first launch, choose or create a file using the standard macOS save panel. Every time you reopen `quantum`, it opens that same file directly—no tabs, no multiple windows, and no new-document clutter.
- **Simple automatic saving:** Changes are saved atomically every **5 seconds** only when the text has been modified, plus immediately on losing focus or quitting.
- **Borderless native window:** One clean window with no title bar, no toolbar, no status bar, no line numbers, and hidden traffic-light buttons. Built on a native `.titled` + `.fullSizeContentView` window so it respects system behaviors including `NSConvolutionOverride1` (custom corner radius) and `NSWindowShouldDragOnGesture`.
- **Easy window dragging:** Move the window by dragging directly from any of its **10 pt outer margins**, by holding **`⌥ Option`** while dragging, or with macOS's native **`Ctrl + ⌘ + drag`** gesture when `NSWindowShouldDragOnGesture` is enabled.
- **Customizable colors and typography:** Edit the color palette, inner padding, optional corner radius override, and autosave interval from a single JSON file. Change the font anytime via the native macOS Font Panel (**`⌘T`** or right-click → **Fonts… / Tipografía…**); your font choice persists across restarts.
- **Plain-text focused:** Rich text and intrusive automatic substitutions (smart quotes, dashes, auto-correction, link detection) are disabled.
- **System-aware & lightweight:** Appears in the Dock and `⌘Tab` switcher with a custom 16-bit pixel art Parker Jotter icon (monochrome shades of `#ad795a` on `#000000`). Interface labels automatically follow macOS language settings (English and Spanish).

## Configuration

A single configuration file is created automatically on first launch at:

```text
~/Library/Application Support/quantum/config.json
```

Default color palette:

| Setting | Default |
| --- | --- |
| `background` | `#000000` |
| `foreground` | `#ad795a` |
| `cursor` | `#81aa98` (blinking terminal-style block cursor) |
| `selection` | `#7495bd` (`selectionAlpha`: `0.30`) |
| `border` | `#181818` |
| `dimmed` | `#81aa98` |
| `code` | `#7495bd` |
| `codeBackground` | `#000000` |

Other options in `config.json`:

- `padding`: `10.0` (inner margin in points on all four sides)
- `cornerRadius`: `null` (automatically follows `NSConvolutionOverride1` or the installed macOS standard window radius)
- `autosaveInterval`: `5.0` (seconds between atomic autosave checks)
- `fontName` / `fontSize`: updated automatically when you pick a font in `NSFontPanel`

## Keyboard Shortcuts & Context Menu

Right-clicking inside the editor exposes Undo, Redo, Cut, Copy, Paste, Delete, Select All, **Fonts…**, **Reset Linked File…**, **Open config.json…**, and **Quit quantum**. Standard shortcuts work throughout:

- `⌘Z` / `⌘⇧Z` — Undo / Redo
- `⌘X` / `⌘C` / `⌘V` / `⌘A` — Cut / Copy / Paste / Select All
- `⌘T` — Open the macOS Font Panel (family, style, and size only)
- `⌘Q` — Save pending changes and quit

From the right-click context menu you can also manage the app without using Terminal:

- **Reset Linked File…** — Saves any pending changes, clears the current linked file reference, and opens the macOS save panel to choose or create a new permanent plain-text file (canceling keeps the current file).
- **Open config.json…** — Opens `~/Library/Application Support/quantum/config.json` in your system's default plain-text editor so you can tweak colors, padding, corner radius, or autosave interval directly.

## Build from Source

Requires macOS on Apple Silicon with Command Line Tools (`swiftc`, `python3`, `codesign`).

```bash
bash scripts/build.sh
```

The build script:
1. Generates `Resources/AppIcon.icns` in pure Python (no external packages) using nearest-neighbor scaling from 16 px to 1024 px.
2. Compiles a native `arm64` binary with `-O`.
3. Assembles `quantum.app` with `Info.plist`, `AppIcon.icns`, and localized `.lproj` strings.
4. Strips extended attributes and applies an ad-hoc code signature.

## License

MIT — see [LICENSE](LICENSE).
