# Conventions

[← Docs](../README.md)

Match the surrounding code. Comments are sparse one-liners that explain *why* ("Only scan while the user is looking at the network panel"), never what.

## QML / JS

- Formatting is `qmlformat` (Qt 6) output: 4-space indent, braces on multi-line blocks, a single-statement `if` body on the next line. Check with `/usr/lib64/qt6/bin/qmlformat FILE | diff FILE -`.
- The document root has `id: root` (`bar` in `Bar.qml`); child ids are lowerCamel. Files are PascalCase; services are nouns (`Audio`, `Clipboard`).
- Member order: `id`, properties (required, writable, readonly derived), signals and functions, property assignments and handlers, non-visual children (`Process`, `Timer`, `Connections`), then visual children.
- Imports: QtQuick modules, Quickshell modules, then relative `".."`, `"../components"`, `"../services"`. Do not keep unused imports (`check.sh` runs qmllint; for unused-import detection run qmllint without the disabled categories on the changed files).
- Delegates declare `required property var modelData` (and `index`) and qualify access through an id (`trayItem.modelData`).
- JS uses `===`/`!==`, `?.`/`??`, double-quoted strings, arrow handlers (`onExited: (code, status) => {…}`). Replace arrays/objects instead of mutating them so bindings notice (`Object.assign({}, …)`, `filter`, `concat`).
- `textFormat: Text.PlainText` on any `Text` showing external data; markup only through `NotificationText.styled`.
- Motion comes from `Theme`: `motionFast`/`motionNormal`/`motionSlow` durations (zero with `Config.reduceMotion`) and `easeOut`/`easeIn` bezier curves matching Hyprland's `out`/`accel`. Panels get open/close motion from `Overlay`; set `dialog: true` on centred ones, and open Control Center sub-panels with `ShellState.push()`/`back()` rather than `toggle()`. Collapsible sections use `Expander`; a `ListView` with its own `highlight` sets `highlightBackground: false` on `ActionButton` delegates.
- Corner radii go through `Theme.corner(n)` (n is the size at the default window rounding of 16) or `Theme.radius`, so they follow the window corners chosen in the Theming panel. Surfaces drawn from the Glass boards (Control Center, launcher, dock, Settings) use `Theme.curve(n)`, whose n is the size at a rounding of 24. Literal radii are only for dots and tracks under 6 px.
- Colours and panel padding come from `Theme` (scrims, tooltip, slider-handle tokens; `panelPadding` for side panels, `dialogPadding` for centred dialogs). Radii and font sizes are still literals; there is no type scale yet.
- Panel widths: a side panel is a `SidePanelCard` (`Config.controlCenterWidth`, 400 by default); a centred dialog takes `width: Math.min(Theme.<width>, parent.width - margin)` with one of `dialogNarrow` (480: a prompt or a short list, as the power menu, calendar, displays and authentication), `dialogMedium` (620: a search over a list, as the launcher, clipboard, emoji, radio and share picker), `dialogWide` (860: two columns, as hints and the wallpaper picker) or `dialogSettings` (1140). Control Center sub-panels (Network, Bluetooth, Sound) are side panels; Displays (`Super + P`) stays a centred dialog, a quick mode switcher.
- Keep idle work gated: timers and scans run only while their panel is open (`ShellState.panel === "<name>"`) or their feature is enabled. Coalesce repeated requests with `Qt.callLater` or a `pending/again` flag.
- Do not try to override an `Overlay` handler from a panel: QML runs both the base and the derived handler. For Escape, set `closeOnEscape: false` and handle it in the panel (see `PowerMenu`).
- Models rebuilt from fresh JS arrays recreate every delegate; when delegates are heavy or animate, wrap the array in `ScriptModel { values: …; objectProp: "id" }` (delegates are reused and `modelData` is updated).
- Every panel is a `SolidCard` (a side panel, a `SidePanelCard`), which looks like Settings: a solid background with a header on glass floating over it. The options of the header go on the card: `title`, `showBack` for a Control Center sub-panel, `actions` (`HeaderButton`s), `search` (a `SearchInput`), `settingsSection` for the button that opens the matching section of Settings, `closable`. Content starts below the header; with `scrollsUnder` it scrolls under it and leaves `covered` free at rest. `card.chrome` is what the card adds to the height of its content. Lists go in a `ListCard`, groups in a `GroupCard`, and colours on it are `Theme.panel*`. `Card` is the glass surface: the Control Center, the launcher, the window switcher. `Heading` with `section: true` is the label above a group inside a panel (muted, 12 px, demi-bold), the same on every page; only the launcher and the password prompt have no header.
- A panel or page that handles keys lists them at its foot with `KeyHints` (`components/KeyHints.qml`), one key per keycap (plain text on a solid panel) followed by its action, wrapping when narrow; tablet mode hides it, and an error or busy text takes its place. Its `hints` is a catalog string `KEYS|action; KEYS|action`: entries split on `;`, keys from action on the first `|`, keys that do the same on `,` (`"↑↓,Tab|select; Enter,Space|activate; Esc|close"`), the same number of entries in both catalogs (`check-i18n.py` checks every `hints:` string); trailing free text goes in `note` from a key of its own. List only keys the page handles; a page with nothing beyond Tab and the Esc every panel has gets no footer. Settings adds `Ctrl+F` search to its pages and lists the panel keys under the sections that show a view (`viewSections`).
- A text `ActionButton` that stands by itself (an action under a description, a dialog button) sets `outlined: true`; list rows, tabs, chips, bar controls and icon buttons do not.
- A `highlighted` `ActionButton` says what the highlight stands for with `tone`: `"primary"` (the default) is the one action a view is about and fills with the accent; `"state"` is what is on or chosen (a tab, the current device, a toggle) and takes `Theme.active` with accent text; `"cursor"` is the keyboard selection of a list and takes `Theme.selection`. A `ListView.highlight` that follows the selection uses `Theme.selection` too.
- Keyboard focus shows as a 2 px ring, not only as a fill: `ActionButton` draws it (`focusRing`), another control that takes the focus draws one in `Theme.text`. Text in the danger or accent colour uses `Theme.dangerText` and `Theme.accentLabel`, which read on every surface; icons, borders and fills use `Theme.danger` and `Theme.accent`.
- A surface with a background of its own (a menu, a popup) puts a `GlassEdge {}` inside: it draws only with liquid glass. After changing a shader in `assets/shaders/`, run `scripts/shaders.sh` and keep the `.qsb` files beside it.
- A group of option rows on a tile (Settings, System) is a `GroupCard`: its children go in a padded column; set `verticalPadding`, `leftPadding` or `rightPadding` only where a group needs other padding.
- JS libraries use `.pragma library`.
- What a service decides (a level, a word, which windows count) goes in a library beside it, `<Service>Model.js` or a name for what it holds; the service keeps the programs, the timers and the state. Its test runs the service itself, in `scripts/tests/services/` ([workflow](workflow.md#tests-of-the-services)). A binding that must not read a property in some state stays in the service: a call reads every argument, and one that follows the binding is a loop.
- Avoid apostrophes in QML comments (`the dock window`, not `the dock's window`): `check-i18n.py` scans every quoted literal in QML, and two apostrophes form a bogus string.
- Edit QML in place (editors, Claude's Edit tool, Python `r+`). `sed -i` and other tools that replace the file give it a new inode, and Quickshell stops watching it, so later edits silently never load. If that happened, a real in-place change to `shell.qml` (for example a temporary comment) reloads everything; rewriting identical content does not. Check what is actually loaded (`hyprctl layers`, `desktop-shell status`) before trusting a test.

## Python helpers

- `#!/usr/bin/env python3`, a one-line module docstring (reused as the argparse description), the helpers' own modules first (`from common import …`, `from i18n import tr`), then stdlib imports alphabetically by module (`from pathlib import Path` in its sorted position).
- Single quotes, 4 spaces, two blank lines between top-level definitions, no type hints.
- `main()` returns an exit code; `if __name__ == '__main__':` wraps it in `try: sys.exit(main()) except (OSError, ValueError, subprocess.SubprocessError)` (SubprocessError also covers a timeout) and prints a translated message to stderr.
- `subprocess` always with argument lists (never `shell=True`), with timeouts on interactive paths.
- `common.py` holds what several helpers need: `write_atomic(path, text)` and `replacing(path)` (a temporary next to the file, moved over it on success; the mode of the replaced file, else 0644; through a link unless `follow=False`), `IMAGES` (accepted image types), `magick(...)` (ImageMagick with memory limits) and `hypr_json` / `focused_monitor`. Private data (clipboard, recordings) keeps `os.umask(0o077)` and its own writes; `ensure_ascii=False` and `encoding='utf-8'` for JSON.
- Exceptions: `scripts/*` developer tools and `gaming.py` print plain English. `agent.py hook` prints nothing and always exits 0, because Claude Code reads hook output and exit codes.

## Bash wrappers

- `#!/usr/bin/env bash` + `set -euo pipefail`, 4-space indent, `[[ ]]`, quoted expansions, `$EUID` rather than `$(id -u)`.
- Subcommands through `case "${1:-default}"`; usage errors to stderr with exit 2; the final command is `exec`'d.
- Absolute `$HOME/.local/...` paths; serialize with `exec 9>lock; flock 9` and close fd 9 in long-lived children.

## Hyprland Lua

- Every bind goes through `bind(keys, dispatcher, description, flags)`, the one in `config/util.lua` (`local bind = require("config.util").bind`), which also has the wrapper paths (`bin`, `shell`) and `state_home()`. The English description is also the Hints lookup key (mapped in `i18n/Sources.js`), so keep descriptions byte-identical or update the mapping and both catalogs.
- User-facing errors from Lua use `python3 ~/.local/libexec/desktop/i18n.py --notify "<title key>" "<message key>"`; `check-i18n.py` scans that literal in `binds.lua`.
- Guard plugin APIs (`hl.plugin or {}`); a model's settings go in a profile in `config/machines/` (chosen by DMI in `machines/init.lua`), a user's own in `~/.config/desktop/hypr.lua`, never in the repository.

## i18n

- Keys are nested lowerCamel paths grouped by area (`clipboard.deleteItem`), errors under `.errors.`, plurals as `.one`/`.other` used via `I18n.plural(one, other, count, args)` (`%1` = count).
- Prefer `%1`, `%2` placeholders over `…Prefix` concatenation for new sentences. Formats (dates, units) also come from the catalogs.
- Catalogs keep insertion order; add keys next to their alphabetical neighbours in both files. `check-i18n.py` checks parity, placeholders and references, not unused keys: grep before removing or after renaming.
- English source strings from external APIs (bind descriptions, network states) map to keys in `i18n/Sources.js`; unknown ones pass through unchanged.
