# Grablin 2.0

*Grab this.* A small macOS menu-bar screenshot tool: grab, mark up, paste.

Core use: take a snip, it is on the clipboard, paste it elsewhere, or first mark it
with an arrow or a line. Free; donations go to https://ko-fi.com/timoer.

> **Important: this is a hobby project and it is not notarized.**
> Apple charges $99 per year for the developer account that notarization needs, and this
> project does not pay for that. macOS therefore treats a downloaded copy as "from an
> unidentified developer" and blocks or warns about it. The easiest way around that is to
> build the app yourself on your own Mac, which takes about a minute and costs nothing.
> See [Install](#install). The source is small and open, so you can read what it does.

## Download
[Download Grablin 2.0 for Apple Silicon](https://github.com/TimoerKz/Grablin/releases/download/v2.0/Grablin-2.0-macOS-arm64.zip)

Requires macOS 14 or newer and an Apple Silicon Mac (M1 or later).
Unzip the download, drag `Grablin.app` to Applications, then open it.
The app is not notarized: if macOS blocks it, try opening it once, then go to
System Settings > Privacy & Security > Open Anyway.
Allow Screen Recording when prompted and restart Grablin.
Intel Mac users can build from source using the instructions below.

## Screenshots
Editor screenshots from version 1.8 using an earlier logo concept as sample content. Version 2.0 also adds Copy text and groups Pen/Highlighter first.

![Grablin editor with an arrow and text annotation](docs/screenshots/editor.png)

![Crop mode with an adjustable frame and Apply/Cancel controls](docs/screenshots/crop.png)

## New in 2.0
- Text mode: select an area, review or edit the recognised text, then copy it. Recognition runs locally with Apple Vision.
- Quick markup: annotate an open selection before capturing it.
- Copy text directly from the annotation editor.

## Quick start
1. [Install](#install) Grablin and allow **Screen Recording** the first time macOS asks, then restart the app.
2. Press **Cmd+Shift+2** (or use the menu-bar icon > New Snip) and drag a rectangle. Use the toolbar at the top to switch to a window or the full screen.
3. With the default settings, your snip is now **on the clipboard**: paste it anywhere with Cmd+V.
4. Want to mark it first? Click the pencil on the small preview card to open the editor, draw an arrow or line, then Copy or Save.
5. Missed it? The clock icon on the preview card (or the menu-bar icon > Recent Snips) shows your latest snips.

Everything else is listed under [Using the app](#using-the-app).

## Requirements
- To use the app: macOS 14 or newer.
- To build it yourself: also the Apple Command Line Tools (`xcode-select --install`). Xcode is not needed.

## Install
### Recommended: build it yourself (no Apple developer account needed)
1. Install the Command Line Tools if you do not have them: `xcode-select --install`.
2. Get the code with git, so macOS does not flag the scripts:
   `git clone https://github.com/TimoerKz/Grablin.git` and open the folder in Finder.
   (If you download the ZIP from GitHub instead, macOS may block `Setup.command`;
   right-click it > Open, or run `xattr -dr com.apple.quarantine <folder>` once in Terminal.)
3. Double-click `Setup.command`. It creates a self-signed "Snap Dev" certificate on your
   Mac, builds the app and installs it in `/Applications`. macOS may ask for your password
   and whether `codesign` may use the key (choose "Always Allow").
4. Open Grablin and allow Screen Recording when macOS asks (System Settings > Privacy &
   Security > Screen & System Audio Recording), then restart Grablin.

An app you build yourself is not quarantined, so there is no Gatekeeper warning.
Later builds: double-click `Build.command`. Both scripts quit the running app and replace
`/Applications/Grablin.app`; they also remove an old `/Applications/Snap.app`.

### If you use a prebuilt copy someone else made
Such a copy is not notarized, so macOS blocks it the first time:
- macOS 14: right-click the app > Open > Open.
- macOS 15 and newer: try to open it once, then System Settings > Privacy & Security >
  scroll down to "Grablin was blocked" > **Open Anyway**.
- Or, in Terminal: `xattr -dr com.apple.quarantine /Applications/Grablin.app`

Only do this for a copy from someone you trust. Building it yourself avoids the question.

## Using the app
| Action | How |
|---|---|
| New snip | Cmd+Shift+2 by default (changeable in Settings > Shortcuts) or the menu-bar icon |
| Full screen | Cmd+Shift+1 by default. Captures the display where the mouse pointer is, not all displays together |
| While selecting | Toolbar at the top: Rectangle (drag), Window (click one), Full screen (click a display), Text, Quick markup. Keys R, W, F, T, E (or 1 to 5); the last choice is remembered. Return captures the whole display before a region is selected; in an open Text/Quick markup selection it copies text/captures the selection. Esc = cancel |
| Text | Drag a region. The selection stays open: resize it by its handles or move it by dragging inside. The recognised text appears live in a box under it (Apple Vision, on your Mac, nothing is sent anywhere). Edit it if you like, then Return or "Copy all text". "Line breaks" turns line breaks on or off. Nothing is saved as a snip |
| Quick markup | Drag a region. The selection stays open on the frozen screen with a bar under it: arrow, line, rectangle, ellipse, text, pen, highlighter, colour, thickness, undo, Capture. Draw directly on the selection, resize it by the handles, then Return or Capture. The result goes the normal way (clipboard, preview card, history). Esc cancels |
| Preview card | Edit, copy, save, pin; recent-snips icon in the corner; drag the image into another app; drag the dots to move. Stays for 5 seconds up to 5 minutes, or until dismissed (menu: Preview Stays) |
| Editor | Grouped toolbar. Pen, highlighter. Arrow, line, rectangle, ellipse. Text, pixelate, crop. Copy text recognises and copies text from the image. One round colour button opens colours and a width slider. Crop shows the whole image with a frame and handles; Apply (Return) keeps it, Cancel (Esc) discards |
| Recent snips | Ctrl+Option+H, the menu, or the icon on the preview card: window with the last snips (copy, edit, save, delete) |
| Editor keys | Cmd+Z undo, Shift+Cmd+Z redo, Cmd+C copy, Cmd+S save, Cmd+W close |

Closing the editor copies the result if "Copy to clipboard" is on, and adds it to the history.

### Window capture
Window mode picks the area of a window from the frozen screenshot of the display. It is
not a separate capture of that window, so anything overlapping it (another window, a
menu) is part of the image too.

### Storage
- The last 25 snips are kept in `~/Library/Application Support/Grablin/History`, also when "Save every snip automatically" is off. Change this under Settings > Capture (Off, 10, 25, 50).
- An edited snip is added as an extra history item; the original stays.
- Setting History to Off deletes the existing history. "Clear" deletes it too.
- Saved files go to the folder chosen in Settings > Capture. Nothing leaves your Mac.

## Building
| Script | Purpose |
|---|---|
| `build.sh` | Compiles into `Grablin.app` and signs it. Signs ad hoc if no "Snap Dev" certificate exists. Prints to the terminal |
| `Setup.command` | Once per Mac: certificate, build, install, reset the app's screen permission. Log: `setup.log` |
| `Build.command` | Builds; if signed with a certificate, replaces `/Applications/Grablin.app` and starts it. Log: `build.log` |

Without a stable certificate every build gets a new identity and macOS asks for the
permission again. If `codesign` asks for the keychain key, choose "Always Allow".

### Icon
`python3 logo/make_icon.py` redraws `Grablin.icns` and `logo/Grablin-1024.png` (needs Pillow).
`logo/concepts.py` and `logo/orange.py` draw the alternative concepts into `logo/concepts/` (not committed).

## Code
| File | Contents |
|---|---|
| `main.swift` | Preferences, global shortcuts (Carbon), settings window (SwiftUI), selection overlay, capture (ScreenCaptureKit), preview card, menu bar app |
| `history.swift` | Recent snips: store and window |
| `editor.swift` | Annotation editor: tools, drawing, undo/redo, crop, pixelate, export |
| `markup.swift` | The open selection of Text and Quick markup: handles, floating bar, drawing on the frozen screen |
| `ocr.swift` | Text recognition (Vision), short notices |
| `build.sh` | Compiler call and `Info.plist` (version number, bundle id `local.grablin.app`) |
| `Grablin.icns` | App icon |

Flow: shortcut or menu > capture of every display > frozen overlay > `finish()` >
clipboard / auto save > preview card > optional editor.

Settings are stored in UserDefaults of `local.grablin.app`. SwiftUI views avoid `@State`
so the project builds with the Command Line Tools only.

## Feedback
Found a bug or have an idea? [Open an issue](https://github.com/TimoerKz/Grablin/issues).
Include your macOS version, Mac model, and steps to reproduce. Remove personal information from screenshots before posting.

See [the 2.0 validation report](docs/release-2.0-validation.md) for completed checks and remaining manual tests.

## Test checklist before a release
- [ ] Fresh install with `Setup.command`, allow Screen Recording, restart
- [ ] Screen permission survives a rebuild
- [ ] Snip, then paste in another app
- [ ] Arrow and line, copy, paste
- [ ] Text, pixelate (check the result is unreadable), crop, undo/redo
- [ ] Preview: copy, save, pin, unpin, move, drag image out, history icon, all durations including "Until dismissed"
- [ ] Window mode with overlapping windows
- [ ] Text mode: recognition, editing, line breaks, resize/move, Return and Esc
- [ ] Quick markup: tools, undo/redo, screen edges, E and 5, capture and paste
- [ ] Changed shortcuts still work after a restart
- [ ] History: limit, Off (deletes), Clear
- [ ] Both displays, full screen capture, auto save, start at login

## Known limits
- No scrolling capture or screen recording
- Window mode crops from the screenshot of the display (see above)
- Annotations cannot be selected or moved afterwards; use undo
- Not notarized and not signed with an Apple developer certificate: copies downloaded from elsewhere trigger a Gatekeeper warning (see Install). Building it yourself avoids that
- No automated tests

## Before publishing
Check the name "Grablin" (BOIP/EUIPO, domain).
Notarization is not planned: it needs a paid Apple developer account ($99 per year) and
this is a free hobby project. The README says so, and explains how to build it yourself.

## Planned
Delayed snip, scrolling capture, optional numbered steps.

## License
MIT License. See [LICENSE](LICENSE).
