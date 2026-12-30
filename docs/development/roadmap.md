# ROADMAP

Status updated on October 17, 2026, verified against repository files.
Completed items indicate features present in the code; outstanding hardware checks are listed separately.

## Current direction

- Follow this roadmap for future development.
- Retain the graphite palette; the October 13 request introduces glass blur through Hyprglass without returning to the earlier light macOS restyling request.
- Keep the custom desktop interface in Quickshell, with Hyprland Lua and GNU Stow packages.
- Keep code, comments, documentation, and default labels in English; Italian text belongs only in `i18n/it_IT.json`.

## Completed

### Desktop foundation

- [x] Dotfiles repository organized into Stow packages, with simulation, conflict backups, and verification scripts.
- [x] Modular Hyprland Lua configuration: monitors, input, appearance, rules, shortcuts, session, and local overrides.
- [x] Session startup/management through `desktop-shell` and `desktop-session`.
- [x] Basic XWayland support and GTK/Qt backend fallback.
- [x] hypridle, hyprlock, and hyprpaper integration; locking, DPMS, and automatic suspend configured.
- [x] Hyprlock: modern graphite layout, PAM password, and parallel native fingerprint authentication; Synaptics reader acquired and right-index verification started in the headless test.
- [x] Quickshell reorganized by function (`bar`, `controlcenter`, `panels`, `notifications`, `session`, `osd`), with shared components/services and updated imports.
- [x] ChatGPT/Nautilus blurred-text investigation: both reported instances were XWayland; native Wayland startup verified with isolated instances, local launchers corrected, and session environment updated. User applications need restarting to apply the backend.

- [x] Steam HiDPI startup: 1:1 XWayland rendering and a monitor-aware Steam launcher/desktop override and renderer-scoped CEF initialization workaround (visible 2× UI verified); optional per-game gamescope wrapper with native physical resolution, lower render resolution, FSR, and FPS controls.

### Cursor and terminal

- [x] Complete Kitty 0.47.1 configuration: 470 options, commented defaults/mappings, 33 existing custom values retained; native parser reports no errors.
- [x] Fastfetch 2.68.1 configuration in a dedicated Stow package: Fedora logo, neutral palette, system/session/hardware sections, and display, battery, and cursor modules; execution verified.

### Bar and navigation

- [x] 38 px top bar with transparent/translucent background, Fedora logo, and application menu.
- [x] Occupied and active workspaces represented by pills, highlighting active and urgent states.
- [x] At least two pills per monitor, empty placeholders with globally unique IDs, and wheel/touchpad navigation across the workspace area's full height.
- [x] Scrolling past the last pill opens a new workspace on that monitor, unless the last one is empty; the assist button still stops at the ends.
- [x] Window title, spacer, tray, battery percentage/icon, Hints, notifications, Control Center, date/time, and power menu.
- [x] QML tray menus with matching background/border, rounded corners, hover, submenus, anchoring below the icon on its monitor, and keyboard navigation; Esc and outside clicks close the menu.
- [x] The screen-capture icon of the privacy indicator stays on through a recording: screencopy clients send an on/off pair per frame, so "off" waits 1.5 s.
- [x] Centered status icons and native tooltips below buttons; bar buttons no longer retain a highlight from mouse focus after panels close, while keyboard and panel focus indicators remain available.
- [x] Launcher with search, application icons, left-aligned titles, and keyboard navigation.
- [x] Hints panel with search, categories, and shortcuts/descriptions read from actual Hyprland bindings.
- [x] Keyboard-accessible session menu with lock, suspend, logout, reboot, and shutdown; confirmation for the relevant actions.
- [x] Monthly calendar with day selection, keyboard navigation, indicators, and an agenda from GNOME/Online Accounts calendars through Evolution Data Server; recurring, all-day, multi-day, and time-zone-aware events, without account modifications.
- [x] OSDs for volume, speaker/microphone mute, and brightness, with level/device, configurable timeout, and positioning on the affected monitor; detects changes even with panels closed.
- [x] QML wallpaper picker on `Super + Shift + W`, with previews and persistence across sessions.
- [x] HyprCapture editor bindings for areas (`Super + Shift + S` / `Print`) and monitors (`Super + Shift + Alt + S` / `Alt + Print`); scratchpad bindings and shortcut conflicts removed.

