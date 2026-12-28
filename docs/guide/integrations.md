# Session and integrations

[← README](../../README.md)

## Lock, idle, and suspend

`Super + L` and the power panel run `desktop-power lock`, which starts hyprlock with mandatory authentication (`--grace 0`) and serializes requests. PAM uses `/etc/pam.d/hyprlock` from the Fedora package.

| Idle time | Action |
| --- | --- |
| 5 minutes | Lock session |
| 10 minutes | Turn off displays (DPMS) |
| 30 minutes | Suspend |

Customize `hypridle/.config/hypr/hypridle.conf`. The daemon respects application inhibitors, Wayland and logind ones (`ignore_wayland_inhibit` and `ignore_systemd_inhibit` stay off). **Keep awake** in the Control Center inhibits automatic locking, DPMS, and suspend through a logind idle inhibitor (`systemd-inhibit --what=idle`, listed as `Desktop` in `systemd-inhibit --list`) that the shell runs while it is on; it continues working when the panel closes and goes with the shell. It replaced Quickshell's Wayland `IdleInhibitor` on the bars, which crashed the shell on every exit or restart with the inhibitor active. Manual actions remain available. The toggle is kept across shell restarts and logins (`Super + Ctrl + K` switches it too); its configurable module is `idle`. `inhibit_sleep = 3` makes logind wait for the Wayland session-locked signal before sleeping, including with the custom wrapper. `before_sleep_cmd` covers external requests and lid closure when logind maps it to suspend. With another monitor on, closing the lid does not suspend (logind's `HandleLidSwitchDocked=ignore`): the internal display turns off and its workspaces move to the other monitors, and it comes back when the lid opens or the last other monitor is unplugged (`tablet.lua`, `M.lid` in `local.lua`). Displays turn back on after resume. `desktop-power suspend` refuses to proceed if hypridle is not running.

