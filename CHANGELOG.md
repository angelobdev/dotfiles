# Changelog

What changed in each release of the desktop. The desktop shows the sections of the releases it installs in **What's new** after an update, and **Settings → System → About** shows the section of the installed release; each is also a [GitHub release](https://github.com/angelobdev/dotfiles/releases).

Releases are `vMAJOR.MINOR.PATCH`: a new minor version brings new features, a patch only fixes, and a new major version changes something you may have to act on (said in its notes). How a release is made: [Releasing](docs/development/releasing.md).

## v2.6.0 - 2026-12-30

After the update, log out and in again: the Hyprland plugin is rebuilt at login, which takes a moment.

### Added

- **A folder in the dock that opens as a fan**, with its latest files nearest to the dock. It is Downloads until you choose another one, from its menu or in **Settings → Desktop → Dock**.
- **The trash in the dock**, always the last on the right. Click to open it, drag files onto it from the file manager, or empty it from its menu.
- **Recent apps in the dock**: the last three you closed that are not pinned, after the open ones. The folder, the trash and the recent apps can each be turned off in **Settings → Desktop → Dock**.
- **Resize the dock by dragging** its last separator up or down.
- **The workspace pills in the bar follow your fingers** while you swipe between workspaces, on the touchpad and the touchscreen.
- **Hours for Night shift in the Control Center**: right click on Night shift, in automatic mode.
- **Keep awake for a while**: right click on it in the Control Center for 30 minutes, 1 or 2 hours, or no limit. A notification says when it ends.
- **Super + Shift + L logs out**, after asking you to confirm.

### Changed

- **The keyboard shortcuts panel** (**Super + Shift + H**) is sorted into tabs: apps, windows, workspaces, system and, with a touchscreen, gestures. The search looks in all of them.
- **The clipboard history is only in the launcher**, with **Super + Alt + Space**. Its separate panel and **Super + Ctrl + C** are gone.

### Fixed

- 1Password has its icon in the bar after you log in.
- Night shift no longer crashes when you log out.

## v2.5.0 - 2026-12-30

After the update, log out and in again: the Hyprland plugin is rebuilt at login, which takes a moment. If you had chosen a blur for the Glass theme, set its density again in **Settings → Appearance**.

### Added

- **A new overview** (**Super + Tab**, three or four fingers up, or the top-left corner): your workspaces along the top and the windows of this one side by side. Drag a window onto another workspace, or type to search. It follows your fingers on the touchpad and the touchscreen.
- **Swipes from the edges of the touchscreen, as on an iPad.** One finger from the bottom brings the dock, and further up the overview; from the top, the Control Center at the right end and the notifications elsewhere. Over a fullscreen app swipe twice. **Settings → Tablet and touch → Swipes from the edges** turns them off.
- **New screenshots.** The screen freezes when you press **Print** or **Super + Shift + S**, open menus included. Choose an area, a window or a display, draw on it, then save and copy it, or read its text or QR code.
- **Title bars that match.** Every floating window has the same minimize, maximize and close buttons, drawn by the app where it can.

### Changed

- **The Glass themes are frosted liquid glass**, with a lit edge that bends what is behind it. One density goes from clear to dense.
- **The Control Center is made of separate pieces**, with every theme. A right click, a long press or the Menu key on a piece opens its details.
- Settings and every other panel share one design, with the search in the header.
- **The touchscreen has the gestures of the touchpad.** Three or four fingers: sideways for the workspaces, which stay under your fingers, up for the overview, down for the windows of the active app. Three fingers up and down no longer open the apps and the Control Center, and four fingers no longer move a window or open the notifications.
- The desktop no longer uses plugins made by others: Hyprspace, HyprCapture, Hyprglass, Hyprgrass and hyprbars go with the update.

### Fixed

- **Screen sharing could stay off after logging out and in again**, with a warning about `xdg-desktop-portal-hyprland`. Logging out now closes the services of the desktop in order, so they no longer crash.
- 1Password no longer crashes when you log out.

