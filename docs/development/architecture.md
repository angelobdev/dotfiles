# Architecture

[← Docs](../README.md)

## Session startup

1. Hyprland loads `hypr/.config/hypr/hyprland.lua`, which sets `package.path` from `$XDG_CONFIG_HOME/hypr` (fallback `~/.config/hypr`) and `require`s modules in a fixed order: `monitors`, `machines` (the profile of this model, by its DMI product name), `appearance`, `input`, `plugins`, `binds`, `rules`, `console`, `xwayland`, `session`; then the user's own `~/.config/desktop/settings.lua` (written by Settings) and `hypr.lua` (written by hand, so it wins), when they exist; then `displays.setup()`, which finds the internal display when no profile declared it and handles the lid. `hl.config` merges per key, so one option section can be split across modules; later monitor rules and values override earlier ones.
2. `config/session.lua` registers a `hyprland.start` callback that runs `desktop-plugins reload`, imports environment into D-Bus/systemd, then `desktop-session start` and `desktop-shell supervise`.
3. `desktop-session start` (flock-serialized) refreshes the activation environment, makes `~/.local/state/desktop-shell` private (0700, files 0600), applies `desktop-theme`, starts portals and the GVfs AFC monitor, takes logind's Sleep-key inhibitor (`desktop-sleep-key`, a transient unit bound to `graphical-session.target`), ensures the wallpaper link, and starts `hypridle`, `hyprpaper` and `udiskie` as user units (the packaged ones, `desktop-udiskie.service`): restarted when they crash, stopped at logout, logs in the journal. Before that it clears the failed state a crashed session left (`reset-failed`): systemd would refuse the portal otherwise. Without a systemd graphical session it falls back to plain processes logging to `~/.local/state/desktop-session/`. A failing step never keeps the later ones from starting.
4. `desktop-shell supervise` starts `qs -p ~/.config/quickshell/desktop --no-duplicate --daemonize` and starts it again within 3 s once it is gone: it finds the shell in `qs list` (after a crash Quickshell's handler relaunches the shell under another command line, so the process name is no guide), then watches that pid and its start time with shell builtins and runs `qs list` again only after it ended (one try a minute after five in five minutes); `desktop-shell stop` keeps it off until `start` or `restart`, and the supervisor ends with its Hyprland. Every shell `desktop-shell` starts runs with `QS_DISABLE_CRASH_HANDLER=1`, so only the supervisor relaunches it.

Logout (`desktop-power logout`) is `uwsm stop`: the units of the session stop while Hyprland still runs, then Hyprland. Without uwsm it only leaves Hyprland.

Hyprland's `exec` PATH does not include `~/.local/bin`, so Lua always calls wrappers by absolute, quoted path: `util.bin("desktop-power")`, or `util.shell` for `desktop-shell` (`config/util.lua`).

## Keybinding → panel flow

```
binds.lua  bind("SUPER + SHIFT + C", exec(desktop-shell toggle controls), "Control Center")
   └─ desktop-shell toggle NAME     (validates NAME against its allow-list)
        └─ qs ipc call desktop toggle NAME
             └─ shell.qml IpcHandler "desktop" → ShellState.toggle(NAME, screen)
                  └─ ShellState.panel = NAME   (one panel at a time; activeScreen = focused monitor)
                       └─ Overlay { panelName: NAME } becomes visible, focuses, emits opened()
```

The IPC target also exposes `media(action)` (MPRIS through `services/Media.qml`), `dock(action)` and `dockLaunch(index)` (`desktop-shell dock …`, through `services/Dock.qml`), `close()` and `status()` (a JSON debug snapshot used for verification).

## Quickshell structure

- `shell.qml`: `ShellRoot` with one `Bar` and one `DockWindow` per screen (`Variants`) and one `LazyPanel` (a `LazyLoader`) per panel: a panel window is created when it opens and dropped `Config.panelKeepSeconds` after it closes, or once a running command ends (`Overlay.busy`). State a panel keeps between openings (expanded sections, tabs, the wallpaper folder, recording options, open notification stacks) goes through `ShellState.recall` / `remember`. The OSD, notification popups, the window switcher and the session and Bluetooth prompts stay loaded. It references some services through `property var` so they load eagerly (`Notices` owns the notification D-Bus name).
- `share.qml`: a separate root launched by `portal_picker.py` for XDPH screen sharing; input through `DESKTOP_SHARE_*` environment variables, answer written to a file, then `Qt.quit()`.
- Singletons: root `qmldir` (Theme, ShellState, Config, I18n) and `services/qmldir` (Audio, Notices, Brightness, Idle, Osd, Clipboard, Recording, Media, BluetoothAgent, Calendar, BarVisibility, NetworkInfo, Apps, Dock, Theming, BarStyle, BarLayout, SessionState). Each file has `pragma Singleton` *and* a qmldir line.
- `Config.qml` is constant (`readonly` properties); editing it hot-reloads the whole shell.
- Panels are `components/Overlay.qml` (full-screen layer-shell window, namespace `desktop-panel`, a solid panel with nothing drawn behind it; with `solid: false`, `desktop-overlay`, for the glass of the Control Center; or `desktop-launcher` for the launcher, whose shadow must not be blurred; exclusive keyboard focus, Esc/backdrop click close) containing a centred `SolidCard` (dialog-style) or a `SidePanelCard` (the same at the top right). `SolidCard` draws the background, the shadow and the floating `PanelHeader`; Settings, with its two panes, draws its own.
- The dock is not a panel: `dock/DockWindow.qml` is a bottom `PanelWindow` (namespace `desktop-dock`, no exclusive zone, no keyboard focus) that stays mapped and switches its input `mask` between a reveal strip and the dock body; `services/Dock.qml` builds the items (pins from `~/.local/state/desktop-shell/dock.json` through `FileView` + `JsonAdapter`, falling back to `Config.dockPinned`; then `Hyprland.toplevels` grouped by `DesktopEntries.heuristicLookup`) and holds per-monitor requests, peeks, the open menu and keyboard mode. `dock/DockMenu.qml` is the context menu (on `components/MenuLayer.qml`, the full-screen Overlay layer shared with the tray and window menus, and built on the shared `components/PopupMenu.qml`, which the launcher pin menu also uses); `dock/DockKeyboard.qml` holds the keyboard after `Super + D`: a full-screen Overlay layer mapped only in keyboard mode, with exclusive focus and an input region that excludes the dock body, so an outside click ends keyboard mode and clicks on the dock still reach it (the dock window itself never takes focus: Qt replayed a stale hover on activation). Layout maths (resting offsets, magnification, drop slot, drag shifts) lives in `dock/DockModel.js` and is tested by `scripts/tests/tst_dock_model.qml` (qmltestrunner, run by `check.sh`). `services/Apps.qml` launches desktop entries for both the launcher and the dock, and records each launch in `launches.json` (coalesced writes, off with `Config.launcherHistory`); the launcher ranks matches and use with `services/LauncherRank.js`, tested by `scripts/tests/tst_launcher_rank.qml`.
- The end of the dock: `services/DockPlaces.qml` runs `dock_places.py watch` (GIO: the latest files of the folder, how many items are in `trash:///`) and gives `DockItems.js` the places after the apps. `dock/DockFan.qml` is the fan, a full-screen `MenuLayer` whose shape is in `DockFanModel.js`. The folder dialog is the portal's, asked by the helper. The dock window keeps the height of the largest dock: one that changed during a resize would move under the pointer. Singletons of `services/` are listed in its `qmldir`: a new one that is not there is "not defined".
- The bar (`bar/Bar.qml`) loads its widgets by id from `bar/widgets/` (`Registry.js`) into five sections, from the layout `services/BarLayout.qml` keeps; the layout maths (moves, the centred block) is `bar/BarLayoutModel.js`, tested by `scripts/tests/tst_bar_layout.qml`. Holding Super over a bar is seen by `config/binds.lua`, which sends `desktop-bar …` custom events that `BarLayout` reads from Hyprland's event socket ([bar](../features/bar.md#editing)).
- The Control Center (`controlcenter/Controls.qml`) is a fixed grid of pieces, each a `Card`: `PillPiece`, `CirclePiece`, `SliderPiece`, `MediaPiece`, and a `DetailsPiece` that unrolls under one. `Config.controlCenterModules` says which are there.
- Liquid glass has two sources. desktop-hypr (`plugins.lua`) bends what is behind a layer surface; `services/Glass.qml` says whether it is drawing, and `Theme.liquid` follows it: the surfaces are then clearer and draw `components/GlassEdge.qml` (lit edge and shadow) in place of a border. Inside a window of the shell, which the plugin cannot see into, `components/GlassLens.qml` bends a texture of the items under it (`Theme.lens`). Both take their look from the density of the theme (`GLASS_LOOKS` in `theme_core.py`, `components/GlassLook.js`). A surface is glass from an alpha of 0.26 and its shadow stays under that (`edge.frag`).
- An item with `solidPanel: true` (the window of Settings) tells the cards, fields and buttons on it to take the solid colours of the theme (`components/Panel.js`). A page there gets `covered`, the height of the floating header, and may offer `headerTabs`, `headerTab`, `showTab()`, `headerTitle`, `inDetails` and `goBack()`; one with `scrollsUnder` places its own first row below the header.

## Services ↔ Python helpers

Services spawn `python3 ~/.local/libexec/desktop/<helper>.py …` through Quickshell `Process`, with the path in a `readonly property string helper`.

| Pattern | Helpers | Protocol |
| --- | --- | --- |
| Long-lived watcher | `brightness.py watch`, `privacy.py watch`, `clipboard.py watch-*`, `recording.py` | One compact JSON document per line on stdout (`flush=True`), parsed by `SplitParser` |
| Two-way agent | `bluetooth_agent.py` | JSON lines on stdin (`pair`/`cancel`/`reply`) and stdout (`status`/`prompt`/`error`/`operation`) |
| One-shot | `theme.py` (apply/set/list/render; see Themes below), `calendar.py`, `brightness.py read/set`, `clipboard.py list/…`, `wallpaper.py`, `xwayland.py` (apply/status, `aseprite` launcher), `network.py` (details, profile, set, set-dns, set-ipv4, set-mac, add-hidden with the password on stdin, vpn/vpn-up/vpn-down, hotspot/hotspot-on/hotspot-off, tailscale/tailscale-up/tailscale-down, extras (one poll for VPN, hotspot and Tailscale), secret, copy-secret, qr) | One JSON document collected by `StdioCollector`; errors as `{"error": …}` or translated stderr |

Crashed watchers restart through a `Timer` whose `running` is `<enabled> && !process.running`. Long-lived commands start through `setpriv --pdeathsig TERM --`, so the kernel ends them with the shell even when the shell is killed or crashes (otherwise every restart left them running). Watchers wait on events where the kernel offers them: `brightness.py watch` polls `actual_brightness` for sysfs notifications, `privacy.py watch` uses inotify on `/dev/video*`. Treat argv and stdout formats as a byte-exact contract between QML and Python.

## Migrations

Stow links keep the repository's files current; state outside them (`~/.config/desktop/shell.json`, `~/.local/state`) is moved by one-shot scripts in `migrations/` (`YYYYMMDDhhmm-name.sh` or `.py`, [their rules](../../migrations/README.md)). `shell/.local/libexec/desktop/migrations.py run` runs the pending ones in order, as the user, with a marker each in `~/.local/state/dotfiles/migrations/`: at login (`desktop-session start`, before the theme is applied) and after a pull (`after_pull` in `install-tui.py`, which the updates panel's pull goes through). Exit 75 waits for the next run without an error; another exit stops the queue with a notification. A new install (no record and no desktop found) records every migration as done before its first step (`install_run.run_steps`).

