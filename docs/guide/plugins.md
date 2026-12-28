# Hyprland plugins

[← README](../../README.md)

Configuration: [`plugins.lua`](../../hypr/.config/hypr/config/plugins.lua). Screenshot bindings are in [`binds.lua`](../../hypr/.config/hypr/config/binds.lua); touchpad gestures remain in `input.lua`.

## Installation

Verified builds: **Hyprland and hyprland-devel 0.57.2-5.fc45.x86_64** (0.57.2-4, 0.57.2-3, 0.57.2-2, 0.57.2-1 and 0.57.1-1 are still accepted), from the [`lionheartp/Hyprland`](https://copr.fedorainfracloud.org/coprs/lionheartp/Hyprland) COPR that the Hyprland wiki recommends for Fedora, and on Arch **hyprland 0.57.2-5** (0.57.2-2, 0.57.2-1 and 0.57.1-1 are still accepted) from `extra`, which also holds the headers (compiled in a container; not yet loaded in an Arch session). The `plugins` profile of the [installer](installation.md#automated-installation) has the build tools and Hyprland's headers, and one part per plugin: `plugins.hyprspace`, `plugins.hyprglass`, `plugins.hyprcapture` and `plugins.hyprbars`. The last brings the CMake, Qt, OpenSSL, ICU, PipeWire and FFmpeg headers only HyprCapture needs (it builds its own OpenCV), with FFmpeg from RPM Fusion on Fedora. Hyprgrass comes with `tablet`. Only the plugins of the installed parts are built (`bundle.selected()`), and the installer runs this step at the first login.

Without its part, what a plugin drives is not shown either. The installer writes its units to `~/.local/state/dotfiles/units`, which Hyprland (`config/installed.lua`) and the shell (`services/Installed.qml`) read:
- without `plugins.hyprspace`, no overview corner on the bar, no Overview in the assist button, and no four-finger gesture in the hints;
- without `plugins.hyprcapture`, no screenshot keys (Super + Shift + S, Print) and no screenshot actions in the assist button;
- without `plugins.hyprglass`, no glass settings on the theme cards;
- without `plugins.hyprbars`, floating windows have no title bar of the desktop (applications that draw their own keep it), and the minimize and maximize buttons of GTK apps do nothing; Super + H, the dock and the window menus still minimize and restore.

An install from before that file has none, and shows everything. A part installed whose plugin is not loaded (a rebuild pending) keeps its keys, which say so when pressed. `hyprland-devel` has to stay installed on Fedora: the check at every login reads its version.

From a terminal in the Hyprland session, as a regular user:

```sh
cd ~/.dotfiles
./scripts/install-hypr-plugins.py
```

The script requests sudo for hyprpm's protected cache; confirm the local repository addition when hyprpm asks. Builds run as the user and may take several minutes initially. Verified builds are already cached on the development machine.

Packaging in [`scripts/hyprpm`](../../scripts/hyprpm) downloads the four original projects at the revisions below. The script creates a local Git copy under `~/.local/share/dotfiles/hyprpm/`, registered with hyprpm as **dotfiles-desktop**. Enable/disable each plugin individually using its runtime name. No commit is created in the dotfiles repository.

| Plugin / source | Pinned revision |
| --- | --- |
| [Hyprspace](https://github.com/KZDKM/Hyprspace) | `258b7b8bcea177e99da74946cf5cddd1dfe0e1ab` |
| [Hyprgrass](https://github.com/horriblename/hyprgrass) | `ea826d73c1c3e00e8332e11d90da10afbecdefbb` |
| [Hyprglass](https://github.com/hyprnux/hyprglass) | `11c0dd6a3f8ce7ecfb22471a67931244b24ce367` (v1.3.0) |
| [HyprCapture](https://github.com/gfhdhytghd/HyprCapture) | `654dac5b598c94a8e69d44d7c3194b9040825450` (v0.7.0) |
| [hyprbars](https://github.com/hyprwm/hyprland-plugins/tree/main/hyprbars) (hyprwm/hyprland-plugins) | `2e03a09a92ba8b0adcd2840a69d84ffc2174b886` |

## Fedora COPR adaptations

The installer checks that the session, installed binary, and `hyprland-devel` package (`hyprland` itself on Arch) match, then prepares hyprpm headers by copying the actual packaged headers, preserving `version.h` and the ABI. The cache remains root-owned at `/var/cache/hyprpm/$USER`; privileged operations are limited to this cache. Unlike the previous COPR, this build reports its real Git commit, so the ABI hash changes with each Hyprland release: after an update the installer resets the cache itself, at the next login, before anything is loaded (below).

The manifest uses runtime name **HyprCapture**, including capitalization, avoiding the upstream manifest mismatch. It installs the Qt helper `~/.local/bin/hyprcapture-ui` and licenses, OpenCV's included (HyprCapture links its own build of it). It does not install the optional TensorFlow/AEC microphone runtime: capture does not require it. HyprCapture does not load when its lock socket, `$XDG_RUNTIME_DIR/hypr/<instance>/hyprcapture-lock.sock`, would be 108 bytes or longer; with the usual `/run/user/<uid>` it is about 104. Quickshell recording continues to use wf-recorder.

hyprbars is one plugin of hyprwm's collection, built with make in its own folder; its BSD-3-Clause license goes to `~/.local/share/licenses/hyprbars`. A local patch, `hyprbars-title-bars.patch`, changes two things. A window gets a bar only when its client asked Hyprland for server-side decorations through xdg-decoration, which Hyprland always grants: Qt apps, Kitty, VS Code with its native title bar; GTK apps, browsers and Electron never ask and draw their own title bar, so no window has two. X11 windows get one unless they refuse decorations. And the minimize an application asks for (its own button, `xdg_toplevel.set_minimized`, an X11 iconify), which Hyprland 0.57.2 drops, is announced as `window.minimize`, as a taskbar request would be; a maximize or unmaximize asked for by a floating window is carried out when it differs from the window's state (the desktop suppresses maximize requests, which a tiled window has no room for). Hyprland hands on the opposite of the current state whatever the request, so the patch reads what the client actually asked: Kitty's restored "maximized" would otherwise have maximized every new floating Kitty.

## Behavior

- **Hyprspace:** overview through the top-left corner (a hover area of the bar that calls `desktop_overview` with `hyprctl eval`), a four-finger upward touchscreen swipe or the assist button. The same corner closes it on the next visit; no keyboard shortcut opens it, and `Esc` closes it. `affectStrut = false` prevents layout shifts; `hideTopLayers`/`hideOverlayLayers` exclude shell surfaces from previews.
- **Hyprgrass:** `hold_touches` keeps gesture touches away from apps, and `touch_as_pointer` (a local patch, below) lets one finger use apps that ignore touch. No edge swipes. Three fingers left / right step workspaces, up opens applications, down the Control Center, a three-finger long press shows or hides the assist button; four fingers left / right move the active window to the neighbouring workspace, up toggles the overview, down opens notifications; a two-finger long press then drag moves a window; a long press on a window border resizes. The full table is in [Tablet and touch](../features/tablet-and-touch.md#gestures). Gestures are registered again on every reload.
- **Hyprglass:** the theme's `glassStyle` picks the preset. Most themes use `desktop`, based on `subtle`, with moderate blur, the theme tint, and light refraction; its light or dark tuning follows the theme mode (`mode` in the rendered `hyprland.lua`). It glasses the same shell surfaces the `desktop-glass` blur rule covers (dock, Control Center, launcher, window switcher, notifications, OSD, menus, on-screen keyboard, password prompt; the other panels are solid); the bar has no background and only gets the native blur. Center distortion and chromatic aberration are zero. `layers.force_live_resample` is on and `windows.background_cache` is off: hyprglass's own change detection never noticed a window changing behind the glass, so an open panel, the assistant console or any translucent terminal showed a frozen copy of the video or text behind it. Layer glass is now re-rendered and window glass re-sampled every frame while glass is on screen, at some GPU cost. Fully opaque applications stay opaque; translucent surfaces receive the effect. Quickshell panel namespaces are explicit; the alpha threshold excludes the transparent area around panels. A backgroundless top bar is not filtered over text alone. The Glass themes use `liquid` instead: frosted glass whose edge bends what is behind it (`refraction_strength` 0.8 over 13 px, `refraction_flow` 1) with a touch of dispersion (0.3), around a flat center. Blur, brightness and the light on the edge follow the density of the theme, for its dark or light mode. A 1.5 px bevel is on windows only: shell surfaces use `liquid-surface`, the same preset without the bevel and the tint, as the shell draws their edge. It is applied with `mask_mode = "contour"`, so every card, toast and menu inside a layer gets its own rim, from an alpha of 0.26 (the shadows are below it). Settings (`desktop-settings`) is solid and left out. Translucent windows such as Kitty get the same look. These are the defaults: the Theming panel's glass settings change density, refraction, dispersion, rim width and depth, reflection, highlight, bevel and grain per theme ([theming](../features/theming.md#the-theming-panel)).
- **hyprbars:** a 32 px title bar in the colours of a GTK header bar (`titleBar`, `titleText`, `titleButton` and `titleFont` in the rendered `hyprland.lua`) on floating windows only: a rule hides it on tiled ones, and it follows the window when it floats or tiles again. Its buttons minimize, maximize and close, from left to right; dragging it moves the window and a double click maximizes it or gives it its size back. Windows are resized from their edges with the pointer (`resize_on_border`), the top edge above the bar included. Minimize, the dock and Alt + Tab are in [the interface guide](interface.md#floating-windows).
- **HyprCapture:** `Super + Shift + S` / `Print` selects an area; `Super + Shift + Alt + S` / `Alt + Print` captures the current monitor. All four bindings use `open_editor()`. PNGs are saved to the XDG Pictures directory under `Screenshots`, copied to the clipboard, and announced with a system notification. `overlay_scope = "focus"` allows selection across monitors. The current configuration assigns no separate shortcut to direct capture or the active window.

`BarVisibility.qml` uses the small `bar_visibility.py` helper to observe `desktop-bar` surface alpha through Hyprland's local IPC socket (one process, output only on state changes). It checks every 2 s at rest and every 100 ms while a bar is hidden or for 4 s after a wake-up: the hot corner, the assist button and the four-finger swipe (through `desktop-shell overview`) wake it before opening the overview, so the bar still goes at once. When Hyprspace makes these surfaces invisible, Quickshell sets the exclusive zone and input region to zero on the affected monitor. The surface stays mapped: Hyprspace can restore its alpha on closing. The bar then reserves 38 px again. Disconnection restores normal behavior.

The [interface guide](interface.md) lists bindings and gestures.

## Verification and updates

```sh
hyprpm list
hyprctl plugin list
hyprctl configerrors
desktop-plugins reload
```

`desktop-plugins reload` runs automatically at Hyprland startup, before any plugin is loaded. It compares the package build (`rpm` on Fedora, `pacman` on Arch), ABI and running binary with the last build, and the packaging in `scripts/hyprpm` with the one hyprpm built from:

- **Both match**: it loads the plugins.
- **The packaging changed, or Hyprland was updated to a [verified build](#installation)**: it does not load the old plugins. It asks for a rebuild and sends a notification. As soon as the shell's polkit agent is up, the shell runs the rebuild in the background (`plugins.py rebuild`): one password or fingerprint prompt (the [root broker](../development/architecture.md#root-for-operations-from-settings)), then `install-hypr-plugins.py`. With nothing loaded, that script replaces them whole (`hyprpm remove`, and for a new ABI a reset of `/var/cache/hyprpm/$USER`), builds (from the build cache where it can, see below), and loads them. A notification gives the result, and **Settings → System → Plugins** shows the progress and the log. If it stops or the prompt is dismissed, the session goes on without plugins: **Rebuild** in that tab tries again, and so does the next login.
- **A rebuild stopped halfway** (offline, the prompt dismissed, a plugin that failed to build): hyprpm's repository is gone or marks a plugin as failed, so every login asks again until a build finishes.
- **Hyprland was updated to a build the pins were not verified against**: it shows a notification, and the session runs without plugins until the pins are checked and the build is added to `VERIFIED` in `scripts/hyprpm/bundle.py`.
- **`hyprland` and `hyprland-devel` have different versions** (an update that stopped halfway, Fedora only): it shows a notification and loads nothing; finish the update (`sudo dnf upgrade`) and log in again.

The guided installer shows which of these applies on its first screen, and so does **Settings → System → Plugins**:

- the state of the bundle and the Hyprland build it was verified against;
- each plugin with its pin and profile, and whether it is built and loaded;
- **Rebuild**, which is enabled when a rebuild has something to do that it can do now (nothing of an older build loaded; otherwise log out and back in), with the last result and the log;
- the build cache with its size: **Remove old builds** drops what no plugin would reuse, **Remove all…** asks first and makes the next rebuild compile everything.

Pins are intentionally explicit in `scripts/hyprpm/build.py`, the accepted package builds (Fedora's RPM, Arch's package) in `scripts/hyprpm/bundle.py`. Arch is a rolling release: a Hyprland update arrives with the next `pacman -Syu`, and the plugins wait for it to be verified as on Fedora. Compositor updates require compatible revisions to be checked, rebuilt, and tested in an isolated session before changing that guard. `hyprpm update` on the local packaging retains pins; it does not automatically select new upstream revisions.

A change to the packaging (`build.py`, `hyprpm.toml` or the patch) is rebuilt at the next login, as above. hyprpm always rebuilds the whole bundle, but `build.py` keeps each finished plugin in `~/.cache/dotfiles/hyprpm-build/<plugin>/<key>`. The key covers only the installed Hyprland build, that plugin's pin, the steps of `build()` and, for Hyprgrass, its patch. So moving one pin compiles only that plugin, and the others are copied from the cache. Once a plugin is built, its older cache entries are deleted. `install-hypr-plugins.py` refuses to replace plugins that are loaded, because swapping hyprgrass in a running compositor crashed it once ([troubleshooting](../development/verification-log.md#tablet-follow-ups-2026-10-30)); run in the session, it says to log in again. `bundle.py` is not part of the packaging digest, so accepting a Hyprland build rebuilds nothing by itself. To try a single plugin, replace its file with `install`, which leaves the running copy alone, and log in again.

Holding touches is upstream since the pinned commit ([hyprgrass #433](https://github.com/horriblename/hyprgrass/pull/433)), and `plugins.lua` sets `hold_touches = true`. A new touch on a window waits up to 40 ms (`hold_touches_delay`) for more fingers: three or more claim the sequence and the window sees nothing, while one or two are replayed as soon as they lift or move past 12 px; two fingers held still wait for the long press timer, which claims them for a two-finger long press or hands them to the window. Touches on Overlay and Top layer surfaces and on the lock screen are not held.

`build.py` applies `scripts/hyprpm/hyprgrass-touch-as-pointer.patch` on top: `touch_as_pointer`, which `plugins.lua` turns on. On a window whose client never asked for `wl_touch` (Kitty), one finger stands in for the pointer: past 12 px it sends axis events (source `finger`), otherwise its lift is a left click; a second finger or a recognised gesture ends this, and shell surfaces and the lock screen are left alone. It was proposed upstream as [hyprgrass #435](https://github.com/horriblename/hyprgrass/pull/435) and closed there, since the maintainer wants it in Hyprland itself, so it stays a local patch. The patch is part of the bundle and of its digest, so when the Hyprgrass pin moves it must be rebased with it. The cache belongs to one ABI: with nothing loaded, the installer resets a cache built for another one, unless it also holds other hyprpm repositories, which would need their own rebuild; then it stops and names them.

To temporarily disable a plugin, for example:

```sh
hyprpm disable hyprglass
desktop-plugins reload
hyprctl reload
```

The installer reenables the plugins of the installed profiles: all four with `tablet`, the three others without it, since Hyprgrass is for a touchscreen (`bundle.selected()`; without an installer record, all four). A different set is a different bundle digest, built at the next login like any packaging change; the full set keeps the digest it always had. Lua blocks are guarded so startup also works without plugins. Native Hyprland blur remains the fallback when Hyprglass is disabled.

Main-session installation is complete: all four plugins are enabled in hyprpm and loaded in Hyprland; `desktop-plugins reload` and `hyprctl configerrors` pass without errors.

Isolated-session verification on 0.56 covered loading the `.so` files, parsing the actual Lua files, the hot corner, rearming, and capturing the test monitor; on 0.57 see [troubleshooting](../development/verification-log.md#hyprland-057-2026-10-30). Additional checks used two virtual outputs, 2880×1800 at scale 1.667 and 1920×1080 at scale 1: the same hot corner opens/closes the overview, reserved space changes 38 → 0 → 38 only on the affected monitor, HyprCapture overlays work on both, PNGs have native resolutions, and the editor toolbar is visible on the fractional-scale display. Physical gestures and selection on real displays still need confirmation during daily use.