Hyprlock uses **native, parallel** fingerprint authentication through fprintd while retaining PAM/password; in tablet mode `desktop-power` turns its fingerprint unlock off, as the folded screen covers the reader. System PAM files are not modified, unless the optional `scripts/tablet-auth.sh install` is run: it selects the authselect profile `custom/desktop-tablet`, which skips `pam_fprintd` in tablet mode for every service that includes `system-auth` (sudo, polkit, hyprlock through `login`); see [Installation](installation.md#tablet-mode-sign-in-without-the-fingerprint-reader). The layout places clock/date at the top and user, password, fingerprint status, and keyboard layout at the bottom, with the shell's graphite palette. This machine already has the Synaptics reader and right index finger enrolled; for another user, use `fprintd-list "$USER"` and, if needed, `fprintd-enroll`, or **Settings → Privacy → Fingerprint**: the enrolled fingers with **Remove** (a second press confirms), and **Add** with the finger to enroll, which asks for your password (polkit) and then follows each touch of the reader with a bar of the touches still needed; **Cancel** stops it, and a finger already enrolled or a reader in use says so (`fingerprint.py`, through fprintd's D-Bus API). Password authentication remains available without a reader.

GDM asks for the password at the first sign-in after boot, even with a fingerprint enrolled: GNOME Shell 51 offers the fingerprint only to reauthenticate (`_connectFingerprintManager` returns early unless `reauthenticationOnly`), not to start a session. The password also unlocks the oo7 keyring through `pam_oo7`, so no keyring prompt follows. After that, hyprlock and sudo take the fingerprint, and the polkit prompt takes either one (below).

The polkit prompt (`pkexec` and everything else that asks polkit) tries the fingerprint first, and the password after it. With the `hardware` profile, the installer writes its own `/etc/pam.d/polkit-1` (`scripts/privileged/polkit-1.fedora` or `.arch`); sudo, GDM and hyprlock keep `system-auth`.

- **Fingerprint:** `pam_exec` runs `/usr/local/libexec/desktop-fingerprint`, which asks `fprintd-verify` for a finger, and the prompt shows a square with a fingerprint.
- **Password:** the stack moves on to it after three scans that do not match, after 30 seconds, or as soon as you enter one. **Use password** (or just typing) turns the square into the password field, and **Use fingerprint** turns it back: the reader waits under both, so a finger works while the field shows too. `Enter` creates `$XDG_RUNTIME_DIR/desktop-shell/polkit-password`, which the step looks for: the reader stops and the password goes to PAM. The file is removed as soon as PAM asks, so a wrong password starts over with the reader. Once the reader gave up, **Use fingerprint** is gone until then.
- **Tablet mode:** the stack skips the reader, which the screen covers.

Without an enrolled finger, without a reader, or without this stack, the password comes at once. `Esc` or a click outside cancels. The box is yellow while a finger is on the reader or a password is checked and green for half a second once a finger or a password is accepted (the app goes on at once); after a finger that does not match or a wrong password it shakes and turns red, and asks again. The line at the bottom of the screen is the request in polkit's words: read it before you agree. On Arch, `pam_faillock` still counts wrong passwords, and the fingerprint is not counted. The field names the account when the password is not yours, and there is a choice when polkit lists several administrators; the fingerprint is offered only for the account of the session.

The hyprlock configuration was tested in a nested Hyprland session: PAM initialization, rendering, and `onLockLocked` confirmation succeeded; the newer headless test also confirms reader acquisition and right-index verification startup. Successful biometric authentication requires a physical finger test. Password unlock, lid closure (with and without an external monitor), and resume still need testing on the machine; the nested test does not exercise these hardware paths.

## XWayland

`hypr/.config/hypr/config/xwayland.lua` explicitly enables Fedora's XWayland server. `force_zero_scaling = true` renders X11 surfaces at 1:1 to avoid compositor upscaling blur on HiDPI screens. Qt uses `wayland;xcb` and GTK `wayland,x11,*`, with `DISPLAY` imported into the D-Bus/systemd environment at login. Native applications use Wayland; X11 applications use the bridge without a separate X desktop.

X11 applications therefore draw in physical pixels and must scale themselves. `desktop-xwayland apply` (run by `desktop-session start` and again whenever a monitor is added or removed) sets X resources from the focused monitor's scale: `Xft.dpi` = 96 × scale (160 at 1.667), `Xcursor.theme` = the GNOME cursor theme (`default` is resolved to the theme it inherits, Adwaita, because X clients otherwise fell back to the server's blocky arrow), and `Xcursor.size` = 24 × scale (40). Qt, GTK, and Chromium/Electron clients on X11 then match Wayland windows in text and widget size, and the pointer looks the same over both. `XCURSOR_SIZE` is no longer exported globally, because it overrides the X resource; Wayland clients keep 24 logical pixels through `HYPRCURSOR_SIZE` and GNOME settings. `desktop-xwayland status` prints the resources and the focused monitor.

X11 has one scale for all windows. With a mixed setup (built-in panel at 1.667, external display at 1), the profile follows the monitor focused when it is applied; run `desktop-xwayland apply` with the other monitor focused and restart the X11 application to switch. Applications already running keep the values they read at startup. Applications that only scale by whole numbers cannot match 1.667 exactly.

### Blurred text on fractional-scale displays