## v2.4.2 - 2026-12-28

### Fixed

- **Radio: pinning an address you had already saved could list it twice.** The pin now updates the item you have.
- **Radio: a mistake in the `aliases` of a saved item in `radio.json` no longer stops stations from playing by name.** Aliases that are not a list are ignored.

## v2.4.1 - 2026-12-28

### Fixed

- **Radio: a saved file on an unplugged disk is no longer forgotten.** Pinning or removing something else while the disk was away deleted the file from your saved items for good. It now leaves the panel only while the disk is away, and is back the next time you open the panel with the disk plugged in. Entries you wrote by hand in `radio.json` stay as they are too.

## v2.4.0 - 2026-12-28

### Added

- **A new launcher.** It opens as a search field with round buttons for Apps, Files, Clipboard, Toggles and System, and grows into the results as you type. Apps is a grid with categories and your most used apps first; Files also searches inside the files of your home folder; Clipboard is your clipboard history, also with **Super + Alt + Space**.
- **Touchpad gestures as on macOS**, with three or four fingers: sideways to change workspace, up for the overview, down for the windows of the active app. Bring thumb and three fingers together for the apps, spread them to show the desktop. They replace the earlier touchpad gestures; the touchscreen keeps its own.
- **Show desktop** (**Super + F11**) and **icons for the files in your Desktop folder**: open them, drag them on the grid or into a folder, rename them or move them to the trash. **Settings → Desktop → Desktop icons** turns them off.
- **Easier to use from the keyboard.** A ring marks the focused control, panels scroll to it as you press `Tab`, `Enter` presses buttons, and `Tab` reaches the details of the Control Center tiles and older notifications.
- **Signed releases.** Once this version is installed, updates are taken only if they are signed with the key of this project; one that is not is refused, and the updates panel says so.
- **Reset** while editing the bar goes back to the classic layout.

### Changed

- The volume and brightness display is a capsule with 16 segments, one for each press of the keys.
- **The Glass theme is much less transparent**, so its text stays readable over bright windows. In some other themes red and accent-coloured text is slightly different, for the same reason.
- The power menu names what it is about to do, and **Clear all** in the notification center asks first.
- A wrong password in the administrator prompt is now said in words too.
- The radius of the rounded screen corners is now in **Settings → Appearance → Layout**.
- On Fedora Server, a new install sets the stricter `public` firewall zone, so Cockpit is no longer reachable from other computers. Fedora Workstation and a zone you chose stay as they are. A Server installed with an earlier version keeps its more open zone: `sudo firewall-cmd --set-default-zone=public` tightens it.

### Fixed

- **Pinning a radio station could delete the stations you wrote yourself**, when `radio.json` had a mistake such as an extra comma. The file is now left alone and the panel says what is wrong with it. Pinning several stations quickly keeps them all.
- Installing a coding agent no longer says it worked when the download failed.
- An installation interrupted while unpacking a program is completed at the next run, and `Ctrl+C` while linking the files puts yours back.
- VPNs and the hotspot stay visible when Tailscale does not answer.
- The on-screen keyboard follows its automatic opening setting at once.
- Notifications follow the text size chosen in Settings.

## v2.3.0 - 2026-12-27

### Added

- **Rounded screen corners.** Black corners can make every monitor look rounded, on the lock screen too. Choose the radius in **Settings → Desktop → Screen**; they are off until you do. Fullscreen videos and games keep the whole screen, while screenshots and recordings include the corners.

### Fixed

- The Hyprland plugins work with Hyprland 0.57.2-5 on Fedora. They are rebuilt at the next login.

## v2.2.1 - 2026-12-23

### Fixed

- **The Hyprland plugins are back after the latest Hyprland update** (0.57.2-4 on Fedora, 0.57.2-5 on Arch), which had left the session without them. They are rebuilt at the next login.

### Changed

- Hyprglass, the glass effect, is updated to 1.3.0.

## v2.2.0 - 2026-12-23

