# Hyprland plugins

[← README](../../README.md)

Configuration: [`plugins.lua`](../../hypr/.config/hypr/config/plugins.lua). Screenshot bindings are in [`binds.lua`](../../hypr/.config/hypr/config/binds.lua); touchpad gestures remain in `input.lua`.

## Installation

Verified builds: **Hyprland and hyprland-devel 0.57.2-5.fc45.x86_64** (0.57.2-4, 0.57.2-3, 0.57.2-2, 0.57.2-1 and 0.57.1-1 are still accepted), from the [`lionheartp/Hyprland`](https://copr.fedorainfracloud.org/coprs/lionheartp/Hyprland) COPR that the Hyprland wiki recommends for Fedora, and on Arch **hyprland 0.57.2-6** (0.57.2-5, 0.57.2-2, 0.57.2-1 and 0.57.1-1 are still accepted) from `extra`, which also holds the headers (compiled in a container; not yet loaded in an Arch session). The `plugins` profile of the [installer](installation.md#automated-installation) has the build tools and Hyprland's headers, and one part per plugin, today only `plugins.desktop-hypr`. `tablet` builds desktop-hypr too, for its touchscreen gestures, and the title bars come with it. Only the plugins of the installed parts are built (`bundle.selected()`), and the installer runs this step at the first login.

Without its part, what a plugin drives is not shown either. The installer writes its units to `~/.local/state/dotfiles/units`, which Hyprland (`config/installed.lua`) and the shell (`services/Installed.qml`) read:
- without `plugins.desktop-hypr` and `tablet`, no glass settings on the theme cards;
- without `plugins.desktop-hypr`, floating windows have no title bar of the desktop and Qt applications draw none (those that always draw their own keep it), and the minimize and maximize buttons of applications do nothing; Super + H, the dock and the window menus still minimize and restore.

An install from before that file has none, and shows everything. A part installed whose plugin is not loaded (a rebuild pending) keeps its keys, which say so when pressed. `hyprland-devel` has to stay installed on Fedora: the check at every login reads its version.

From a terminal in the Hyprland session, as a regular user:

```sh
cd ~/.dotfiles
./scripts/install-hypr-plugins.py
```

The script requests sudo for hyprpm's protected cache; confirm the local repository addition when hyprpm asks. Builds run as the user and may take several minutes initially. Verified builds are already cached on the development machine.

Packaging in [`scripts/hyprpm`](../../scripts/hyprpm) builds it from its source in [`native/desktop-hypr`](../../native/desktop-hypr). The script creates a local Git copy under `~/.local/share/dotfiles/hyprpm/`, registered with hyprpm as **dotfiles-desktop**. Enable/disable each plugin individually using its runtime name. No commit is created in the dotfiles repository.

## Fedora COPR adaptations

The installer checks that the session, installed binary, and `hyprland-devel` package (`hyprland` itself on Arch) match, then prepares hyprpm headers by copying the actual packaged headers, preserving `version.h` and the ABI. The cache remains root-owned at `/var/cache/hyprpm/$USER`; privileged operations are limited to this cache. Unlike the previous COPR, this build reports its real Git commit, so the ABI hash changes with each Hyprland release: after an update the installer resets the cache itself, at the next login, before anything is loaded (below).

desktop-hypr is this desktop's own plugin, compiled from the repository with make. Its bar began as [hyprbars](https://github.com/hyprwm/hyprland-plugins/tree/main/hyprbars), parts of its touch come from [hyprgrass](https://github.com/horriblename/hyprgrass), and its glass has the look of [Hyprglass](https://github.com/hyprnux/hyprglass); their BSD-3-Clause license goes to `~/.local/share/licenses/desktop-hypr`.

## Title bars

A floating window has one title bar, and whoever draws it, it looks the same: the measures of a GTK 4 header bar, the colours, the font and the button icons of the desktop theme. desktop-hypr decides who draws it:

| Window | Title bar |
| --- | --- |
| GTK, browsers, Electron, X11 windows that refuse decorations | their own, always: they never ask Hyprland for one |
| Qt 6 | their own, while they float: desktop-hypr asks for it, and the application draws `native/qt-title-bar` |
| The rest (Kitty, Qt 5, X11 applications, a Qt 6 application that brings its own Qt) | the one of the desktop, drawn by desktop-hypr |

Tiled windows have none, except the applications that always draw theirs.

The bar of Qt applications uses Qt's private interface, so it is compiled for the version of Qt installed: `qt_title_bar.py` does it at login, in a few seconds and only after Qt or the source changed, into `~/.local/share/dotfiles/qt-plugins`. It needs Qt's private headers (`qt6-qtbase-private-devel` on Fedora, in `qt6-base` on Arch). When the build is missing or does not match the Qt of an application, that application gets the bar of the desktop. Running applications follow a theme change at once.

To correct the choice for one application, in `~/.config/desktop/hypr.lua`:

```lua
hl.window_rule({
    name = "my-title-bar",
    match = { class = "^some-app$" },
    ["desktop:title_bar"] = "desktop", -- or "app", or "none"
})
```

desktop-hypr also carries out what applications ask with their own buttons. The minimize, which Hyprland 0.57.2 drops, is announced as `window.minimize`, as a taskbar request would be, and applications are told that windows can be minimized. A maximize or unmaximize asked for by a floating window is carried out when it differs from the window's state; on a tiled window it does nothing, since its tile is its place.

## Behavior

- **Glass:** desktop-hypr draws it as a blur of Hyprland's own, behind windows and the shell surfaces the `desktop-glass` blur rule covers (dock, Control Center, launcher, window switcher, notifications, OSD, menus, on-screen keyboard, password prompt; the other panels are solid, and the bar only gets the native blur). Its lens has a wide edge, sharper than the middle, that stretches what is behind without mirroring it (up to a refraction of 1; above it, the picture folds). It is drawn again only where something changes behind it. While something closes, its glass has no bent edge. Most themes have a restrained glass, in the light or dark tuning of their mode; the Glass themes a refractive one, whose numbers come from the density and the glass settings of the Theming panel ([theming](../features/theming.md#the-theming-panel)). A piece is glass from an alpha of 0.26, above the shadows. The bevel is on windows only: the shell draws the edge of its surfaces.
- **desktop-hypr:** a 46 px title bar on floating windows (above). Its buttons minimize, maximize and close, from left to right; dragging it moves the window and a double click maximizes it or gives it its size back. Windows are resized from their edges with the pointer (`resize_on_border`), the top edge above the bar included. Minimize, the dock and Alt + Tab are in [the interface guide](interface.md#floating-windows). It also reads the touchscreen, and the swipe of the touchpad that opens the overview ([gestures](../features/tablet-and-touch.md#gestures)); what a gesture does, when it is not to follow the fingers, is in `input.lua`.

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
- each plugin with its profile, and whether it is built and loaded;
- **Rebuild**, which is enabled when a rebuild has something to do that it can do now (nothing of an older build loaded; otherwise log out and back in), with the last result and the log;
- the build cache with its size: **Remove old builds** drops what no plugin would reuse, **Remove all…** asks first and makes the next rebuild compile everything.

The accepted package builds (Fedora's RPM, Arch's package) are in `scripts/hyprpm/bundle.py`. Arch is a rolling release: a Hyprland update arrives with the next `pacman -Syu`, and the plugins wait for it to be verified as on Fedora. A compositor update has to be checked, built and tested in an isolated session before changing that guard.

A change to the packaging (`build.py`, `hyprpm.toml` or the source of desktop-hypr) is rebuilt at the next login, as above. hyprpm always rebuilds the whole bundle, but `build.py` keeps each finished plugin in `~/.cache/dotfiles/hyprpm-build/<plugin>/<key>`. The key covers only the installed Hyprland build, the steps of `build()` and the plugin's source. Once a plugin is built, its older cache entries are deleted. `install-hypr-plugins.py` refuses to replace plugins that are loaded, because swapping one in a running compositor crashed it once ([troubleshooting](../development/verification-log.md#tablet-follow-ups-2026-10-30)); run in the session, it says to log in again. `bundle.py` is not part of the packaging digest, so accepting a Hyprland build rebuilds nothing by itself. To try a single plugin, replace its file with `install`, which leaves the running copy alone, and log in again.

A new touch on a window waits up to 40 ms for more fingers: three or more are a gesture and the window sees nothing, while one or two are replayed as soon as they lift or move past 12 px; two held still wait 400 ms, and then drag the window. Touches on the shell and on the lock screen do not wait. On a window whose client never asked for `wl_touch` (Kitty), one finger is the pointer: past 12 px it scrolls, otherwise it clicks.

The cache belongs to one ABI: with nothing loaded, the installer resets a cache built for another one, unless it also holds other hyprpm repositories, which would need their own rebuild; then it stops and names them.

To temporarily disable a plugin, for example:

```sh
hyprpm disable desktop-hypr
desktop-plugins reload
hyprctl reload
```

The installer reenables the plugins of the installed profiles (`bundle.selected()`; without an installer record, all). A different set is a different bundle digest, built at the next login like any packaging change; the full set keeps the digest it always had. Lua blocks are guarded so startup also works without plugins. Native Hyprland blur remains the fallback without it.

Isolated-session verification on 0.56 covered loading the `.so` files, parsing the actual Lua files, the hot corner, and rearming; on 0.57 see [troubleshooting](../development/verification-log.md#hyprland-057-2026-10-30). Additional checks used two virtual outputs, 2880×1800 at scale 1.667 and 1920×1080 at scale 1: the same hot corner opens/closes the overview, reserved space changes 38 → 0 → 38 only on the affected monitor, Physical gestures and selection on real displays still need confirmation during daily use.