- [x] XF86 MPRIS play/pause, pause, next, previous, and stop bindings through the native Quickshell media service, following the selected player and capabilities. Omnibook F1/F2/F10/F11 events captured; calculator and Control Center aliases configured, pseudotiling moved to `Super + Ctrl + P` to avoid the firmware `Super + P` conflict.

### Compositor plugins

- [x] Dedicated Lua configuration with API availability guards, supporting startup without plugins.
- [x] Five plugins compiled and loaded in the isolated session: Hyprspace, Hyprgrass, Hyprglass, hypr-hot-edge, and HyprCapture.
- [x] Local hyprpm packaging with pinned upstream revisions, matching COPR RPM headers, and a Lua 5.4 build patch for hypr-hot-edge; manifest names aligned with runtime names.
- [x] Top-left hot corner connected to Hyprspace, rearming on exit, with no keyboard binding to open it; opening/closing the internal workspace verified in an isolated session.
- [x] Hyprgrass touchscreen gestures for workspaces, overview, launcher, and controls; touchpad gestures retained.
- [x] Neutral Hyprglass preset with light refraction, no chromatic aberration or center distortion, applied to translucent surfaces and Quickshell panels.
- [x] Screenshot bindings migrated to HyprCapture; test-monitor PNG capture verified. RPM/ABI version guard prevents autoload of stale builds after COPR updates.
- [x] Hyprspace: extra 200 px reservation removed, bars/overlays excluded from previews; invisible bars release space and input while keeping surfaces available for restoration. 38 → 0 → 38 verified on the affected monitor in an isolated session.
- [x] Top-left hot corner toggles opening/closing after rearming on leaving the corner.
- [x] Native HyprCapture editor on all four screenshot shortcuts; Hints groups them under “Screen capture”, displays “Print”, and updates bindings on Hyprland reload while open.
- [x] HyprCapture overlay moves across monitors; virtual outputs at scales 1.667 and 1 verified with native 2880×1800/1920×1080 PNGs and an editor toolbar on the fractional-scale display.
- [x] Installation into hyprpm's protected cache and loading in the main session: all five enabled and loaded; autoload verified with `desktop-plugins reload`, configuration has no errors.
- [x] Physical testing of hot corners on both monitors and glass appearance during daily use (touchscreen gestures: done with the touchscreen epic); confirmed by the user on 2026-10-29.
- [x] Floating windows as on other desktops (2026-12-14): hyprbars as `plugins.hyprbars` with a local patch (bars only for windows without their own title bar; the minimize and maximize applications ask for reach Lua), `config/windows.lua` (title bar in the theme colours on floating windows only, minimize to `special:minimized` and restore, `Super + H`), the dock, its menu and Alt + Tab restore, GTK's button layout set by `desktop-theme`. Verified in a nested Hyprland.
- [x] Touch in `desktop-hypr`, in the place of hyprgrass (2026-12-29): the gestures of the touchpad on the touchscreen, workspaces and overview under the fingers; verified in a nested Hyprland with simulated touches, then by the user with real fingers. hyprgrass is out of the bundle. Edge swipes come later ([plan](plugins-plan.md)).
- [ ] `desktop-hypr` in the place of hyprbars (2026-12-29): GTK, Qt 6 and the desktop's own title bars look the same, verified in a nested Hyprland, then built at a real login and confirmed by the user. Still to see: KDE applications, Flatpaks, touch, several monitors, Arch.
- [ ] Floating windows: at a real login hyprpm built and loaded hyprbars, and drag, resize, minimize and maximize work (2026-12-14). Kitty no longer opens maximized after the rebuilt patch. Still to confirm: restore from the dock and Alt + Tab, the GTK buttons, an X11 window; Arch.
- [x] Settings → Mouse and touchpad (2026-12-14): pointer speed, acceleration, primary button, natural scrolling, scroll speed, middle-click paste; for a connected touchpad its own speed, on/off, tap to click, tap and drag, drag lock, secondary click, scroll method and speed, disable while typing. Kept under `hyprland.pointer`, rendered by `hyprsettings.py`; the touchpad's own settings per device (`input.lua`, `touchpads()`).
- [x] GNOME's top bar follows the bar style of Appearance (2026-12-15): extension `desktop-bar@dotfiles`, turned on once by `desktop-theme`.
- [ ] GNOME bar: loads at a GNOME login, and each style works with Blur my Shell's panel blur off (2026-12-15). Still to see: the overview, the lock screen, a light theme.
- [ ] Mouse and touchpad: try each option by hand (the touchpad's own speed and switch per device, edge scrolling, drag lock), a touchpad present at login, and a computer without one (group hidden).
- [x] Shelf (#300, 2026-12-22): `Super + A` drops down the windows put there with `Super + Shift + A`, over any workspace; the assistant moved to `Super + C` and the Copilot key.
- [ ] Shelf: try a click and a tap outside, two monitors and tablet mode.
- [x] Network (2026-12-23): a button next to the “Wi-Fi” heading searches for networks again, turning until the scan ends.
- [x] Installer (2026-12-23): Rust as `utils.rust`, from its official install script (the new `scripts` key of the manifest).
- [x] Polkit prompt (2026-12-23): only a fingerprint square that turns into the password field and back, the request at the bottom of the screen, `Esc` or a click outside to cancel.
- [x] Polkit prompt: yellow while a finger is on the reader and red for one that does not match, from the signals of fprintd (`fingerprint.py watch`).
- [x] Rounded screen corners (2026-12-27): four black corners over every monitor, by radius in Settings → Appearance → Layout, off by default.
  - [ ] Try them with a second monitor and in tablet mode.
- [x] Bar editing (2026-12-27): a Reset button puts the classic layout on the draft, and the dock no longer covers the buttons.
- [x] Launcher like Spotlight (2026-12-27): a search field with buttons for Apps, Files, Toggles and System that spreads from the middle, grows into the results as you type, a grid of apps and a search in the contents of files.
  - [ ] Try it by touch and in tablet mode; take a new `docs/screenshots/launcher.webp`.
- [x] Launcher (2026-12-27): the clipboard history as a fifth button and with `Super + Alt + Space`, a shadow, and clicks on the buttons.
- [x] Swipes from the edges of the touchscreen, as on an iPad (2026-12-30): dock and overview, Control Center, notifications.
  - [ ] Try them on a rotated screen and with two monitors.
- [x] Touchpad gestures of macOS (2026-12-28), with App Exposé, Show desktop and icons for the files of the Desktop folder.
  - [ ] Try them on the touchpad; dragging files between the desktop and apps.
- [x] Review of 2026-12-28 (#301 to #337): a `radio.json` that cannot be read is never written over, a ring for the keyboard focus, tests for `desktop-power`, `network.py` and the root broker, no skipped tests in CI, the firewall zone, updates that can check a signature.
  - [x] Signed releases, from v2.4.0 ([releasing](releasing.md#signing-releases)): the key is in 1Password.
  - [ ] Signed releases: a second key kept apart from the first; an update from v2.4.0 to the release after it, on a clone that follows `stable`.
  - [ ] Try by hand: Tab through Settings and the notification center, the password prompt with a wrong password and a refused finger, Glass over bright windows, a screen reader, larger text in notifications, automatic opening of the on-screen keyboard turned on and off, several quick pins in the radio.
  - [x] Glass Light over dark windows has the problem Glass had over bright ones (its `surface` would need about `c9`). Done with the frosted glass below.
  - [x] Radio: a saved file that is away for a moment (a disk not plugged in) stays in `radio.json` at the next pin (#338).
  - [x] The services run in tests (#335), and what they decide is in `.js` libraries.
- [x] Frosted liquid glass (2026-12-28), from approved boards: Glass and Glass Light with one density from clear to dense, the Control Center in separate pieces on every theme, the launcher and the dock at the new sizes, Settings as a solid window with floating glass controls.
- [x] Every panel in the design of Settings (2026-12-28): solid background, header on glass with the search in it, content on cards (`SolidCard`). The Control Center, the launcher, the window switcher, menus, OSD and toasts stay glass.
- [x] Leave the third-party Hyprland plugins, one at a time: [plan](plugins-plan.md). hyprglass was the last (2026-12-30).
  - [x] Overview in the shell, in the place of Hyprspace, with `Super + Tab` (2026-12-28).
  - [x] Remove Hyprspace (2026-12-28).
  - [x] Screenshots in the shell, in the place of HyprCapture (2026-12-28).
  - [x] Remove HyprCapture (2026-12-28).
  - [ ] The overview follows the fingers 1:1, with the gestures of our own plugin; the shell side (`track`, `commit`, `cancel`) is ready.
  - [ ] Try by hand: right click, long press and the Menu key on the pieces of the Control Center, the density slider, tablet mode, a second monitor, the battery with the glass in Settings.