### Changed

- **A simpler prompt when an app asks for administrator rights.** With a fingerprint enrolled it is just a square with a fingerprint: **Use password**, or simply typing, turns it into the password field, and **Use fingerprint** turns it back. Without one, or in tablet mode, there is only the password field. `Enter` confirms; `Esc` or a click outside cancels, in place of the **Cancel** button. What is asking is on a line at the bottom of the screen.
- **The prompt shows how it is going:** yellow while your finger or password is checked, green once accepted, and red with a shake when refused. A finger that did not match gave no sign before.
- The fingerprint reader keeps working while the password field is open, and again after a wrong password.

## v2.1.0 - 2026-12-23

### Added

- **Rust among the command-line tools.** Pick it in the guided installer (`desktop-manager`) or in **Settings → System → Profiles**: it runs Rust's [official installer](https://rustup.rs) and puts rustup, cargo and the stable toolchain in your home, ready in every new terminal. It is off by default, and a Rust you already have stays as it is. Update it with `rustup update`.

### Fixed

- A Rust installed with rustup no longer leaves a local change in the desktop's repository (`zsh/.zshenv`): the shell now loads it by itself when it is there. If yours has that line (`. "$HOME/.cargo/env"`) as its only change, drop it before updating, from the repository: `git restore zsh/.zshenv`.

## v2.0.1 - 2026-12-23

### Added

- **Search for Wi-Fi networks again.** A button next to the “Wi-Fi” heading, in the Network panel and in **Settings → Network**, looks for networks right away; its icon turns until the search ends.

## v2.0.0 - 2026-12-22

**`Super + A` no longer opens the AI assistant.** It is now on `Super + C` and on the Copilot key, and `Super + A` opens the new shelf. To keep the assistant on `Super + A`, put this in `~/.config/desktop/hypr.lua`; the last line gives the shelf `Super + S`:

```lua
hl.unbind("SUPER + A")
hl.bind("SUPER + A", hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/desktop-ai"), { description = "AI assistant" })
hl.bind("SUPER + S", function() desktop_shelf_toggle() end, { description = "Shelf" })
```

### Added

- **The shelf.** Keep a few windows one key away from any workspace, such as your notes or a reference picture. `Super + Shift + A` puts the active window on the shelf, or takes it back out, and `Super + A` drops the shelf down over whatever you are doing. `Super + A` again, a click outside or a workspace change hides it, and its apps keep running. It works without the AI Assistant installed too.
- **The Copilot key** opens the AI assistant, on keyboards that have one.

### Changed

- The AI assistant opens with `Super + C` instead of `Super + A`.
- `Super + Shift + A` puts windows on the shelf instead of into the assistant console. It still takes a window out of the console.

## v1.12.0 - 2026-12-21

### Added

- **Zen Browser's settings open in the middle.** Zen now shows its settings in a window of their own: it floats, centred, at 45% of the screen's width and 70% of its height, instead of taking a tile.

## v1.11.0 - 2026-12-15

### Added

- **The bar style also on GNOME.** If you keep GNOME next to Hyprland, the **Bar** style you choose in **Appearance** (shaded, floating, pills or transparent) now restyles GNOME's top bar too, in your theme's colours, rounding and margins, and changes it at once while GNOME runs. It is turned on for you and takes effect at your next GNOME login. If you use Blur my Shell, turn off its **Panel → Blur**, which draws its own bar behind it.

## v1.10.0 - 2026-12-15

### Added

- **Settings → Mouse and touchpad.** Choose the pointer speed, mouse acceleration, the primary button (left-handed), natural scrolling, scroll speed and middle-click paste. With a touchpad you also get its own pointer speed, a switch to turn it off, tap to click, tap and drag, drag lock, secondary click with two fingers or in the corner, scrolling with two fingers or at the edge, its scroll speed and disable while typing. Changes apply at once; everything starts as it was before, and **Reset** gives each option back.

## v1.9.0 - 2026-12-14

### Added

