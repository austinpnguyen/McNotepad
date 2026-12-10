# McNotepad

Fast, lightweight, open-source **Windows 11 Notepad** for **macOS** (written in Rust) and **iPhone** (native SwiftUI with a left-side tab rail designed to replace Apple Notes).

---

## Features

### macOS App (`macos/McNotepad` + `crates/mcnotepad-ffi`, Native SwiftUI/AppKit + Rust Core)
Combines a **100% native Apple macOS interface** (CoreText `NSTextView`, Liquid Glass / frosted `.bar` materials, SF Symbols, 120Hz ProMotion scrolling, native macOS Top Menu Bar, native `Settings` window & Print sheet) with our compiled **Rust static library (`libmcnotepad_ffi.a`)** powering encoding detection/conversion, regex Find & Replace, and Markdown formatting.

- **Multi-Tab Interface**: Unified macOS titlebar + Windows 11 rounded tabs, `+` new tab, `×` / middle-click close, unsaved indicator dot, `⌘⇧T` reopen recently closed tab, `⌘1`–`⌘9` and `⌃Tab` tab switching.
- **Native macOS Typography**: Loads Apple **SF Pro** for UI chrome and **SF Mono** (+ true Bold/Italic variants, Menlo, New York, or any installed system font) for the editor.
- **Windows 11 Formatting Toolbar & Live Markdown Styling**: `H1/H2/H3`, **Bold (`⌘B`)**, *Italic (`⌘I`)*, Inline Code, Bulleted & Numbered lists, Checklists (`- [ ]` / `- [x]`), Links (`⌘K`), Clear Formatting — right on the menu bar alongside quick Wrap / Theme / Formatting toggles.
- **Two-Way iCloud Drive Sync (Mac ↔ iPhone)**: Automatically syncs plain `.txt` / `.md` notes inside `iCloud Drive/McNotepad/` with live background polling and atomic writes.
- **Session Restore**: Automatically persists open tabs, unsaved scratch buffers, cursor positions, and scroll offsets across launches (configurable in Settings).
- **Full Windows 11 Menus & Shortcuts**:
  - **File**: New Tab (`⌘T`), New Window (`⇧⌘N`), Open (`⌘O`), Recent Files, Save (`⌘S`), Save As (`⇧⌘S`), Save All (`⌥⌘S`), Print (`⌘P`), Close Tab (`⌘W`), Close Window (`⇧⌘W`), Drag & Drop files, classic `.LOG` auto-timestamp.
  - **Edit**: Multi-level Undo (`⌘Z`) & Redo (`⇧⌘Z` / `⌘Y`), Cut/Copy/Paste/Delete, Select All (`⌘A`), Insert Time/Date (`F5`), Search the Web (`⌘E`), Go To Line (`⌘L` / `⌃G`).
  - **Find & Replace**: Floating Windows 11 overlay (`⌘F` / `⌘H`), Match Case (`Aa`), Whole Word (`W`), Regular Expressions (`.*`), Wrap Around, live match counter (`X/Y`), and inline highlighting of all matches.
  - **View**: Zoom In/Out/Reset (`⌘+` / `⌘-` / `⌘0` / `⌘+Scroll`, 10%–500%), Status Bar toggle, Word Wrap toggle (`⌥Z`).
- **Windows 11 Status Bar**: Clickable `Ln X, Col Y` (Go To Line), live character count (and selected character count), Zoom `%`, clickable Line Ending converter (`Unix (LF)`, `Windows (CRLF)`, `Macintosh (CR)`), and clickable Encoding switcher (`UTF-8`, `UTF-8 with BOM`, `UTF-16 LE`, `UTF-16 BE`, `ANSI Windows-1252`).
- **Windows 11 Settings Page (`⌘,`)**: Light / Dark / System theme, system Font Family / Style / Size with live preview, Startup session behavior, Opening files behavior, Word Wrap, Auto-Indent, Tab Width, and Reset to Defaults.
- **Full Vietnamese & Unicode IME Support**: Native macOS preedit & commit handling.

### iPhone App (`ios/McNotepad`, SwiftUI + UIKit)
Designed as a fast, zero-friction replacement for Apple Notes with **tabs permanently accessible on the left side**.

- **Left-Side Tab Rail**: Switch notes in a single tap with three modes — **Compact Rail**, **Expanded List** (with search & previews), and **Focus Mode** (full-screen writing with edge swipe to reveal tabs).
- **One-Handed Thumb Ergonomics**: Prominent `+ New` button, Trash switcher, and Settings gear anchored at the bottom-left for effortless reach on large iPhones.
- **Native 120Hz `UITextView` Editor**: Instant auto-save, native Vietnamese Telex/VNI keyboard, custom keyboard formatting toolbar (**Bold**, *Italic*, Heading `H`, Checklist `- [ ]`, Bullet `- `, Timestamp `F5`, Undo, Redo, Find), auto-continue checklists on Return.
- **Two-Way iCloud Drive Sync**: Tap **Settings → iCloud Drive Sync → Connect iCloud Drive/McNotepad** once to sync notes seamlessly with macOS McNotepad (works on both free and paid Apple Developer accounts via security-scoped folder bookmarks and `NSFileCoordinator`).
- **Windows 11 Notepad Toolkit on Mobile**: Floating Find & Replace (`Aa`, `W`, `.*`) with live highlights, Go To Line, Zoom, Word Wrap toggle, clickable Status Bar (`Ln/Col`, chars/words, `LF`/`CRLF`, `UTF-8`/`UTF-16`), Pin Tabs, Rename, Duplicate, Recently Deleted (Trash), Import/Export `.txt`/`.md` via iOS Files & Share Sheet, and AirPrint.

---

## Project Structure

```text
McNotepad/
├── Cargo.toml                   # Rust workspace
├── crates/
│   ├── mcnotepad-core/          # Rope buffer, undo/redo, encodings, search, session, settings
│   └── mcnotepad-mac/           # Native GPU-accelerated macOS desktop app
├── ios/
│   ├── project.yml              # XcodeGen specification
│   ├── LocalSigning.xcconfig.example
│   └── McNotepad/               # Native SwiftUI/UIKit iPhone app (left-side tab rail)
└── scripts/
    ├── bundle_macos.sh          # Builds release binary and packages dist/McNotepad.app
    └── run_ios_device.sh        # Generates Xcode project and deploys to a connected iPhone
```

---

## Building & Running

### macOS (Rust)

Requirements: Rust toolchain (`rustc` / `cargo`), macOS 13+.

```bash
# Run unit tests
cargo test --workspace

# Run directly in release mode
cargo run --release --bin McNotepad

# Build a standalone macOS .app bundle at dist/McNotepad.app
./scripts/bundle_macos.sh
open dist/McNotepad.app
```

### iPhone (Xcode / SwiftUI)

Requirements: Xcode 16+, [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`), iOS 17+.

```bash
cp ios/LocalSigning.xcconfig.example ios/LocalSigning.xcconfig
# Edit ios/LocalSigning.xcconfig (git-ignored) and set your DEVELOPMENT_TEAM

# Build, install, and launch on a connected iPhone
./scripts/run_ios_device.sh
```

Or open the generated project in Xcode:

```bash
cd ios && xcodegen generate && open McNotepad.xcodeproj
```

---

## License

MIT License — see [LICENSE](LICENSE).