The reported ChatGPT and Nautilus windows were both XWayland on the eDP monitor at scale 1.667. Nautilus had `GDK_BACKEND=x11`; ChatGPT had started without Wayland display variables. Scaling X11 surfaces can blur text ([Hyprland documentation](https://wiki.hypr.land/configuring/extra/xwayland/)). Isolated instances of both applications were verified as native Wayland without changing CSS, fonts, or monitor scale.

`hypr/.config/hypr/config/session.lua` sets `GDK_BACKEND=wayland,x11,*`, and `desktop-session start` exports it with `QT_QPA_PLATFORM` to the service and D-Bus activation environment, so Nautilus starts native from its own desktop entry, D-Bus activation included (the former `org.gnome.Nautilus.desktop` override was dropped on 2026-11-04). These overrides require a Wayland session.

**Completely close and reopen applications** to apply the backend: opening a new window from an existing X11 process is insufficient. User instances were not terminated during verification. Check the `xwayland` field in `hyprctl -j clients`: `false` indicates a native window. XWayland surfaces now use 1:1 rendering; native Wayland windows retain per-monitor scaling. Inactive window opacity remains 0.92 and can reduce contrast even with native rendering.

### Aseprite

Aseprite (Steam build, X11 only) scales its interface by whole numbers, and under XWayland it draws in physical pixels, so its own 200% looks like about 120% on the 1.667 panel. `desktop-aseprite` sets `screen_scale` in `~/.config/aseprite/aseprite.ini` to 200% × the focused monitor's scale, rounded, before starting it: 3 on the built-in panel (about 1.8 logical pixels per UI pixel), 2 on an unscaled external display. Prefix the launch option with `DESKTOP_ASEPRITE_SCALE=1.5` (or another base) for a different size. The rest of the file is left untouched. Set it once as Aseprite's Steam launch option (Library → Aseprite → Properties → Launch options):

```text
/home/<user>/.local/bin/desktop-aseprite %command%
```

With your user name in place of `<user>`: Steam needs the full path.

Both the Steam library and the app-menu entry (which goes through Steam) then use it. Without the launch option, `desktop-xwayland apply` (session start, monitor hotplug) also writes the same value whenever `aseprite.ini` exists, so Aseprite follows the X11 profile; Aseprite saves its in-memory value when it quits, so a change made while it runs applies after the next apply or launch. Aseprite does not rescale when its window moves to another monitor; quit and start it on the target monitor. Whole numbers are the only crisp option, so the result is close to, not exactly, the chosen base. Aseprite's own pixel cursor is multiplied by `screen_scale` (huge at 3), so the wrapper also turns on `[cursor] use_native_cursor` when it is not set: the native cursor is the X theme cursor, already sized by `Xcursor.size`, and matches the rest of the desktop. An explicit choice in Aseprite's Preferences is kept.

## AI assistant

See [AI assistant](../features/ai-assistant.md).

## Steam and gamescope

The RPM Steam client (the `gaming` profile) currently uses XWayland. The launcher described here is the optional `steam-hidpi` Stow package (the `gaming.steam-hidpi` part of the `gaming` profile, or `./scripts/stow.py apply --with steam-hidpi`); without it Steam starts from its own entry, with its own scaling. On the built-in 2880×1800 display at scale 1.667, compositor upscaling softened its text. XWayland now renders at 1:1. `desktop-steam` selects the focused monitor's scale, with per-monitor preferences from `~/.config/desktop/steam.json` (`monitorScales`). Without an entry Steam uses the monitor's own scale (1.667 on the built-in eDP-1, 1 on an unscaled external display), matching Wayland applications; the CEF renderer accepts fractional values. Add `"eDP-1": 2` to `monitorScales` for a larger interface (the previous default). `desktop-steam` also drops a session `XCURSOR_SIZE` so Steam uses the scaled X cursor resource. The local `steam.desktop` override routes the app menu, Steam links, and desktop actions through this wrapper. The desktop entry uses `/home/angelo/.local/bin/desktop-steam`; update that path for another user. The launcher adds `~/.local/bin` to Steam's PATH so games can find the gamescope wrapper. Direct `/usr/bin/steam` invocations bypass the wrapper.

**Exit Steam completely, including its tray process, then reopen it from the app menu** to apply the change. A running client receives requests without changing its startup scale. Steam does not dynamically rescale when moved between differently scaled monitors: exit and relaunch on the desired monitor. An explicit `-forcedesktopscaling` argument takes precedence; `DESKTOP_STEAM_SCALE=1.5 desktop-steam` provides a manual override. Outside Hyprland, Steam's normal automatic scaling is retained unless an override is supplied. No global GTK/Qt scaling variables or Electron flags are applied.

The installed client build 1788652215 ignored the legacy `-forcedesktopscaling` argument and `STEAM_FORCE_DESKTOPUI_SCALING` for visible desktop scaling, even with Steam's HiDPI switch enabled. `rendererScaling: true` in `steam.json` enables a small local CEF initialization workaround. The launcher compiles `steam-scale.c` once into `~/.cache/desktop/steam-ui/` (requires `cc`, provided by Fedora's `gcc` package). A dedicated runtime entry point loads it only in `steamwebhelper`; the Steam client and games do not receive the library through `LD_PRELOAD`. Original Steam scripts and binaries are not edited. The legacy controls remain for compatibility with other builds.

The workaround calls the renderer's existing scale API after successful initialization, producing larger text rendered at the target resolution. It depends on Steam's current runtime entry-point convention and CEF API; check it after client updates. Set `rendererScaling` to `false` and completely exit/reopen Steam to disable it. An unknown CEF scale symbol leaves the normal renderer unchanged. The approach was investigated using the [steam-hidpi-shim documentation](https://github.com/katerinakosac51-creator/steam-hidpi-shim); this repository keeps its own small implementation and limits loading to the web-helper runtime.

Gamescope is optional **per game**, leaving the regular Steam client outside it. Install `gamescope` with DNF; the Intel GPU also needs Mesa Vulkan drivers, including i686 drivers for 32-bit games. This machine already has both architectures. In **Game → Properties → General → Launch Options**, use one of:

```sh
# Native physical output/render resolution of the focused Hyprland monitor:
desktop-gamescope -- %command%
# Lower internal resolution, FSR 1 upscaling, and a 60 FPS limit on this 16:10 display:
desktop-gamescope --render 1920x1200 --fsr --fps 60 -- %command%
# Explicit output dimensions or a window rather than fullscreen:
desktop-gamescope --output 1920x1080 --windowed -- %command%
```

The wrapper uses gamescope's Wayland backend. It distinguishes physical pixels from Hyprland logical geometry, handles rotated outputs, defaults to native rendering without an FPS cap, and forwards the game command without shell evaluation. Focus the intended monitor before launching; normal Hyprland window rules still determine placement. `--output` changes dimensions, not the selected monitor. Keep render/output aspect ratios aligned to avoid unwanted bars. FSR 1 is spatial upscaling; lower resolutions trade detail for GPU workload. When Steam was started before the launcher PATH update, use the absolute `/home/angelo/.local/bin/desktop-gamescope` path in launch options or exit and reopen Steam. Remove the launch option to run the game normally. HDR, frame generation, driver overrides, and a separate gamescope login session are not enabled.

References: [Hyprland XWayland scaling](https://wiki.hypr.land/configuring/extra/xwayland/), [Valve Steam scaling discussion](https://github.com/ValveSoftware/steam-for-linux/issues/5460), [Valve gamescope options and per-game examples](https://github.com/ValveSoftware/gamescope#examples).

## Electron, portals, and screen sharing

Modern applications choose Wayland through `XDG_SESSION_TYPE=wayland`. The session also sets `XDG_CURRENT_DESKTOP=Hyprland`, `SDL_VIDEODRIVER=wayland,x11` (games with an SDL2 that lacks the Wayland driver fall back to XWayland) and `CLUTTER_BACKEND=wayland`; `desktop-session start` imports them, with the display, Qt, cursor and assistant variables, into D-Bus/systemd in one call. For Electron applications requiring an explicit choice:

```sh
desktop-electron code                  # --ozone-platform=wayland
desktop-electron --x11 code            # XWayland fallback
```

For everyday launches (launcher, dock, Super + Space), `electron.py apply` (run by `desktop-session start`) writes `~/.local/share/applications/<id>.desktop` for every desktop ID in `~/.config/desktop/electron-apps.conf` (VS Code): the app's entry with the flags of `~/.config/electron-flags.conf` right after the program on each `Exec` line, older spellings of the same switches replaced. The flags are native Wayland (`--ozone-platform-hint=auto`) and text fields reported to the compositor (`--enable-wayland-ime --wayland-text-input-version=3`), so the on-screen keyboard opens by itself in tablet mode; with them the VS Code command palette activated the input method. The last flag, `--password-store=gnome-libsecret`, stores secrets in the Secret Service: Chromium and VS Code pick a keyring only on GNOME, KDE and a few other desktops they recognise, not under `XDG_CURRENT_DESKTOP=Hyprland`, so without it VS Code reports that *an OS keyring couldn't be identified* and offers weaker encryption. oo7 is unlocked at sign-in (above), so no password prompt follows. A `code` started from a terminal while no VS Code window is open bypasses the desktop entry; `"password-store": "gnome-libsecret"` in `~/.vscode/argv.json` covers that launch too (the file belongs to VS Code, which writes its crash-reporter ID there, so it is not part of the repository). A system entry is copied (the copy keeps the ID and shadows it); an entry that exists only in the user directory is updated in place; a user entry that is a link (from a Stow package) is left alone, so a generated copy never replaces a Stow link, and that entry carries the same flags itself; Flatpak apps are left out. `electron.py status` shows each app's source and whether its entry is current. 1Password is listed but commented out, to keep its quick access and system integration on their defaults.

When 1Password is installed, `desktop-session start` starts it in the tray without its window (`1password --silent`), so browser fill-in, its SSH agent and Quick Access work from the start. It does not when 1Password already runs, or when its own **Start at login** setting is on and systemd starts that autostart entry (a uwsm session); without uwsm there is no XDG autostart, so the session starts it either way. The tray belongs to the shell, and 1Password (Electron) shows its icon only to the shell it found at start, so `desktop-shell restart` starts a running 1Password again once the new shell is up, unless one of its windows is open; after a shell crash, start it again yourself.

The apps chosen for the [global menu](../features/bar.md#global-menu) of the bar (`~/.config/desktop/global-menu-apps.conf`) start under X11 instead, while the `globalMenu` widget is on a bar: their entries get `--ozone-platform=x11` in place of the Wayland flags (the keyring flag stays), and go back to them, or away when they were made only for it, once the widget leaves the bar. The shell runs `globalmenu.py apply` (which runs `electron.py apply`) when the widget or the choice changes.

Close application instances first: an existing process may receive the new-window request while retaining its backend. The wrapper does not modify application launchers or add obsolete Electron variables. The repository separately supplies the desktop overrides described above. VS Code was tested with temporary profiles on both backends; existing VS Code and Zen windows were native Wayland. Electron applications with old or custom Chromium versions may have their own limitations.

`portals/.config/xdg-desktop-portal/hyprland-portals.conf` selects Hyprland for ScreenCast, Screenshot, GlobalShortcuts, and InputCapture, oo7 for Secret with gnome-keyring as the fallback (Flatpak apps keep passwords there; Fedora 45 replaces gnome-keyring with oo7), with GTK for FileChooser, Settings, and fallback. The GTK file chooser opens as a floating, centered dialog (half the monitor wide, 60% high; the `portal-file-chooser` rule in `rules.lua`). PipeWire carries video. `desktop-session start` also imports `~/.local/bin` into the service PATH and starts portals **after** importing the environment; it does not automatically restart them during active sharing.

Sharing requests open the **Quickshell** picker (`share.qml`), with displays, windows, search, and keyboard navigation. Select a source and Share; Esc/Cancel denies the request. Window IDs come from the portal rather than Hyprland addresses. `hypr/.config/hypr/xdph.conf` configures `desktop-portal-picker`, a maximum of 60 fps, and nonpersistent consent by default. The GTK fallback is a system backend with no persistent applet.

After installation or backend changes, stop sharing, run `desktop-session start`, then `systemctl --user restart xdg-desktop-portal-hyprland xdg-desktop-portal-gtk xdg-desktop-portal`. Restart open browsers/applications if needed. For diagnostics:

```sh
systemctl --user status xdg-desktop-portal-hyprland xdg-desktop-portal
journalctl --user -b -u xdg-desktop-portal-hyprland -u xdg-desktop-portal
```

The isolated test completed CreateSession/SelectSources/Start and received five real PipeWire frames from a test window through the QML picker. End-to-end testing in the specific calling web app in Zen remains manual: start sharing, verify the display/window, and stop sharing from the application.

## System updates

`desktop-updates.timer` (a systemd user timer from the `shell` package, started by `desktop-session start`) runs `desktop-updates check` 5 minutes after login and at 0, 6, 12 and 18 o'clock (wall-clock time, so a laptop that sleeps a lot still checks, and a check missed while asleep runs at resume), at low priority: `updates.py` asks `dnf repoquery --refresh --upgrades` (on Arch `checkupdates`, which syncs a copy of the databases as the user) and `flatpak remote-ls --updates`, fetches this repository (a `git fetch` of its remote, to compare with `origin/stable` (the latest release; `origin/develop` for a maintainer), that never asks for a password: an SSH remote needs a key the agent already holds) and writes `~/.local/state/desktop-shell/updates.json` (`checked`, `packages`, `flatpaks`, `repository` with the upstream, how many commits the clone is behind and ahead, local changes, the new commits and, for a release [without a trusted signature](../development/releasing.md#what-a-computer-checks), `refused`, `compositor`, `errors`). A clone without an upstream branch (a local branch never pushed) has no repository line. A source that fails is reported as an error, not as "no updates": it keeps the list of its last successful check, and one more check follows 30 minutes later (`desktop-updates-retry`, a transient timer). `journalctl --user -u desktop-updates` has the runs; `systemctl --user list-timers` the next one.

While there are updates, an icon with their number shows in the bar (the new commits of the repository count as one); a notification announces updates that the previous check did not have, new commits included (a click opens the panel). The panel (`desktop-shell toggle updates`, and Settings → System → Updates) lists the packages and Flatpak apps with their versions and the new commits of the repository, and says when the clone has commits of its own or local changes, which the updates screen does not pull over, when the last check ran and any errors, with **Check now** and **Update**. Each section has a switch that keeps it in or out of the next update. The repository's switch shows only when it can be fast-forwarded.

**Update** applies the switched-on sections in the background, with no terminal (`desktop-updates apply system,flatpak,repository`). It runs the same apply as the [updates screen](installation.md#checking-for-updates) (`install-tui.py --apply-updates`) behind one password or fingerprint prompt, through the [root broker](../development/architecture.md#root-for-operations-from-settings). A pull alone needs no prompt. The repository goes first, and its new version applies the rest. The panel shows the progress, the result and, while it runs or when it failed, the end of the log (`~/.local/state/desktop-shell/updates-apply.log`). A notification gives the result, and the icon is checked again afterwards (a pull checks the repository with `desktop-updates check repository`).

The guided installer's updates screen (`desktop-manager updates`, or `desktop-updates upgrade` for a floating terminal) is still there for what the panel does not show: AUR packages, zsh plugins and release archives, for maintainers who move pins. When Hyprland is among the updates the panel says so, and the updates screen shows the state of the plugins, because they are built for one Hyprland version.

## Removable drives and iPhone

`desktop-session start` starts udiskie and activates `gvfs-afc-volume-monitor.service` in the user session. USB drives are automatically mounted through UDisks2; their notifications appear in Quickshell and Files handles browsing/ejection. While a removable drive is connected, udiskie also shows a tray icon in the bar (`tray: auto`, as an AppIndicator from `libayatana-appindicator-gtk3`) whose menu mounts, unmounts, ejects and opens each device. Configuration is in the `udiskie` Stow package.

An iPhone is not a USB block disk: GVfs/AFC provides access in Nautilus, while usbmuxd and libimobiledevice handle USB communication and pairing. Connect a data-capable cable, unlock the phone, and accept **Trust This Computer** on the device, including its passcode if requested. Open Files and select the iPhone or its Documents entry. The GPhoto2 backend can also expose photos/camera content. Availability depends on iOS and the services/apps exposed by the phone; AFC does not grant access to the entire iOS filesystem, and app documents require the app's file-sharing support. No jailbreak or iOS modification is configured.

For pairing diagnostics, as the regular desktop user:

```sh
idevice_id -l
idevicepair validate
# Only when pairing is missing: unlock the phone and approve its trust dialog.
idevicepair pair
gio mount -li
systemctl --user status gvfs-afc-volume-monitor.service
systemctl status usbmuxd.service
```

With multiple devices, use `idevicepair -u DEVICE_ID validate` / `pair` to select one. If trust was denied, unlock and reconnect the phone, then accept the new prompt. Do not reset pairing or change permissions on `/var/lib/lockdown` as routine troubleshooting. usbmuxd is activated by the system's device rules; no manual `enable` or root-owned file manager is needed.

GVfs volumes use `afc://` URIs and appear in Files rather than `/run/media`. Use Files' unmount action when done. The currently connected iPhone was accessible after accepting its trust prompt. Pairing validation, a GVfs AFC mount, and a root metadata query succeeded without reading personal file contents; udiskie itself is not involved in that AFC connection.

References: [udiskie usage](https://github.com/coldfix/udiskie/wiki/Usage), [libimobiledevice](https://github.com/libimobiledevice/libimobiledevice), [GVfs AFC backend](https://gitlab.gnome.org/GNOME/gvfs/-/tree/master/daemon).

## Microsoft fonts

Documents written with Microsoft Office ask for Calibri, Cambria, Segoe UI, Consolas, Arial and Times New Roman. They are licensed with Windows and no package holds the current ones, so the desktop downloads none of them: `desktop-msfonts` copies them from your own copy of Windows 10 or 11.

```sh
desktop-msfonts install ~/Downloads/Win11_25H2_English_x64.iso   # a Windows ISO from microsoft.com/software-download
desktop-msfonts install /run/media/$USER/Windows                 # a mounted Windows partition, or its Fonts folder
desktop-msfonts install install.wim                              # the image of an ISO (or install.esd), already at hand
desktop-msfonts status                                           # how many fonts, and their families
desktop-msfonts remove
```

The fonts (`.ttf`, `.ttc`, `.otf`) go to `~/.local/share/fonts/microsoft`, for this user only, and `fc-cache` runs after it; apps see them once reopened. Segoe UI Emoji is left out, so Noto Color Emoji stays the emoji font; `--emoji` installs it too. `remove` deletes the fonts and leaves anything else in that folder.

An ISO or an image is read with `7z`: the `utils.msfonts` part of the [installer](installation.md) installs it (`7zip`); a folder needs nothing. From an ISO, the Windows image (5 GiB or more) is unpacked into `~/.cache/desktop` first and deleted afterwards, also when the command fails or is interrupted; it refuses to start without that much free space. Removing the part removes `7zip`, not the fonts.

## Weather and location

The calendar weather asks GeoClue for the computer's position at city accuracy (`weather.py`, as the client `desktop-weather`; Fedora's GeoClue answers it without an agent, from its IP and Wi-Fi sources), names the place through OpenStreetMap's Nominatim, and fetches the forecast from Open-Meteo. Each request carries only the coordinates and the generic client name `desktop-weather/1.0`. The place is kept 6 hours and the forecast 30 minutes in `~/.cache/desktop/`; `Config.weatherCity` replaces the position with a city looked up through Open-Meteo, and `Config.weatherEnabled: false` stops all of it.

## Privacy indicator

`services/Privacy.qml` reads microphone use from PipeWire capture streams, camera use from the processes holding a `/dev/video*` device (`privacy.py watch`, woken by inotify when a camera device opens or closes; PipeWire stands for apps that read the camera through it, named from its video streams), and screen sharing from Hyprland's `screencast` events. Only the user's own processes can be seen. `desktop-shell status` shows the same under `privacy`.

## KDE Store

The Theming panel's **Find online…** reads store.kde.org through its public OCS API (`https://api.kde-look.org/ocs/v1/`, the provider Plasma uses), with the generic client name `desktop-theming/1.0` and no account. Searches send the query and the category (cursors 107, icon themes 132); installing downloads the chosen file from the store's CDN. The themes are other people's work: see `docs/features/theming.md` for what is kept of an archive.