- **Floating windows behave as on other desktops.** A floating window gets a title bar in the theme colours with minimize, maximize and close: drag it by the bar to move it, drag its edges to resize it, double-click the bar to maximize it and again to give back its size. Apps that draw their own title bar (GNOME apps, browsers) keep it, and their buttons now work too; GTK apps show minimize and maximize as well. Tiled windows have no bar.
- **Minimize.** The title bar button, **Super + H**, the window menu and the launcher's **Minimize window** hide a window; click its app in the dock, pick it in the dock menu or in **Alt + Tab** to bring it back where it was. The dock's dot fades when all of an app's windows are minimized.
- **New windows on a floating workspace open centred**, at 60% of the screen's width and height; dialogs keep their own size.

The title bars come from a new plugin part, **Hyprbars**, built at the next login. Log out and back in once after updating.

## v1.8.0 - 2026-12-14

### Added

- **Appearance app, also on GNOME and Plasma.** If you keep another desktop next to Hyprland, open **Appearance** from its app menu to change the theme, wallpaper, fonts, icons and cursor of the desktop, with the same pages as **Settings → Appearance**. GTK, Qt and KDE apps follow, and so does Hyprland at its next login. The wallpaper you choose there becomes that desktop's background and lock screen, and **Custom…** lets you pick any image file. On Hyprland the same entry opens Settings → Appearance.

## v1.7.5 - 2026-12-13

### Fixed

- **KDE applications follow your theme.** Discover, Elisa, System Monitor and other KDE apps came up half in light Breeze and half in the theme's dark colours, with some text unreadable. They now take the colours, icons and selection colour of the current theme, like the rest of the desktop; an app already open picks up a theme change when you start it again. Log out and back in once after updating.
- **Hyprland plugins load again after the latest Hyprland update** (0.57.2-3): the overview, touch gestures, the glass effect and the screenshot editor were off until now. They are rebuilt at the next login, with Hyprgrass's latest fixes: no crash when the configuration reloads, fast swipes no longer dropped, and swipes from the screen edge recognised as edge gestures.

## v1.7.4 - 2026-12-04

### Fixed