## Root for operations from Settings

Settings runs system work without a terminal ([#37](https://github.com/angelobdev/dotfiles/issues/37)). `privileged.py run COMMAND…` asks for root once per operation:

1. It starts `pkexec /usr/local/libexec/dotfiles-desktop/root-broker SOCKET`. The polkit action is pkexec's own (`auth_admin`, no keep), and the prompt is the shell's polkit agent (`session/Authentication.qml`).
2. The broker is a root-owned copy of `scripts/privileged/root-broker`, written by the installer's `files` step (core profile). It is never a link, because pkexec must not run a file the desktop user can change. It binds `SOCKET` in a private `0700` directory of `/run/user/<uid>` and serves only the uid pkexec names (`PKEXEC_UID`, checked with `SO_PEERCRED`).
3. `COMMAND` runs as the desktop user with `shell/.local/libexec/desktop/root/` first in `PATH`. That directory holds a `sudo` shim: each `sudo …` of the installer, makepkg or hyprpm (which picks the first `sudo`, `doas` or `run0` in `PATH`) sends its argv, cwd and standard streams (as file descriptors) to the broker. The broker runs the command as root with sudo's clean environment and returns the status. `sudo -v`, `-n -v` and `-k` do nothing; `-u` is refused. Without `DESKTOP_ROOT_SOCKET`, the shim is the system's sudo.
4. When `COMMAND` ends, `privileged.py` closes the broker's standard input. The broker then stops what it still runs, removes the socket and exits. The broker also stops a command whose caller goes away.

The window is the operation: while it runs, another process of the same user could also connect, as with sudo's timestamp.

Operations Settings starts run detached, so a closed panel or a shell restart does not stop them. The plugin rebuild (`plugins.py rebuild`) and updates (`updates.py apply`) have their own runners. Profiles and agent installs go through `jobs.py run NAME [--root] [--title TEXT] -- COMMAND…`, which:

- keeps one run at a time per name (a lock);
- writes `~/.local/state/desktop-shell/jobs/NAME.json` and `NAME.log`;
- wraps the command in `privileged.py` with `--root`;
- ends with a notification titled TEXT.

`services/Job.qml` starts one and follows it, reading `jobs.py status NAME` when the file changes and every 2 s while it runs.

## Compositor plugins

desktop-hypr is built by hyprpm from the packaging in `scripts/hyprpm/`. `config/plugins.lua` guards every block (`local plugins = hl.plugin or {}`; `if plugins.X then … end`) so `--verify-config` and plugin-less startup work. Actions that need a plugin (screenshots) check `hl.plugin` at press time because plugins load after `hyprland.start`. `desktop-plugins reload` loads them only when they were built from the current packaging (`scripts/hyprpm/bundle.py` digest) for the installed Hyprland; otherwise, at startup with nothing loaded, it writes `{"wanted": …}` to `~/.local/state/dotfiles/plugin-rebuild.json`, or after an unverified compositor update it leaves them off. `services/Plugins.qml` watches that file: once the polkit agent is registered, it starts `plugins.py rebuild` detached. The rebuild holds a lock, runs `install-hypr-plugins.py` through `privileged.py`, writes its log next to the state, and records the result in the same file. It skips the prompt when nothing needs doing. Settings → System → Plugins (`panels/system/PluginsView.qml`) reads `plugins.py status` and cleans the build cache with `plugins.py clear-cache old|all`.

desktop-hypr (`native/desktop-hypr`) uses Hyprland's events, decorations and protocol objects, without function hooks. `decoration.cpp` decides who draws a title bar and answers the clients' xdg-decoration requests, where Hyprland always says "server side": a Qt 6 process that would find our decoration (read from `/proc/PID/maps`, `environ` and `root`) is told "client side" while its window floats, before its first frame. It also forwards the minimize and maximize requests. `bar.cpp` is the bar of the windows left. `touch.hpp` decides what the fingers on the touchscreen mean, without anything of Hyprland (`test_touch.cpp`), and `gestures.cpp` holds their touches back, gives them to the window or cancels them there, and moves the workspaces (Hyprland's own swipe, as wide as the screen) and the overview; the rest it asks the configuration for, `desktop_gesture(NAME, FINGERS)` in `input.lua`. It also takes the upward swipe of the touchpad from `hl.gesture`, which calls a function only once. The configuration knows what a loaded plugin does by `hl.plugin.desktop.version()` (2 has the gestures). `native/qt-title-bar` is the same bar as a Qt decoration plugin, compiled by `qt_title_bar.py`; it follows `title-bar.conf`, rendered with the theme, live. `test_title_bar.py` keeps the measures and colours of the two and of GTK equal.

Overview: `services/Overview.qml` holds the state and `overview/OverviewWindow.qml` draws it on each monitor, on the overlay layer (`desktop-overview`). A layer cannot show what is behind it, so it draws the desktop again: the wallpaper and a `ScreencopyView` of each window. All of it follows one number, `Overview.progress`, from the desktop as it is (0) to the overview (1); nothing moves before every window has its picture (about 40 ms), so the first frame looks like the screen it replaces. `open`, `close` and `toggle` animate the number; `follow DELTA` moves it from where the fingers found it, even halfway through an animation, and `release SPEED` lets go: a flick decides by its direction, the rest by the nearer end, and the animation starts as fast as the fingers were (`letGo()` in the model). desktop-hypr sends them. They arrive as Hyprland custom events (`hl.dsp.event("desktop-overview follow 0.4")`: no process per step) or through `desktop-shell overview`. The layout is `overview/OverviewModel.js`, without QML (`tst_overview_model.qml`). Hyprland ends the recording of a window that changes size, and Quickshell does not always say so: `overview/WindowPicture.qml` asks again until it has a picture.

Swipes from the edges of the touchscreen: `desktop-hypr` recognises the finger and sends `desktop-edge WHAT MONITOR ACTION [PIXELS]` as custom events; `services/EdgeSwipes.qml` holds the dock (`dock/DockWindow.qml`) or the panel (`components/Overlay.qml`, those with a `pullHeight`) under it. The name `Edges` is taken by Quickshell.

The swipe between the workspaces is Hyprland's own on the touchpad, and `desktop-hypr` drives the same one from the touchscreen. With each frame of it, also while the workspaces come to rest, the plugin sends `desktop-workspaces MONITOR FROM TO PART` (`-1` to `1` of the way), then `desktop-workspaces MONITOR end`. The pills of the bar (`bar/WorkspaceStrip.qml`) share their width and colour between the two workspaces by that number; without the plugin they animate once the workspace changes.

Screenshots: `services/Capture.qml` holds the state and `capture/CaptureWindow.qml` draws the editor on each monitor (`desktop-capture`, overlay layer). The layer opens transparent, without input or keyboard, so nothing on the screen changes until every monitor has its still `ScreencopyView`. Hyprland asks with the custom event `desktop-capture MODE`. Geometry and history are in `CaptureModel.js`, one drawn thing in `Mark.qml`. The file is rendered from the same scene with `cutout.frag`, which copies pixels without filtering; `capture.py` cuts it to size, saves, copies and announces it, or passes it to `desktop-area`.

## Installer

`scripts/install-desktop.py` is only the command line. The installer is in `scripts/install/`, one module per concern, each depending only on the ones before it:

| Module | Holds |
| --- | --- |
| `install_paths.py` | the repository, the manifest, the record and units file in `$XDG_STATE_HOME/dotfiles`, the session names |
| `install_plan.py` | the manifest's units, the plan (`load_plan`), hardware detection, `query` and the other questions about the system |
| `install_record.py` | `install.json` (load, save, `keep`, `recorded_profiles`) and the units file |
| `install_steps.py` | the install steps (`STEPS`): each one's pending, apply and remember |
| `install_pins.py` | newer pins for the manifest (`pins`, `newer_pin`, `apply_pin`) |
| `install_undo.py` | uninstall (`UNSTEPS`, `uninstall_plan`, `reconstruct`, `desktop_present`) |
| `install_removal.py` | removing profiles or parts (`PROFILE_UNSTEPS`, `removal_plan`) |
| `install_run.py` | `run_steps` and what is said around a run (preflight, notes, what to do afterwards) |
| `backend.py`, `fedora.py`, `arch.py` | the distribution: what `plan.distro` names |

The guided installer (`install-tui.py`) imports the same modules. Across modules a name is always written `module.name`, so a test that patches it in its module (`mock.patch.object(install_plan, 'query')`) reaches every caller. The tests also point `XDG_STATE_HOME` at a temporary folder before importing, so that a missed redirect cannot reach the real record.

## Stow packages

`scripts/stow.py` stows an explicit `PACKAGES` tuple with `--no-folding`: directories in `$HOME` are real, files are symlinks. A new file therefore does not exist in `$HOME` until `stow.py apply` runs. `.claude/`, `scripts/` and top-level files are never stowed.

## Themes

`theme.py` turns `themes/<id>/theme.json` plus `templates/*.tpl` (both under `~/.local/share/desktop/`, stowed from `shell/`) into `~/.local/state/desktop-theme/`. `theme.py` is the command line and the apply; the rest is in sibling modules it imports: `theme_paths.py` (every folder it reads or writes, which the tests redirect in one place), `theme_core.py` (theme files, palette, preferences, the current theme, rendering), `theme_apps.py` (btop, Herdr, VS Code, gsettings, the cursor), `theme_wallpapers.py` (sets, memory, downloads, thumbnails) and `theme_assets.py` (icon and cursor themes). Across modules a name is always written `module.name`, so a test that patches it in its module reaches every caller. The stowed application configs only reference those generated files and keep Graphite fallbacks (details in [configuration](../features/theming.md#themes)).

`scripts/tests/test_theme.py` (run by `check.sh`) renders Graphite and compares it with those fallbacks:
- `hyprlock.conf` and the qtXct `colors/desktop.conf`, byte for byte;
- the Kitty values, the `Theme.qml` JsonAdapter defaults and the `theme.lua` defaults.

A palette change in one place therefore fails the check until the fallback or the theme follows.

The empty desktop of each screen is `components/DesktopCatcher.qml`, a transparent `WlrLayer.Bottom` surface (over the wallpaper, under every window; it takes the keyboard only while icons are selected or renamed) that opens the launcher (`panels/Launcher.qml`, apps and commands) on that screen on a right click or long press; while the assistant console is open on that screen it takes no input and `ConsoleCatcher` takes the presses. Settings (`panels/SettingsPanel.qml`) hosts views that quick panels share: `panels/network/NetworkView.qml`, `bluetooth/BluetoothView.qml`, `displays/DisplayView.qml` and `audio/AudioView.qml` are shown both by their Control Center panel and by their Settings section; each runs scans and polling only while `shown`. The Theming panel, Settings → Appearance (`panels/theming/ThemingView.qml`), reads and changes all of this only through `services/Theming.qml`, which runs `theme.py` JSON commands (`list --details`, `wallpapers`, `fonts`, `icons`) and actions while the panel is open, and watches `selection.json` for the current wallpaper.

On it, `components/DesktopIcons.qml` draws the Desktop folder: `services/DesktopFiles.qml` runs `desktop_files.py watch` (GIO: names, icons, thumbnails, changes), `DesktopGrid.js` gives every file its cell. `config/showdesktop.lua` (`desktop_show`) sends each monitor with windows to an empty workspace named `desktop-<monitor>` rather than moving the windows, so tiles stay as they are; a name has no number, so the bar gives it no pill. App Exposé is `panels/WindowSwitcher.qml` opened with `desktop-shell switcher app`, which holds the keyboard itself instead of the submap of `Alt + Tab`.

Wallpapers: `theme.py` holds the per-theme sets (download with sha256 checks, memory in `~/.local/state/desktop-theme/wallpapers.json`, the next image) and applies images only through `wallpaper.py`, which stays the single place that converts and hands them to hyprpaper.