- Closing the assistant console over an empty workspace no longer leaves it in charge: the bar showed its name and menu, the dock stayed hidden, and window shortcuts such as **Super + Q**, **Super + V** or **Super + F** (and the launcher's window commands) could act on the console out of sight. Now the desktop behaves as with no window focused.

## v1.7.3 - 2026-12-04

### Fixed

- The video in the **Radio** panel plays again: since the system update of late November it stayed black after "Loading the video…", or showed one frame that never moved, while the sound played. It now follows the sound within a fraction of a second, and catches up smoothly after you skip or pause.

## v1.7.2 - 2026-12-01

### Fixed

- The 1Password icon no longer disappears from the tray when the shell restarts (`desktop-shell restart`, or a change that restarts it): 1Password starts again in the tray once the new shell is up, unless one of its windows is open. After a shell crash, start 1Password again to get the icon back.

## v1.7.1 - 2026-11-30

### Added

- **1Password starts at login** when it is installed, in the tray without its window, so browser fill-in, its SSH agent and Quick Access work from the start. Nothing changes when its own **Start at login** setting is already on ([integrations](docs/guide/integrations.md#electron-portals-and-screen-sharing)).

### Fixed

- After an update and a reboot, the bar no longer asks for a restart until the next update check: what was found before the reboot goes with it.

## v1.7.0 - 2026-11-28

### Added

- **Wallpapers for Glass, Glass Light, Graphite and High Contrast**: four each, drawn for the desktop in each theme's colours, and the first one moves, as in the Omarchy themes: an aurora of colour for Glass and Glass Light, flowing contour lines for Graphite, a striped sun on the horizon for High Contrast. They download at login with the others ([theming](docs/features/theming.md#the-desktops-own-wallpapers)).

### Changed

- These four themes no longer take their wallpapers from `~/Pictures/Wallpapers` and `~/.local/share/wallpapers`: Custom… in the Wallpaper tab and `Super + Shift + W` still show any image, remembered for the theme. Only the dynamic theme has no wallpapers of its own.

### Fixed

- With the console hidden over an empty workspace, the keys no longer go to it.

## v1.6.0 - 2026-11-28

### Added

- **Moving wallpapers**, as in Omarchy: a wallpaper with a loop plays it in place of the picture while the computer is on AC power, and one with an intro plays it once when you choose it, when you switch theme and at login. Eight wallpapers of the Omarchy themes have a loop, 26 an intro. On battery, with **Reduce the shell's motion** on or under a fullscreen window the picture stays. **Settings → Desktop → Motion** turns loops and intros off on their own ([theming](docs/features/theming.md#moving-wallpapers)).
- Every theme's wallpapers and their videos download in the background at login, so switching theme shows its wallpapers at once (about 240 MB in all).

### Changed

- The Omarchy backgrounds that show Omarchy's name or logo are no longer among the wallpapers: one each from Flexoki Light, Lupine and Rosé Pine, three from Tokyo Night.

### Fixed

- Switching theme no longer opens the console (Herdr or Claude Code) when it was closed.
- The Global menu dialog no longer opens at every start of the shell, only when you add the widget to the bar.

## v1.5.0 - 2026-11-28

### Added

- **A global menu on the bar**, as on macOS: the `globalMenu` widget, which you add from the bar's gallery, shows the menus of the app on each monitor. They are read from the app itself (Firefox and its family, Qt and GTK apps through accessibility; Electron apps such as VS Code under X11, which the shell offers to set up when you add it), and an app without one gets a generic File, Edit, View, Window and Help. A right click opens its options: how the focus follows the pointer, the menu for apps without one, the app icon. An app open before the widget was added shows its own menu once restarted ([bar](docs/features/bar.md#global-menu)). Its reading of menus follows [Oma Top Menu](https://github.com/Somnius/oma.top.menu).
- **The 23 themes of Omarchy**, from Catppuccin Latte to Vantablack, in **Settings → Appearance → Theme** and the switcher, each with its wallpapers.
- **More default apps** in **Settings → Apps**: the text editor, images, PDF, video, music and mail. A choice there, and the browser and file manager of the shortcuts, is also what other apps open links, folders and files with; where you have chosen nothing, Files, Loupe, Papers and Showtime are set at login.

### Changed

- Esc goes one step back before it closes a panel: out of the details of a network, a category of the launcher or a question first, and back to the Control Center from Network, Bluetooth and Sound.
- Catppuccin Mocha, Everforest, Gruvbox and Tokyo Night are now Omarchy's: Gruvbox is its Gruvbox Material, with a teal accent instead of yellow. They change at the next login, or when you choose them again.

### Fixed

- Folders opened from other apps (a download, "Show in folder") open in Files, not in a terminal.
- The Wi-Fi password is asked right under its network instead of at the end of the panel.

## v1.4.0 - 2026-11-27

### Added

- **Commands in the launcher.** `Super + Space` now reaches everything the desktop can do as well as the apps, wholly from the keyboard. It opens on its categories, always in the same order: Apps (the app list from before), Toggles, Appearance, Windows & workspaces, Tools, System, Updates, Settings and Shortcuts. Typing searches the apps and every command together. `↑↓` select, Enter or `→` opens, `←` goes back, and `Alt` shows alternatives (Restart becomes **Restart to firmware setup**).
- Switches (Keep awake, Do Not Disturb, the bar…) flip in place, and choices (theme, power profile, sound output, workspace layout, bar background) mark the one in use. A command with a shortcut shows its keys.
- **Settings** in the launcher opens Settings on any section, tab or option, the option selected; **Shortcuts** runs any shortcut by its name.
- Your own commands in `~/.config/desktop/commands.json`: new ones, other labels or icons, or `"hidden": true` to leave one out ([Commands](docs/features/commands.md)). `desktop-shell commands [ID]` opens a category or runs a command from a script.

### Changed

- A right click on the empty desktop opens the launcher with its commands, instead of the desktop menu, which is gone.
- The launcher is narrower.

## v1.3.1 - 2026-11-27

### Fixed

- `Super + A` starts the coding agent in Herdr again when Herdr has only shells open, such as the tabs it gives back after a restart; the Assistant panel no longer lists those shells as agents.

## v1.3.0 - 2026-11-27

### Added

- **Window tricks**: pop a window out over the others on every workspace (`Super + O`), make it see-through (`Super + Backspace`), drop the gaps of a workspace (`Super + Shift + Backspace`), maximize (`Super + Alt + F`), tiled fullscreen (`Super + Ctrl + Shift + F`) and a full-screen desktop without the bar or gaps (`Super + Ctrl + Alt + F`). `Super + B` hides and shows the bar.
- **A layout per workspace**: tiling, scrolling or floating, with `Super + Ctrl + L` or a click on the focused workspace in the bar.
- **Reminders** (`Super + Ctrl + M`, or `desktop-shell remind 20 "Tea"`): they come at their time even with Do Not Disturb on, and the bar counts down to the next.
- The browser, password manager and file manager keys bring the app forward when it is open; `Super + Alt + Enter` and `Super + Alt + Shift + F` open a terminal or Files in the folder of the focused terminal.
- **QR codes** from a screen area (`Super + Ctrl + Shift + T`), and a right click on the bar clock steps through five formats (also in **Settings → Desktop → Bar**).
- **Updates** say when a restart is needed (a new kernel, Hyprland itself, a firmware update), keep 2 GB free before they start and the computer awake while they run, name the cause when they fail, and update firmware too.
- **Notifications** open their links (only plain web and mail addresses, with the site beside words that are not the address), and a repeat within 2 s is dropped.
- The OSD confirms toggles and actions: the window tricks, the bar, the keyboard layout and the power profile.
- The network details show live traffic, let a Wi-Fi network keep to 2.4 or 5 GHz, and run a speed test when one is installed.
- **Fingerprints**: enroll and remove them in **Settings → Privacy**.
- **Omarchy themes**: import one from its folder or a git URL in **Settings → Appearance → Theme**, or with `desktop-theme import`.
- New parts of the installer: `utils.printing` (CUPS and network printers) and `utils.snapshots` (a snapper snapshot of the root before and after each system update, on btrfs). Its defaults now also restart the fingerprint reader after a suspend, give editors room to watch files, stop services faster at shutdown, set the Wi-Fi country from the time zone, enable hardware video decoding in Firefox and Zen, and turn on a firewall on Arch.

## v1.2.1 - 2026-11-27

### Changed

- The **Floating** and **Pills** bars stand off the screen edges by the screen margin of the windows (**Settings → Appearance → Layout**) instead of a fixed 6 px, so they line up with the windows below, which keep the same margin from the bar.

## v1.2.0 - 2026-11-26

### Added

- **The system time zone from the calendar panel.** Under its title the calendar shows the time zone and its offset from UTC; **Change** searches every zone by city or region (in English) or by offset, such as `UTC+1`, and applies one after the administrator password. The bar clock follows at once; apps already open keep the old zone until they restart.
- When the weather follows where the computer is (no city set for it) and that place is in another time zone, the calendar suggests it: **You seem to be in …**, with **Use**.

## v1.1.0 - 2026-11-26

### Added

- **A bar you arrange yourself.** It is made of widgets in five sections: left, center left, center, center right and right; the three center ones stay together, centred on the screen. Without changes it looks as before.
- **Hold Super with the pointer on the bar** to edit it: drag widgets between sections, drop one on **Drop here to remove from the bar** to take it off, and release Super to save (`Esc` cancels). `Super` + right click on a widget moves or removes it; the **+** of a section opens the widgets not on the bar yet.
- A right click on an empty part of the bar opens its menu: **Edit layout** (without holding Super, until **Done**) and the **Classic**, **Centered** and **Minimal** layouts.
- New widgets: weather, volume (the wheel changes it), network, keyboard layout, a separator and a spacer.
- Two new bar backgrounds, **Floating** and **Pills** (one per section), in **Settings → Appearance → Theme** next to Shaded and Transparent. With Pills, **One pill for the center** (Settings → Desktop → Bar, or the bar menu) puts the center block on one.

### Changed

- A double click on an empty part of the bar steps through the four backgrounds instead of switching between Shaded and Transparent.

## v1.0.2 - 2026-11-26

### Fixed

- **What's new** shows an install from before releases the notes of every release up to the one it gets, not only the last: an update from before v1.0.0 straight to this release explains what releases are and which shortcuts moved.
- An install whose branch disappears from GitHub keeps finding the releases: it follows `stable`.

### Changed

- `stable`, the latest release, is now the default branch on GitHub, so a plain `git clone` gets it; the daily work is on `develop`. An install made before releases (on `main`) moves to `stable` at its next update, as before.

## v1.0.1 - 2026-11-26

### Fixed

- On Arch Linux, the Hyprland plugins (overview, touch gestures, glass, screenshots) are built again with Hyprland 0.57.2-2, the version now in `extra`: until this release they stayed off after that update. They are rebuilt once at the next login.

## v1.0.0 - 2026-11-26

The first release. From now on the desktop updates from releases instead of following every change as it is made: **Settings → System → Updates** (or the updates icon in the bar) offers a new release when there is one and shows what it changes, and after the update this window shows the changes once.

### Added

- Quick switchers for the theme (`Super + Ctrl + T`) and the wallpaper (`Super + Ctrl + W`): a row of large previews, ←→ to choose, Enter to apply.
- Shortcuts for the browser (`Super + Shift + Enter`), the password manager (`Super + Shift + Space`, 1Password Quick Access) and the file manager (`Super + Shift + F`). **Settings → Apps** chooses what they and `Super + Enter` open: Firefox, which the installer now adds, kitty and Files are the defaults.
- Releases and this **What's new** window. **Settings → System → About** shows the installed release and opens its notes again.
- `desktop-msfonts`: the Microsoft fonts (Segoe UI, Calibri, Cambria, Consolas…) from your own Windows ISO, installation media or Windows partition.
- Settings has a search field at the top of its sidebar; a found option is scrolled to and highlighted.
- A live preview of the layout (gaps, borders, rounding) in **Settings → Appearance → Layout**, and a map of the monitors in **Settings → Displays**.
- The launcher matches loosely, ranks by how well a name matches, and lists the apps you use most and most lately first. **Settings → Privacy** turns that history off and clears it.
- Optional workspace numbers in the bar, thumbnails for images in the clipboard, and the time each notification arrived in the notification center.

### Changed

- Some shortcuts moved to make room: **Settings** is `Super + Ctrl + Space` (no longer `Super + I`), **fullscreen** is `Super + F` (no longer `Super + Shift + F`), and the **next wallpaper** of the theme is `Super + Ctrl + Shift + W` (no longer `Super + Ctrl + W`). The Appearance section of Settings no longer has a shortcut of its own.
- Hyprland plugins for Hyprland 0.57.2-2: Hyprglass 1.2.0 (glass behind the menus of glassed bars, fixes for very large windows), HyprCapture 0.7.0 (text recognition in the screenshot editor, recording fixes) and Hyprgrass, with upstream fixes to how it tracks the windows a gesture touched. They are rebuilt once at the next login.
- Network, Bluetooth, Sound and Updates group their contents on cards; key hints are drawn as keycaps; dialogs take one of three widths.

### Fixed

- The launcher sorts names the same way in every language.
- Settings sections take the whole width of the panel, and Assistant scrolls clear of its key hints.
- The hours of the forecast in the calendar spread across the whole width.
- Bar icons are closer in weight and size, and eleven icons were redrawn in the style of the icon pack.
